import SwiftUI
import Charts
import BuildCore

struct ProgressView: View {
    @Environment(TrainingStore.self) private var store
    @State private var selectedWeek: Int?
    var body: some View {
        ScrollView {
            if let plan = store.plan {
                let assessment = store.assessment
                let weeks = (1...plan.weeks).map { TrainingEngine.week($0, data: store.data) }
                VStack(alignment: .leading, spacing: 32) {
                    Text("Progress").font(BuildDesign.title(40)).padding(.vertical, 16)
                    PaperCard {
                        SectionLabel(title: "Training execution")
                        HStack(spacing: 26) {
                            ScoreDial(assessment: assessment)
                            VStack(alignment: .leading, spacing: 12) {
                                Metric(title: "Reviews", value: "\(assessment.reviewed)/\(assessment.due)")
                                Metric(title: "Coverage", value: assessment.coverage.formatted(.percent.precision(.fractionLength(0))))
                            }
                        }
                        DisclosureGroup("Calculation") {
                            VStack(alignment: .leading, spacing: 12) {
                                Text("Reviewed sessions are weighted by purpose. Older weeks retain 90% of their weight each week. Unreviewed work is not counted as missed.")
                                if let execution = assessment.execution { Text("\(execution.formatted(.number.precision(.fractionLength(1)))) weighted execution − \(assessment.missedPenalty) adjustment = \(assessment.score ?? 0), rounded and limited to 0–100.") }
                                Text("Explicit misses add 4 points of adjustment for key work or 1 for other work, capped at 12. This score is not a validated measure of race readiness.")
                            }.font(.footnote).foregroundStyle(.secondary).padding(.top, 12)
                        }
                    }
                    PaperCard {
                        SectionLabel(title: "Distance", trailing: "km")
                        Chart(weeks) { week in
                            BarMark(x: .value("Week", week.week), y: .value("Distance", week.specifiedKm)).position(by: .value("Series", "Specified")).foregroundStyle(by: .value("Series", "Specified"))
                            BarMark(x: .value("Week", week.week), y: .value("Distance", week.recordedKm)).position(by: .value("Series", "Recorded")).foregroundStyle(by: .value("Series", "Recorded"))
                            if week.week == selectedWeek { RuleMark(x: .value("Week", week.week)).foregroundStyle(.secondary.opacity(0.4)) }
                        }
                        .chartForegroundStyleScale(["Specified": Color.secondary.opacity(0.28), "Recorded": BuildDesign.accent])
                        .chartXSelection(value: $selectedWeek).frame(height: 220)
                        .accessibilityLabel("Weekly specified and reviewed recorded distance")
                        if let week = weeks.first(where: { $0.week == selectedWeek }) {
                            Text("Week \(week.week): \(BuildFormat.distance(week.recordedKm)) km recorded / \(BuildFormat.distance(week.specifiedKm)) km specified\(week.partial ? " (partial)" : "").").font(.footnote).foregroundStyle(.secondary)
                        } else { Text("Select a week for details.").font(.footnote).foregroundStyle(.secondary) }
                        if weeks.contains(where: \.partial) { Text("Blank distances are excluded. Recorded distance includes reviewed runs only.").font(.footnote).foregroundStyle(.secondary) }
                    }
                    PaperCard {
                        SectionLabel(title: "Weekly execution")
                        Chart(weeks.filter { $0.execution != nil }) { week in
                            LineMark(x: .value("Week", week.week), y: .value("Execution", week.execution ?? 0)).foregroundStyle(BuildDesign.accent)
                            PointMark(x: .value("Week", week.week), y: .value("Execution", week.execution ?? 0)).foregroundStyle(BuildDesign.accent)
                        }.chartYScale(domain: 0...100).chartXSelection(value: $selectedWeek).frame(height: 180)
                        if let week = weeks.first(where: { $0.week == selectedWeek }) {
                            Text(week.execution.map { "Week \(week.week): \(Int($0.rounded())) / 100 · \(week.reviewed) reviewed" } ?? "Week \(week.week): no reviews").font(.footnote).foregroundStyle(.secondary)
                        }
                        Text("Weeks without reviews have no score.").font(.footnote).foregroundStyle(.secondary)
                    }
                    PaperCard {
                        SectionLabel(title: "Execution outlook")
                        if let outlook = assessment.outlook {
                            Text("\(outlook)").font(BuildDesign.title(48)).monospacedDigit()
                            LabeledContent("Evidence confidence", value: assessment.confidence)
                        } else {
                            Text("Gathering evidence").font(.headline)
                            Text("Needs 4 reviews, 1 key session and 30% weighted coverage.").font(.subheadline).foregroundStyle(.secondary)
                        }
                        Text("This forecasts plan execution, not a marathon finish time.").font(.footnote).foregroundStyle(.secondary)
                        DisclosureGroup("Method") {
                            Text("Overall execution 35%, key sessions 40%, recent work 25%, adjusted for trend and explicit misses. Confidence describes evidence coverage, not the probability of reaching your goal.").font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                }.padding(24).padding(.bottom, 24).frame(maxWidth: 680)
            }
        }.buildPage().navigationTitle("Progress").navigationBarTitleDisplayMode(.inline)
    }
}
