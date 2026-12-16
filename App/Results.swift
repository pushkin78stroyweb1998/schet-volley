import HealthKit
import SwiftUI

struct History: View {
  @EnvironmentObject var s: Store
  var body: some View {
    NavigationStack {
      List {
        let games = s.library.items.filter { $0.board.done && !$0.board.stopped }
        if s.library.items.isEmpty {
          ContentUnavailableView("Пока нет матчей", systemImage: "volleyball")
        } else {
          Text(
            "Сыграно: \(games.count)  ·  Побед первой команды: \(games.filter{$0.board.wins[0]>$0.board.wins[1]}.count)"
          ).font(.footnote)
        }
        ForEach(s.library.items) { m in
          NavigationLink {
            Summary(m: m, active: false)
          } label: {
            VStack(alignment: .leading, spacing: 6) {
              HStack {
                Text(m.names.joined(separator: " — ")).bold()
                Spacer()
                Text(m.board.tally).bold()
              }
              Text(m.start.formatted(date: .abbreviated, time: .shortened) + " · " + m.rules.kind)
                .font(.footnote).foregroundStyle(.secondary)
              Text(m.board.results).font(.subheadline.monospacedDigit())
              if m.board.stopped || !m.board.done {
                Text("Неполный матч · \(m.board.score)").font(.footnote)
              }
            }
          }.listRowBackground(s.palette.card)
        }
      }.scrollContentBackground(.hidden).background(s.palette.bg).navigationTitle("История")
    }
  }
}
struct ResultCard: View {
  let m: Match, p: Palette
  var b: Board { m.board }
  var body: some View {
    VStack(spacing: 14) {
      Label(
        m.rules.kind + "  ·  " + m.start.formatted(date: .numeric, time: .omitted),
        systemImage: "volleyball.fill"
      ).font(.subheadline.bold())
      Text(
        b.stopped
          ? "Матч остановлен"
          : (b.done ? "Победа: " + m.names[b.wins[0] > b.wins[1] ? 0 : 1] : "Партия \(b.number)")
      ).font(.title2.bold()).multilineTextAlignment(.center)
      HStack(spacing: 6) {
        ForEach(0..<2, id: \.self) { i in
          let c = p.shade(i, m.colors[i])
          VStack {
            Text(m.names[i]).font(.headline).lineLimit(1).minimumScaleFactor(0.5)
            Text("\(b.wins[i])").font(.system(size: 72, weight: .heavy, design: .rounded))
          }.padding(10).frame(maxWidth: .infinity).foregroundStyle(Palette.text(c)).background(
            Color(rgb: c), in: RoundedRectangle(cornerRadius: 20))
        }
      }
      if !b.sets.isEmpty {
        Text(b.results).bold().monospacedDigit().minimumScaleFactor(0.6).lineLimit(1)
      }
      if !b.done || b.stopped { Text("Текущая партия: \(b.score)") }
      if let end = b.end, b.done {
        Text(
          "Длительность: "
            + Duration.seconds(max(0, Int(end.timeIntervalSince(m.start)))).formatted(
              .time(pattern: .hourMinuteSecond))
        ).font(.footnote)
      }
      Divider()
      row("Очки", b.total)
      row("Подачи", b.serves)
      row("Выиграно на подаче", b.breaksWon)
      row("Лучшая серия", b.best)
      Text("Счет  /  Волейбол").font(.caption.weight(.bold)).foregroundStyle(.secondary)
    }.padding(16).foregroundStyle(p.fg).background(p.card, in: RoundedRectangle(cornerRadius: 24))
  }
  func row(_ title: String, _ n: [Int]) -> some View {
    HStack {
      Text("\(n[0])").bold()
      Spacer()
      Text(title).font(.subheadline)
      Spacer()
      Text("\(n[1])").bold()
    }.monospacedDigit()
  }
}
struct Summary: View {
  @EnvironmentObject var s: Store
  let m: Match, active: Bool
  @State private var share: UIImage?
  @State private var confirm = false
  var body: some View {
    ScrollView {
      VStack(spacing: 14) {
        ResultCard(m: m, p: s.palette)
        if active {
          Button("Готово · новый матч") { s.dismissResult() }.buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
        if let share {
          let image = Image(uiImage: share)
          ShareLink(item: image, preview: SharePreview("Счет", image: image)) {
            Label("Поделиться итогом", systemImage: "square.and.arrow.up")
          }
        }
        if m.board.done && s.demo.isEmpty { WorkoutExport(m: m) }
        if active { Button("Отменить последнее действие") { confirm = true }.font(.footnote) }
      }.padding(16)
    }.background(s.palette.bg).onAppear {
      let renderer = ImageRenderer(
        content: ResultCard(m: m, p: s.palette).frame(width: 380).padding(18).background(
          s.palette.bg
        ).environment(\.colorScheme, s.palette.dark ? .dark : .light))
      renderer.scale = 3
      share = renderer.uiImage
    }.confirmationDialog(
      "Вернуться в матч? Экспорт в «Здоровье» не отменяется.", isPresented: $confirm,
      titleVisibility: .visible
    ) { Button("Вернуться") { s.undo() } }
  }
}
struct WorkoutExport: View {
  let m: Match
  @State private var status = ""
  @State private var busy = false
  @State private var confirm = false
  var key: String { "workout." + m.id.uuidString }
  var body: some View {
    VStack {
      if UserDefaults.standard.bool(forKey: key) {
        Label("Тренировка сохранена", systemImage: "checkmark.circle")
      } else {
        Button("Записать тренировку в «Здоровье»") { confirm = true }.disabled(busy)
      }
      if !status.isEmpty { Text(status).font(.footnote) }
    }.confirmationDialog(
      "Записать волейбол за весь матч? Если тренировка уже записана часами, не создавайте дубликат.",
      isPresented: $confirm, titleVisibility: .visible
    ) {
      Button("Сохранить") {
        busy = true
        Task { await export() }
      }
    }
  }
  @MainActor func export() async {
    defer { busy = false }
    guard !UserDefaults.standard.bool(forKey: key), let end = m.board.end, end > m.start,
      HKHealthStore.isHealthDataAvailable()
    else {
      status = "Сохранение недоступно"
      return
    }
    let store = HKHealthStore()
    let type = HKObjectType.workoutType()
    let hr = HKQuantityType(.heartRate)
    let energy = HKQuantityType(.activeEnergyBurned)
    do {
      try await store.requestAuthorization(toShare: [type], read: [hr, energy])
      guard store.authorizationStatus(for: type) == .sharingAuthorized else {
        status = "Нет разрешения на запись тренировок"
        return
      }
      let cfg = HKWorkoutConfiguration()
      cfg.activityType = .volleyball
      cfg.locationType = .unknown
      let builder = HKWorkoutBuilder(healthStore: store, configuration: cfg, device: nil)
      try await builder.beginCollection(at: m.start)
      try await builder.addMetadata([
        HKMetadataKeySyncIdentifier: m.id.uuidString, HKMetadataKeySyncVersion: 1,
      ])
      try await builder.endCollection(at: end)
      _ = try await builder.finishWorkout()
      UserDefaults.standard.set(true, forKey: key)
      status = "Волейбол"
      let range = HKQuery.predicateForSamples(
        withStart: m.start, end: end, options: .strictStartDate)
      let heart = HKStatisticsQueryDescriptor(
        predicate: .quantitySample(type: hr, predicate: range), options: .discreteAverage)
      let kcal = HKStatisticsQueryDescriptor(
        predicate: .quantitySample(type: energy, predicate: range), options: .cumulativeSum)
      if let result = try? await heart.result(for: store), let avg = result.averageQuantity() {
        status += " · \(Int(avg.doubleValue(for:HKUnit.count().unitDivided(by:.minute())))) уд/мин"
      }
      if let result = try? await kcal.result(for: store), let sum = result.sumQuantity() {
        status += " · \(Int(sum.doubleValue(for:.kilocalorie()))) ккал"
      }
    } catch { status = "Проверьте разрешения и подпись HealthKit: " + error.localizedDescription }
  }
}
