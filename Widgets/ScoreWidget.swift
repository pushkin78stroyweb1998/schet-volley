import ActivityKit
import SwiftUI
import WidgetKit

@main struct ScoreBundle: WidgetBundle { var body: some Widget { CourtWidget() } }
struct CourtWidget: Widget {
  var body: some WidgetConfiguration {
    ActivityConfiguration(for: ScoreAttributes.self) { context in
      VStack {
        HStack {
          Label("Счет", systemImage: "volleyball.fill")
          Spacer()
          Text(context.state.top)
        }.font(.caption.bold())
        HStack {
          cell(context.state, 0)
          cell(context.state, 1)
        }
      }.padding().foregroundStyle(.white).activityBackgroundTint(.black)
    } dynamicIsland: { context in
      let s = context.state
      return DynamicIsland {
        DynamicIslandExpandedRegion(.leading) { cell(s, 0) }
        DynamicIslandExpandedRegion(.trailing) { cell(s, 1) }
        DynamicIslandExpandedRegion(.bottom) { Text(s.top) }
      } compactLeading: {
        Text("\(s.scores[0])").foregroundStyle(Color(rgb: s.colors[0]))
      } compactTrailing: {
        Text("\(s.scores[1])").foregroundStyle(Color(rgb: s.colors[1]))
      } minimal: {
        Text("\(s.scores[0]):\(s.scores[1])").font(.caption2).minimumScaleFactor(0.5)
      }
    }
  }
  func cell(_ s: ScoreAttributes.ContentState, _ i: Int) -> some View {
    HStack {
      if s.server == i { Image(systemName: "volleyball.fill") }
      Text(s.names[i]).font(.caption.bold())
      Text("\(s.scores[i])").font(.title.bold())
    }.lineLimit(1).minimumScaleFactor(0.5).padding(6).frame(maxWidth: .infinity).foregroundStyle(
      Palette.text(s.colors[i])
    ).background(Color(rgb: s.colors[i]), in: RoundedRectangle(cornerRadius: 14))
  }
}
