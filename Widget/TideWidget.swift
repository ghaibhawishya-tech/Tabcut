import ActivityKit
import AppIntents
import SwiftUI
import TideCore
import WidgetKit

@main
struct TideWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: SpendActivity.self) { context in
            VStack(alignment: .leading, spacing: 10) {
                Label("PaisaTide", systemImage: "drop.fill").font(.caption.bold()).foregroundStyle(.mint)
                summary(context)
                choices(context)
            }
            .padding(16)
            .activityBackgroundTint(Color(red: 0.06, green: 0.10, blue: 0.10))
            .widgetURL(URL(string: "paisatide://review"))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 7) {
                        summary(context)
                        choices(context)
                    }.padding(.horizontal, 9).padding(.bottom, 6)
                }
            } compactLeading: {
                Image(systemName: "drop.fill").foregroundStyle(tint(context))
            } compactTrailing: {
                Text(rupees(context.attributes.amount)).font(.caption.bold()).lineLimit(1).minimumScaleFactor(0.55)
            } minimal: {
                Image(systemName: "drop.fill").foregroundStyle(tint(context))
            }
            .keylineTint(tint(context))
            .widgetURL(URL(string: "paisatide://review"))
        }
    }

    func tint(_ context: ActivityViewContext<SpendActivity>) -> Color {
        context.state.category.flatMap(Bucket.init(rawValue:))?.tint ?? .mint
    }

    func summary(_ context: ActivityViewContext<SpendActivity>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(rupees(context.attributes.amount)) · \(context.attributes.payee)")
                .font(.system(.headline, design: .rounded)).lineLimit(1)
            Text(context.state.category.map { "\($0) ✓" } ?? "What was this?")
                .font(.caption).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    func choices(_ context: ActivityViewContext<SpendActivity>) -> some View {
        if context.state.category == nil {
            HStack(spacing: 5) {
                ForEach(Bucket.suggestions, id: \.self) { bucket in
                    Button(intent: CategorizeSpend(id: context.attributes.entryID, bucket: bucket, demo: context.attributes.demo)) {
                        Text(bucket.rawValue).font(.caption2.bold())
                            .frame(maxWidth: .infinity, minHeight: 30)
                            .background(bucket.tint.opacity(0.19), in: Capsule())
                            .foregroundStyle(bucket.tint)
                    }.buttonStyle(.plain)
                }
            }
        }
    }
}
