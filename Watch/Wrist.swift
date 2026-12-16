import SwiftUI

@main struct Wrist: App {
  @StateObject private var s = Store()
  @Environment(\.scenePhase) var phase
  var body: some Scene {
    WindowGroup {
      WristHome().environmentObject(s).tint(Color(rgb: s.palette.a))
        .onChange(of: phase) { _, v in if v == .active { s.refresh() } }
    }
  }
}
struct WristHome: View {
  @EnvironmentObject var s: Store
  @State private var first = 0
  var body: some View {
    VStack(spacing: 2) {
      if !s.problem.isEmpty { Text(s.problem).font(.caption2).foregroundStyle(.red) }
      if let m = s.visible {
        WristGame(m: m).id(m.id)
      } else {
        ScrollView {
          VStack {
            Text("Новый матч").bold()
            Button(first == 0 ? "Подача: мы" : "Подача: они") { first = 1 - first }
            Button("Классика") { s.begin(Match(first: first)) }.buttonStyle(.borderedProminent)
            Button("Пляж") { s.begin(Match(rules: .beach, first: first)) }
            Text(s.online ? "iPhone на связи" : "Локально").font(.caption2)
          }
        }
      }
    }
  }
}
struct WristGame: View {
  @EnvironmentObject var s: Store
  let m: Match
  var b: Board { m.board }
  @State private var menu = false
  @State private var confirm = false
  @State private var crownUndo = false
  @State private var crown = 0.0
  @AppStorage("crownEnabled") var enabled = true
  var body: some View {
    Group {
      if b.done {
        ScrollView {
          Text(b.stopped ? "Матч остановлен" : "Итог")
          Text(b.tally).font(.largeTitle.bold())
          Text(b.results).font(.footnote)
          Button("Готово") { s.dismissResult() }
          Button("Отменить") { s.undo() }
        }
      } else if let end = b.end {
        ScrollView {
          Text("Партия \(b.number) · \(b.score)").bold()
          Text(timerInterval: end...end.addingTimeInterval(m.rules.interval), countsDown: true)
            .monospacedDigit()
          Text("Начать с подачи").font(.caption2)
          ForEach([1 - b.opener, b.opener], id: \.self) { i in
            Button(m.names[i]) { s.perform(.next(i)) }
          }
          Button("Отменить") { s.undo() }
        }
      } else if b.switchDue {
        VStack {
          Image(systemName: "arrow.left.arrow.right")
          Text("Смена сторон").bold()
          Text(b.score)
          Button("Готово") { s.perform(.confirm) }.buttonStyle(.borderedProminent)
        }
      } else {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
          if let until = b.pause, until > ctx.date {
            VStack {
              Text("Тайм-аут")
              Text(until, style: .timer).font(.largeTitle.monospacedDigit())
              Button("Продолжить") { s.perform(.resume) }
            }
          } else {
            court
          }
        }
      }
    }.sheet(isPresented: $menu) { controls }
      .confirmationDialog("Отменить очко?", isPresented: $crownUndo, titleVisibility: .visible) {
        Button("Да, отменить") { s.undo() }
      }
  }
  var court: some View {
    VStack(spacing: 3) {
      HStack(spacing: 4) {
        Circle().fill(s.online ? Color.green : Color.gray).frame(width: 5, height: 5)
        Text("П\(b.number) · \(b.wins[b.left]):\(b.wins[1-b.left])")
        if !b.alert.isEmpty { Text(b.alert).foregroundStyle(.yellow) }
      }.font(.system(size: 11, weight: .bold)).lineLimit(1).minimumScaleFactor(0.7)
      HStack(spacing: 4) {
        tile(b.left)
        tile(1 - b.left)
      }
      Button {
        menu = true
      } label: {
        Image(systemName: "ellipsis").frame(width: 80, height: 24).contentShape(Rectangle())
      }.buttonStyle(.plain).accessibilityLabel("Меню матча")
    }.focusable(enabled).digitalCrownRotation(
      $crown, from: -5, through: 5, by: 1, sensitivity: .low, isContinuous: false,
      isHapticFeedbackEnabled: true
    )
    .onChange(of: crown) { _, value in
      if enabled && abs(value) >= 3 {
        crown = 0
        crownUndo = true
      }
    }
  }
  func tile(_ i: Int) -> some View {
    let c = s.palette.shade(i, m.colors[i])
    return VStack(spacing: 0) {
      Text(m.names[i]).font(.system(size: 13, weight: .bold)).lineLimit(1).minimumScaleFactor(0.55)
      Text("\(b.points[i])").font(.system(size: 64, weight: .heavy, design: .rounded)).lineLimit(1)
        .minimumScaleFactor(0.32).monospacedDigit()
      Image(systemName: "volleyball.fill").font(.caption2).opacity(b.server == i ? 1 : 0)
    }.padding(3).frame(maxWidth: .infinity, maxHeight: .infinity).foregroundStyle(Palette.text(c))
      .background(Color(rgb: c), in: RoundedRectangle(cornerRadius: 16)).contentShape(Rectangle())
      .gesture(
        LongPressGesture(minimumDuration: 0.55).exclusively(before: TapGesture()).onEnded { v in
          switch v {
          case .first: menu = true
          case .second: s.perform(.point(i))
          }
        }
      )
      .accessibilityElement(children: .combine).accessibilityAddTraits(.isButton)
      .accessibilityAction { s.perform(.point(i)) }
  }
  var controls: some View {
    ScrollView {
      Button("Отменить очко") {
        s.undo()
        menu = false
      }
      ForEach(0..<2, id: \.self) { i in
        Button("30 с · \(m.names[i])") {
          s.perform(.timeout(i))
          menu = false
        }.disabled(b.timeouts[i] >= m.rules.limit)
      }
      Button("Сменить стороны") {
        s.perform(.swap)
        menu = false
      }
      Button("Сменить подачу") {
        s.perform(.service(1 - b.server))
        menu = false
      }
      Toggle("Отмена колёсиком", isOn: $enabled)
      Button("Завершить", role: .destructive) { confirm = true }
    }.confirmationDialog("Завершить матч?", isPresented: $confirm, titleVisibility: .visible) {
      Button("Завершить", role: .destructive) {
        s.perform(.stop)
        menu = false
      }
    }
  }
}
