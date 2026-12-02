import SwiftUI
import BuildCore

struct PlanView: View {
    @Environment(TrainingStore.self) private var store
    @State private var selectedWeek = 1
    @State private var filter = "All"
    private let filters = ["All", "Key", "Unreviewed"]
    var body: some View {
        List {
            if let plan = store.plan {
                Section {
                    Picker("Week", selection: $selectedWeek) { ForEach(1...plan.weeks, id: \.self) { Text("Week \($0)").tag($0) } }
                    Picker("Sessions", selection: $filter) { ForEach(filters, id: \.self) { Text($0) } }.pickerStyle(.segmented).listRowSeparator(.hidden)
                }
                Section {
                    let summary = TrainingEngine.week(selectedWeek, data: store.data)
                    HStack { Metric(title: summary.partial ? "Specified · partial" : "Planned", value: "\(BuildFormat.distance(summary.specifiedKm)) km"); Spacer(); Metric(title: "Reviewed", value: "\(summary.reviewed)/\(summary.count)") }.padding(.vertical, 12)
                }
                Section {
                    let workouts = plan.sessions.filter { $0.week == selectedWeek && (filter == "All" || filter == "Key" && $0.isKey || filter == "Unreviewed" && store.data.assessments[$0.id] == nil && $0.type != "rest") }
                    if workouts.isEmpty { Text("No sessions in this view.").foregroundStyle(.secondary).padding(.vertical, 24) }
                    ForEach(workouts) { workout in
                        NavigationLink { WorkoutDetailView(workout: workout) } label: { WorkoutRow(workout: workout, status: store.status(workout)) }
                    }
                } header: { Text("Week \(selectedWeek)") }
                Section { ImportControl(title: "Replace plan", prominent: false) }
            }
        }
        .scrollContentBackground(.hidden).buildPage()
        .listSectionSpacing(.custom(26)).navigationTitle("Plan")
        .onAppear { if let plan = store.plan { selectedWeek = BuildCalendar.currentWeek(plan) } }
    }
}

struct WorkoutDetailView: View {
    @Environment(TrainingStore.self) private var store
    let workout: Workout
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 30) {
                Text(workout.typeName).font(.caption).foregroundStyle(BuildDesign.accent)
                Text(workout.title).font(BuildDesign.title(36))
                Text("Week \(workout.week) · \(workout.day)").font(.subheadline).foregroundStyle(.secondary)
                PaperCard {
                    Text("Prescribed").font(.headline)
                    Text(workout.target)
                    if let km = workout.distanceKm { Metric(title: "Supplied distance", value: "\(BuildFormat.distance(km)) km") }
                    else if workout.isRunning { Text("Distance not specified").font(.footnote).foregroundStyle(.secondary) }
                    if !workout.objective.isEmpty { Text(workout.objective).font(.subheadline).foregroundStyle(.secondary) }
                    if let details = workout.details, details != workout.target { Text(details).font(.subheadline).foregroundStyle(.secondary) }
                    if let original = workout.originalType { Text("Imported as \(original); changed to \(workout.type) during review.").font(.footnote).foregroundStyle(.secondary) }
                }
                if workout.type == "rest" {
                    Text("No execution review required.").foregroundStyle(.secondary)
                } else {
                    NavigationLink { ReviewEditor(workout: workout, activity: store.run(for: workout)) } label: {
                        Text(store.data.assessments[workout.id] == nil ? "Review session" : "Edit review").frame(maxWidth: .infinity).padding(.vertical, 8)
                    }.buttonStyle(.glassProminent)
                }
            }.padding(28).frame(maxWidth: 680, alignment: .leading)
        }.buildPage().navigationTitle("Session").navigationBarTitleDisplayMode(.inline)
    }
}
