import SwiftUI

@main struct Phone: App {
  @StateObject private var s: Store
  init() {
    let delivery = ScoreDelivery.shared
    delivery.install()
    _s = StateObject(wrappedValue: delivery.store)
  }
  @Environment(\.scenePhase) private var phase
  var body: some Scene {
    WindowGroup {
      Home().environmentObject(s).tint(Color(rgb: s.palette.a))
        .preferredColorScheme(s.palette.dark ? .dark : .light)
        .onChange(of: phase) { _, v in if v == .active { s.refresh() } }
    }
  }
}
struct Home: View {
  @EnvironmentObject var s: Store
  @State private var tab = UserDefaults.standard.string(forKey: "demoScreen") ?? "setup"
  var body: some View {
    ZStack {
      s.palette.bg.ignoresSafeArea()
      if let m = s.visible {
        if m.board.done { Summary(m: m, active: true) } else { Game(m: m) }
      } else {
        TabView(selection: $tab) {
          Setup().tabItem { Label("Матч", systemImage: "volleyball.fill") }.tag("setup")
          History().tabItem { Label("История", systemImage: "clock.arrow.circlepath") }.tag(
            "history")
          Preferences().tabItem { Label("Настройки", systemImage: "gearshape") }.tag("settings")
        }
      }
    }.safeAreaInset(edge: .top) {
      if !s.problem.isEmpty { Text(s.problem).foregroundStyle(.red).padding(6) }
    }
  }
}
struct Connection: View {
  @EnvironmentObject var s: Store
  var body: some View {
    Label(
      s.online ? "Apple Watch на связи" : "Счёт сохранится на iPhone",
      systemImage: s.online ? "applewatch.radiowaves.left.and.right" : "iphone"
    )
    .font(.footnote).foregroundStyle(.secondary)
  }
}
struct Setup: View {
  @EnvironmentObject var s: Store
  @State private var names = ["Мы", "Соперник"]
  @State private var colors = [-1, -1]
  @State private var first = 0
  @State private var format = 0
  @State private var custom = Rules(kind: "Своё")
  @AppStorage("autoSwap") var autoSwap = true
  @AppStorage("rallyEnabled") var rallyEnabled = false
  var rules: Rules { format == 0 ? Rules() : (format == 1 ? .beach : custom) }
  var clean: [String] {
    names.map { String($0.trimmingCharacters(in: .whitespacesAndNewlines).prefix(28)) }
  }
  var same: Bool { s.palette.shade(0, colors[0]) == s.palette.shade(1, colors[1]) }
  var body: some View {
    NavigationStack {
      Form {
        Picker("Формат", selection: $format) {
          Text("Классика").tag(0)
          Text("Пляж").tag(1)
          Text("Своё").tag(2)
        }.pickerStyle(.segmented).listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
        Section("Команды · выберите цвет и первую подачу") {
          ForEach(0..<2, id: \.self) { i in
            HStack {
              Menu {
                Button("Из темы") { colors[i] = -1 }
                ForEach(Palette.extras.indices, id: \.self) { k in
                  Button(
                    [
                      "Оранжевый", "Синий", "Лайм", "Розовый", "Красный", "Бирюза", "Белый",
                      "Жёлтый",
                    ][k]
                  ) { colors[i] = k }
                }
              } label: {
                Circle().fill(Color(rgb: s.palette.shade(i, colors[i]))).overlay(
                  Circle().stroke(.gray.opacity(0.5))
                ).frame(width: 24, height: 24).padding(4)
              }
              TextField("Команда \(i+1)", text: $names[i]).font(.headline)
              Button {
                first = i
              } label: {
                Image(systemName: first == i ? "volleyball.fill" : "circle").font(.title2)
              }.buttonStyle(.borderless).accessibilityLabel("Первая подача: \(names[i])")
            }
          }
          if same { Text("Выберите разные цвета").foregroundStyle(.red) }
        }.listRowBackground(s.palette.card)
        Section {
          Toggle(isOn: $rallyEnabled) {
            Label("Пульт на часах", systemImage: "bell.badge")
          }
          if rallyEnabled {
            Text("Разрешите уведомления и заблокируйте iPhone. Через 8 секунд откройте счёт на часах. «Нам» — первая команда.")
              .font(.footnote).foregroundStyle(.secondary)
          }
        }.listRowBackground(s.palette.card)
        Section("Правила") {
          if format == 2 {
            Stepper("До побед: \(custom.need)", value: $custom.need, in: 1...5)
            Stepper("Партия до \(custom.normal)", value: $custom.normal, in: 2...50)
            if custom.need > 1 {
              Stepper("Решающая до \(custom.last)", value: $custom.last, in: 2...50)
            }
            Stepper("Разница: \(custom.gap)", value: $custom.gap, in: 1...2)
          } else {
            LabeledContent("До побед", value: "\(rules.need)")
            LabeledContent("Партия / решающая", value: "\(rules.normal) / \(rules.last)")
            Text(
              rules.sand
                ? "Разница 2. Смена через 7 очков, в третьей — через 5."
                : "Разница 2. В пятой партии смена сторон на 8 очках."
            ).font(.footnote).foregroundStyle(.secondary)
          }
          Toggle("Менять стороны на экране", isOn: $autoSwap)
        }.listRowBackground(s.palette.card)
        Connection().listRowBackground(Color.clear)
      }.scrollContentBackground(.hidden).background(s.palette.bg).navigationTitle("Новый матч")
        .scrollDismissesKeyboard(.immediately)
        .safeAreaInset(edge: .bottom) {
          Button {
            let match = Match(rules: rules, names: clean, first: first, autoSwap: autoSwap, colors: colors)
            s.begin(match)
            if rallyEnabled && s.current?.id == match.id { Task { await s.enableNotices() } }
          } label: {
            Label("Начать матч", systemImage: "play.fill").font(.headline).frame(
              maxWidth: .infinity
            ).padding(.vertical, 7).foregroundStyle(Palette.text(s.palette.a))
          }.buttonStyle(.borderedProminent).disabled(
            same || clean.contains("") || clean[0] == clean[1]
          ).padding(.horizontal, 20).padding(.vertical, 8).background(s.palette.bg)
        }
    }
  }
}
struct Preferences: View {
  @EnvironmentObject var s: Store
  @AppStorage("voice") var voice = false
  @AppStorage("haptic") var haptic = true
  @AppStorage("sound") var sound = true
  @AppStorage("awake") var awake = true
  @AppStorage("live") var live = true
  var body: some View {
    NavigationStack {
      Form {
        Section("Тема телефона и часов") {
          ForEach(Palette.all.indices, id: \.self) { i in
            let p = Palette.all[i]
            Button {
              s.select(i)
            } label: {
              HStack {
                Circle().fill(Color(rgb: p.a)).frame(width: 20)
                Circle().fill(Color(rgb: p.b)).frame(width: 20)
                Text(p.name).foregroundStyle(s.palette.fg)
                Spacer()
                if s.theme == i { Image(systemName: "checkmark") }
              }
            }
          }
        }.listRowBackground(s.palette.card)
        Section("Во время матча") {
          Toggle("Вибрация", isOn: $haptic)
          Toggle("Звук важных очков", isOn: $sound)
          Toggle("Озвучивать счёт на iPhone", isOn: $voice)
          Toggle("Не гасить экран iPhone", isOn: $awake)
          Toggle("Счёт на экране блокировки", isOn: $live)
        }.listRowBackground(s.palette.card)
        Text(
          "Запись в «Здоровье» доступна в итогах матча. Требуются разрешение и подпись с HealthKit."
        ).font(.footnote).listRowBackground(Color.clear)
      }.navigationTitle("Настройки").scrollContentBackground(.hidden).background(s.palette.bg)
    }
  }
}
