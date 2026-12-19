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
                Label("Tabcut", systemImage: "scissors").font(.caption.bold()).foregroundStyle(.black)
                summary(context)
                choices(context, light: true)
            }
            .padding(16)
            .foregroundStyle(.black)
            .activityBackgroundTint(Color(red: 0.97, green: 0.91, blue: 1))
            .activitySystemActionForegroundColor(.black)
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
                Image(systemName: "scissors").foregroundStyle(tint(context))
            } compactTrailing: {
                Text(rupees(context.attributes.amount)).font(.caption.bold()).lineLimit(1).minimumScaleFactor(0.55)
            } minimal: {
                Image(systemName: "scissors").foregroundStyle(tint(context))
            }
            .keylineTint(tint(context))
            .widgetURL(URL(string: "paisatide://review"))
        }
    }

    func tint(_ context: ActivityViewContext<SpendActivity>) -> Color {
        context.state.category.flatMap(Bucket.init(rawValue:))?.tint ?? Color(red: 0.82, green: 0.99, blue: 0.24)
    }

    func summary(_ context: ActivityViewContext<SpendActivity>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(rupees(context.attributes.amount)) · \(context.attributes.payee)")
                .font(.system(.headline, design: .rounded)).lineLimit(1)
            Text(context.state.category.map { "\($0) ✓" } ?? "What was this?")
                .font(.caption).opacity(0.76)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    func choices(_ context: ActivityViewContext<SpendActivity>, light: Bool = false) -> some View {
        if context.state.category == nil {
            HStack(spacing: 5) {
                ForEach(context.attributes.credit ? [Bucket.income, .refund, .other, .ignore] : Bucket.suggestions, id: \.self) { bucket in
                    Button(intent: CategorizeSpend(id: context.attributes.entryID, bucket: bucket, demo: context.attributes.demo)) {
                        Text(bucket.rawValue).font(.caption2.bold())
                            .frame(maxWidth: .infinity, minHeight: 30)
                            .background(bucket.tint.opacity(0.19), in: Capsule())
                            .foregroundStyle(light ? bucket.ledgerInk : bucket.tint)
                    }.buttonStyle(.plain)
                }
            }
        }
    }
}
