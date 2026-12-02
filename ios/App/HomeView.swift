import SwiftUI
import BuildCore

struct HomeView: View {
    @Environment(TrainingStore.self) private var store
    var body: some View {
        ScrollView {
            if let plan = store.plan {
                let week = BuildCalendar.currentWeek(plan)
                let progress = store.assessment
                let summary = TrainingEngine.week(week, data: store.data)
                VStack(alignment: .leading, spacing: 36) {
                    raceHeader(plan)
                    if let run = store.pending.first {
                        PaperCard {
                            SectionLabel(title: "Review run", trailing: "\(store.pending.count) pending")
                            Text(run.name).font(BuildDesign.title(28))
                            HStack(spacing: 32) { Metric(title: "Distance", value: "\(BuildFormat.distance(run.distanceKm)) km"); Metric(title: "Pace", value: BuildFormat.pace(seconds: run.movingSeconds, km: run.distanceKm)) }
                            NavigationLink { ActivityReviewView(activity: run) } label: { Text("Review").frame(maxWidth: .infinity).padding(.vertical, 7) }.buttonStyle(.glassProminent)
                        }
                    } else if let workout = TrainingEngine.upcoming(store.data).first {
                        PaperCard {
                            SectionLabel(title: "Next session", trailing: workout.typeName)
                            Text(workout.title).font(BuildDesign.title(30))
                            Text(workout.target).font(.subheadline).foregroundStyle(.secondary)
                            if let date = BuildCalendar.scheduled(workout, in: plan), let dateValue = BuildCalendar.pickerDate(date) {
                                Text(dateValue, format: .dateTime.weekday(.wide).day().month(.abbreviated)).font(.caption).foregroundStyle(.secondary)
                            } else { Text("Week \(workout.week) · \(workout.day)").font(.caption).foregroundStyle(.secondary) }
                            NavigationLink { WorkoutDetailView(workout: workout) } label: { Text("View session").frame(maxWidth: .infinity).padding(.vertical, 7) }.buttonStyle(.glassProminent)
                        }
                    }
                    PaperCard {
                        SectionLabel(title: "BUILD Progress")
                        HStack(spacing: 26) {
                            ScoreDial(assessment: progress)
                            VStack(alignment: .leading, spacing: 10) {
                                Text(progress.score == nil ? "Awaiting reviews" : "Training execution").font(.headline)
                                Text("\(progress.reviewed) of \(progress.due) due sessions reviewed").font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                        HStack { Text("Evidence coverage"); Spacer(); Text(progress.coverage, format: .percent.precision(.fractionLength(0))).monospacedDigit() }.font(.caption).foregroundStyle(.secondary)
                        SwiftUI.ProgressView(value: progress.coverage)
                    }
                    PaperCard {
                        SectionLabel(title: "Week \(week)", trailing: "\(summary.reviewed)/\(summary.count) reviewed")
                        HStack(alignment: .firstTextBaseline, spacing: 32) {
                            Metric(title: "Recorded", value: "\(BuildFormat.distance(summary.recordedKm)) km")
                            Metric(title: summary.partial ? "Specified · partial" : "Planned", value: "\(BuildFormat.distance(summary.specifiedKm)) km")
                        }
                        HStack(spacing: 0) {
                            ForEach(BuildCalendar.days, id: \.self) { day in
                                let sessions = plan.sessions.filter { $0.week == week && $0.day == day }
                                let done = !sessions.isEmpty && sessions.allSatisfy { store.data.assessments[$0.id] != nil || $0.type == "rest" }
                                VStack(spacing: 12) {
                                    Text(String(day.prefix(1))).font(.caption).foregroundStyle(.secondary)
                                    Circle().fill(done ? BuildDesign.accent : .primary.opacity(0.08)).frame(width: 9, height: 9)
                                }.frame(maxWidth: .infinity).accessibilityLabel("\(day): \(done ? "reviewed" : sessions.isEmpty ? "no session" : "planned")")
                            }
                        }.padding(.vertical, 8)
                    }
                    if plan.raceDate == nil { Text("Add a race date in Settings to enable dated matching.").font(.footnote).foregroundStyle(.secondary) }
                }.padding(24).padding(.bottom, 24).frame(maxWidth: 680)
            }
        }
        .buildPage().navigationTitle("BUILD").navigationBarTitleDisplayMode(.inline)
    }
    @ViewBuilder private func raceHeader(_ plan: TrainingPlan) -> some View {
        VStack(alignment: .leading, spacing: 26) {
            Text(plan.race).font(BuildDesign.title(40)).fixedSize(horizontal: false, vertical: true)
            HStack(alignment: .top, spacing: 32) {
                Metric(title: "Goal", value: plan.goal.isEmpty ? "Not set" : plan.goal)
                if let seconds = BuildFormat.goalSeconds(plan.goal) { Metric(title: "Goal pace", value: BuildFormat.pace(seconds: seconds, km: 42.195)) }
            }
            if let days = BuildCalendar.daysUntil(plan.raceDate) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(String(max(0, days))).font(.system(size: 54, weight: .regular, design: .serif)).monospacedDigit()
                    Text(days < 0 ? "Race complete" : "days to race").font(.subheadline).foregroundStyle(.secondary)
                }
            }
            Rectangle().fill(BuildDesign.accent).frame(width: 44, height: 3).accessibilityHidden(true)
        }.padding(.vertical, 20)
    }
}
