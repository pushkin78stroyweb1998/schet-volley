import SwiftUI

struct Game: View {
  @EnvironmentObject var s: Store
  let m: Match
  var b: Board { m.board }
  @State private var stop = false
  @State private var stats = false
  @State private var remotePanel = false
  @State private var noticePanel = false
  @StateObject private var remote = CourtRemote()
  @State private var timeouts = false
  @AppStorage("voice") var voice = false
  var body: some View {
    VStack(spacing: 10) {
      HStack {
        Text("\(m.rules.kind)  /  Партия \(b.number)")
        Spacer()
        Text(m.start, style: .timer).fixedSize()
      }.font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
      Text("Партии   \(b.wins[b.left]) : \(b.wins[1-b.left])").font(.title3.bold())
      if !b.sets.isEmpty {
        Text(b.sets.map { "\($0[b.left]):\($0[1-b.left])" }.joined(separator: "   ")).font(
          .caption.monospacedDigit()
        ).foregroundStyle(.secondary)
      }
      if let end = b.end {
        interval(end)
      } else if b.switchDue {
        Spacer()
        Image(systemName: "arrow.left.arrow.right").font(.largeTitle)
        Text("Смена сторон").font(.title.bold())
        Text(b.score).font(.system(size: 72, weight: .heavy))
        Button("Готово") { s.perform(.confirm) }.buttonStyle(.borderedProminent).controlSize(.large)
        Spacer()
      } else {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
          if let until = b.pause, until > ctx.date {
            VStack(spacing: 20) {
              Text("Тайм-аут").font(.title)
              Text(until, style: .timer).font(.system(size: 64, weight: .heavy)).monospacedDigit()
              Button("Продолжить") { s.perform(.resume) }.buttonStyle(.borderedProminent)
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
          } else {
            HStack(spacing: 8) {
              side(b.left)
              side(1 - b.left)
            }
          }
        }
      }
      HStack {
        Button {
          s.undo()
        } label: {
          Label("Отмена", systemImage: "arrow.uturn.backward").frame(maxWidth: .infinity)
        }.disabled(b.total == [0, 0])
        Button("Тайм-аут") { timeouts = true }.disabled(b.end != nil || b.switchDue)
        Menu {
          Button("Пульт на часах") { noticePanel = true }
          Button("Пульт Wi-Fi") { remotePanel = true }
          Button("Статистика") { stats = true }
          Button("Сменить стороны") { s.perform(.swap) }
          Button("Подача: \(m.names[1-b.server])") { s.perform(.service(1 - b.server)) }
          Toggle("Голос", isOn: $voice)
          Button("Завершить матч", role: .destructive) { stop = true }
        } label: {
          Image(systemName: "ellipsis").frame(width: 30, height: 22)
        }
      }.buttonStyle(.bordered).controlSize(.large).font(.subheadline.bold()).lineLimit(1)
        .minimumScaleFactor(0.65)
      if remote.running {
        Button("Пульт Wi-Fi · настройки") { remotePanel = true }.font(.footnote)
      } else {
        Button { noticePanel = true } label: {
          Label(s.requestingNotice ? "Включаем уведомления…" : (s.controlsOn ? "Пульт включён · заблокируйте iPhone" : "Пульт на часах"),
            systemImage: s.controlsOn ? "bell.badge.fill" : "bell")
            .font(.footnote.weight(.semibold)).padding(.vertical, 7)
        }.disabled(s.requestingNotice)
      }
    }.padding(12).foregroundStyle(s.palette.fg)
      .sheet(isPresented: $remotePanel) { RemotePanel(remote: remote) }
      .onDisappear { remote.stop() }
      .confirmationDialog("Пульт на часах", isPresented: $noticePanel, titleVisibility: .visible) {
        Button(s.controlsOn ? "Отправить ещё раз" : "Включить уведомления") {
          Task { await s.enableNotices() }
        }
        if s.controlsOn {
          Button("Выключить до конца матча", role: .destructive) { s.stopNotices() }
        }
        Button("Закрыть", role: .cancel) {}
      } message: {
        Text("Заблокируйте iPhone в течение 8 секунд. На часах раскройте уведомление. «Нам» — первая команда, даже после смены сторон.")
      }
      .confirmationDialog("Завершить досрочно?", isPresented: $stop, titleVisibility: .visible) {
        Button("Завершить", role: .destructive) { s.perform(.stop) }
      }
      .confirmationDialog("Кто берёт тайм-аут?", isPresented: $timeouts, titleVisibility: .visible)
    {
      ForEach(0..<2, id: \.self) { i in
        Button("\(m.names[i]) · осталось \(m.rules.limit-b.timeouts[i])") { s.perform(.timeout(i)) }
          .disabled(b.timeouts[i] >= m.rules.limit)
      }
    }.sheet(isPresented: $stats) {
      Summary(m: m, active: false).presentationDragIndicator(.visible)
    }
  }
  func interval(_ end: Date) -> some View {
    VStack(spacing: 16) {
      Spacer()
      Text("Партия завершена").font(.title2.bold())
      Text(b.score).font(.system(size: 72, weight: .heavy))
      Text(m.names[b.points[0] > b.points[1] ? 0 : 1]).font(.title.bold())
      Text(timerInterval: end...end.addingTimeInterval(m.rules.interval), countsDown: true).font(
        .title.monospacedDigit()
      ).multilineTextAlignment(.center)
      Text(
        b.number + 1 == m.rules.need * 2 - 1
          ? "Жеребьёвка · выберите подающего" : "Следующая партия · первая подача"
      ).font(.subheadline)
      ForEach([1 - b.opener, b.opener], id: \.self) { i in
        Button("Начать · \(m.names[i])") { s.perform(.next(i)) }.buttonStyle(.borderedProminent)
          .tint(Color(rgb: s.palette.shade(i, m.colors[i]))).foregroundStyle(
            Palette.text(s.palette.shade(i, m.colors[i]))
          ).controlSize(.large)
      }
      Spacer()
    }
  }
  func side(_ i: Int) -> some View {
    let c = s.palette.shade(i, m.colors[i])
    let ink = Palette.text(c)
    let board = b
    return Button {
      s.perform(.point(i))
    } label: {
      VStack(spacing: 10) {
        Text(m.names[i]).font(.title3.bold()).lineLimit(2).minimumScaleFactor(0.6).frame(height: 50)
        HStack {
          ForEach(0..<m.rules.need, id: \.self) { n in
            Image(systemName: n < board.wins[i] ? "circle.fill" : "circle").font(.caption2)
          }
        }
        Spacer(minLength: 0)
        Text(board.ball == i ? board.alert : " ").font(.caption.bold()).tracking(1).padding(7)
          .background(ink.opacity(board.ball == i ? 0.13 : 0), in: Capsule())
        Text("\(board.points[i])").font(.system(size: 160, weight: .heavy, design: .rounded))
          .monospacedDigit().lineLimit(1).minimumScaleFactor(0.25).frame(maxWidth: .infinity)
        Label("Подача", systemImage: "volleyball.fill").font(.subheadline.bold()).opacity(
          board.server == i ? 1 : 0)
        Spacer(minLength: 0)
        Image(systemName: "plus").font(.title2.bold()).opacity(0.6)
      }.padding(.horizontal, 6).padding(.vertical, 18).frame(
        maxWidth: .infinity, maxHeight: .infinity
      ).foregroundStyle(ink).background(Color(rgb: c), in: RoundedRectangle(cornerRadius: 26))
        .contentShape(Rectangle())
    }.buttonStyle(.plain).accessibilityLabel("\(m.names[i]), \(board.points[i]). Добавить очко")
  }
}
