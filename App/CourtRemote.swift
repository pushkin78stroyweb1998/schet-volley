import Darwin
import Network
import SwiftUI

/// Opt-in local control, only for the match shown; no data leaves via an external server.
@MainActor final class CourtRemote: ObservableObject {
  @Published private(set) var address = ""
  @Published private(set) var note = ""
  @Published private(set) var running = false
  private var server: NWListener?
  private var clients = [UUID: NWConnection]()
  private var matchID: UUID?
  private var pair = ""
  private weak var store: Store?
  private var generation = UUID()

  static func wifiIP() -> String? {
    var list: UnsafeMutablePointer<ifaddrs>?
    guard getifaddrs(&list) == 0, let head = list else { return nil }
    defer { freeifaddrs(head) }
    var node = list
    while let i = node?.pointee {
      node = i.ifa_next
      guard let a = i.ifa_addr, a.pointee.sa_family == UInt8(AF_INET),
        String(cString: i.ifa_name) == "en0"
      else { continue }
      var buf = [CChar](repeating: 0, count: Int(NI_MAXHOST))
      if getnameinfo(
        a, socklen_t(a.pointee.sa_len), &buf, socklen_t(buf.count), nil, 0, NI_NUMERICHOST) == 0
      {
        return String(cString: buf)
      }
    }
    return nil
  }
  func start(_ store: Store) {
    stop()
    guard let m = store.current, !m.board.done else {
      note = "Сначала начните матч"
      return
    }
    #if targetEnvironment(simulator)
    let bindIP: String? = store.demo.isEmpty ? Self.wifiIP() : "127.0.0.1"
    #else
    let bindIP = Self.wifiIP()
    #endif
    guard let ip = bindIP else {
      note = "Подключите iPhone к Wi-Fi"
      return
    }
    self.store = store
    matchID = m.id
    pair = UUID().uuidString.lowercased()
    let generation = self.generation
    let config = NWParameters.tcp
    config.requiredLocalEndpoint = .hostPort(host: NWEndpoint.Host(ip), port: .any)
    do {
      let listener = try NWListener(using: config)
      server = listener
      running = true
      note = "Подключение…"
      listener.stateUpdateHandler = { [weak self] state in
        Task { @MainActor in
          guard let self, self.generation == generation else { return }
          switch state {
          case .ready:
            guard let port = self.server?.port else {
              self.stop()
              return
            }
            self.address = "http://\(ip):\(port.rawValue)/court/\(self.pair)"
            self.note = "Пульт включён"
          case .failed(_):
            self.stop()
            self.note = "Нет доступа. Проверьте Wi-Fi и разрешение локальной сети."
          case .waiting(_): self.note = "Ожидание сети…"
          default: break
          }
        }
      }
      listener.newConnectionHandler = { [weak self] c in
        Task { @MainActor in
          guard let self, self.generation == generation, self.clients.count < 8 else {
            c.cancel()
            return
          }
          let id = UUID()
          self.clients[id] = c
          c.start(queue: .main)
          self.receive(id, Data())
          Task { @MainActor in
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            self.close(id)
          }
        }
      }
      listener.start(queue: .main)
    } catch {
      stop()
      note = "Пульт не запущен. Проверьте сеть."
    }
  }
  func close(_ id: UUID) { clients.removeValue(forKey: id)?.cancel() }
  func stop() {
    generation = UUID()
    server?.cancel()
    server = nil
    running = false
    address = ""
    pair = ""
    note = ""
    matchID = nil
    for c in clients.values { c.cancel() }
    clients.removeAll()
  }
  private func receive(_ id: UUID, _ prefix: Data) {
    guard let c = clients[id] else { return }
    c.receive(minimumIncompleteLength: 1, maximumLength: 8192) {
      [weak self] chunk, _, complete, error in
      Task { @MainActor in
        guard let self, let connection = self.clients[id] else { return }
        guard let chunk, error == nil, !chunk.isEmpty, prefix.count + chunk.count <= 8192 else {
          self.close(id)
          return
        }
        let data = prefix + chunk
        guard let delimiter = data.range(of: Data("\r\n\r\n".utf8)) else {
          if complete { self.close(id) } else { self.receive(id, data) }
          return
        }
        let header = String(decoding: data[..<delimiter.lowerBound], as: UTF8.self)
        if let field = header.components(separatedBy: "\r\n").first(where: {
          $0.lowercased().hasPrefix("content-length:")
        }) {
          guard let length = Int(field.dropFirst(15).trimmingCharacters(in: .whitespaces)),
            (0...1024).contains(length)
          else {
            self.close(id)
            return
          }
          if data.count < delimiter.upperBound + length {
            if complete { self.close(id) } else { self.receive(id, data) }
            return
          }
        }
        let reply = self.handle(data)
        connection.send(
          content: reply,
          completion: .contentProcessed { [weak self] _ in
            Task { @MainActor in self?.close(id) }
          })
      }
    }
  }
  private func handle(_ data: Data) -> Data {
    guard let action = CourtRequest.parse(data, pair: pair), let store, var match = store.current,
      match.id == matchID, !match.board.done
    else { return CourtRequest.reply("Пульт недоступен", ok: false) }
    let response = match.remote(action)
    if match != store.current { store.commit(match) }
    guard match == store.current else { return CourtRequest.reply("Ошибка записи", ok: false) }
    return CourtRequest.reply(response, ok: true)
  }
}

struct RemotePanel: View {
  @ObservedObject var remote: CourtRemote
  @EnvironmentObject var store: Store
  @Environment(\.dismiss) var dismiss
  @State private var copied = false
  var body: some View {
    NavigationStack {
      Form {
        Section {
          Text(
            "Подключите iPhone и часы к одной доверенной сети Wi-Fi. Пульт действует, пока открыт матч на iPhone."
          )
          if remote.running {
            if !remote.address.isEmpty {
              Button(copied ? "Адрес скопирован" : "Скопировать адрес") {
                UIPasteboard.general.setItems(
                  [["public.utf8-plain-text": remote.address]],
                  options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(180)])
                copied = true
              }
              Text(
                "Вставьте адрес при добавлении команды «Счет Пульт». Ссылку не пересылайте: она даёт управление матчем. После перезапуска пульта замените адрес в первом действии команды."
              )
            }
            Button("Выключить пульт", role: .destructive) {
              remote.stop()
              copied = false
            }
          } else {
            Button("Включить пульт") { remote.start(store) }
          }
          if !remote.note.isEmpty { Text(remote.note).font(.footnote) }
        }
        Section("Во время игры") {
          Text(
            "«Нам» — первая команда при старте матча. При смене сторон кнопки команды не меняются местами. Следующую партию начинайте на телефоне."
          )
        }
      }.navigationTitle("Пульт Wi-Fi").navigationBarTitleDisplayMode(.inline).toolbar {
        Button("Готово") { dismiss() }
      }
    }
  }
}
