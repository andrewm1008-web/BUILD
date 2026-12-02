import SwiftUI
import BuildCore

struct RunsView: View {
    @Environment(TrainingStore.self) private var store
    @State private var addingRun = false
    var body: some View {
        List {
            Section("Ready to review") {
                if store.syncFailed, let message = store.syncMessage { Text(message).font(.footnote).foregroundStyle(.red) }
                if store.pending.isEmpty { Text("No runs awaiting review.").foregroundStyle(.secondary).padding(.vertical, 20) }
                ForEach(store.pending) { run in
                    NavigationLink { ActivityReviewView(activity: run) } label: {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(run.name).font(.headline)
                            Text("\(run.date) · \(BuildFormat.distance(run.distanceKm)) km · \(BuildFormat.pace(seconds: run.movingSeconds, km: run.distanceKm))").font(.subheadline).foregroundStyle(.secondary)
                            if store.matches[run.id] != nil { Text("Matched to plan").font(.caption).foregroundStyle(BuildDesign.accent) }
                        }.padding(.vertical, 14)
                    }
                }
            }
            Section("Reviewed") {
                let sessions = store.plan?.sessions.filter { store.data.assessments[$0.id]?.activityId != nil } ?? []
                if sessions.isEmpty { Text("No saved run reviews.").foregroundStyle(.secondary).padding(.vertical, 20) }
                ForEach(sessions) { workout in
                    if let run = store.run(for: workout) {
                        NavigationLink { ActivityReviewView(activity: run) } label: { WorkoutRow(workout: workout, status: store.status(workout)) }
                    }
                }
            }
            Section { Button("Add run", systemImage: "plus") { addingRun = true } }
        }
        .scrollContentBackground(.hidden).buildPage().listSectionSpacing(.custom(26)).navigationTitle("Review")
        .refreshable { await store.syncGarmin() }
        .sheet(isPresented: $addingRun) { NavigationStack { AddRunView() } }
    }
}

struct ActivityReviewView: View {
    @Environment(TrainingStore.self) private var store
    let activity: Activity
    @State private var selectedID = ""
    @State private var loaded = false
    var body: some View {
        Form {
            Section(activity.name) {
                LabeledContent("Date", value: activity.date)
                LabeledContent("Distance", value: "\(BuildFormat.distance(activity.distanceKm)) km")
                LabeledContent("Moving time", value: BuildFormat.duration(activity.movingSeconds))
                LabeledContent("Average pace", value: BuildFormat.pace(seconds: activity.movingSeconds, km: activity.distanceKm))
            }
            Section("Planned session") {
                Picker("Match", selection: $selectedID) {
                    Text("Choose a session").tag("")
                    ForEach(availableSessions) { workout in Text("W\(workout.week) · \(workout.day) · \(workout.title)").tag(workout.id) }
                }.pickerStyle(.navigationLink)
                if let workout = store.plan?.sessions.first(where: { $0.id == selectedID }) {
                    NavigationLink { ReviewEditor(workout: workout, activity: activity) } label: { Text("Review session").frame(maxWidth: .infinity).padding(.vertical, 8) }.buttonStyle(.glassProminent)
                }
            }
        }
        .scrollContentBackground(.hidden).buildPage().navigationTitle("Run").navigationBarTitleDisplayMode(.inline)
        .onAppear {
            guard !loaded else { return }; loaded = true
            selectedID = store.data.assessments.first(where: { $0.value.activityId == activity.id })?.key ?? store.matches[activity.id] ?? ""
        }
    }
    private var availableSessions: [Workout] {
        store.plan?.sessions.filter { workout in workout.isRunning && (store.data.assessments[workout.id]?.activityId == nil || store.data.assessments[workout.id]?.activityId == activity.id) } ?? []
    }
}

struct ReviewEditor: View {
    @Environment(TrainingStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let workout: Workout
    let activity: Activity?
    @State private var outcome = 0
    @State private var distance = ""
    @State private var movingTime = ""
    @State private var effort = ""
    @State private var notes = ""
    @State private var error: String?
    @State private var loaded = false
    @State private var removing = false
    var body: some View {
        Form {
            Section {
                Text(workout.title).font(.system(.title2, design: .serif))
                Text(workout.target).foregroundStyle(.secondary)
                if let km = workout.distanceKm { LabeledContent("Prescribed distance", value: "\(BuildFormat.distance(km)) km") }
            }
            if let activity {
                let evidence = WorkoutEvidence(workout: workout, activity: activity)
                Section("Observed") { ForEach(evidence.observations, id: \.self) { Text($0).font(.subheadline) } }
                Section("Interpretation") { Text(evidence.interpretation).font(.subheadline) }
                Section {
                    DisclosureGroup("Evidence limits") { Text(evidence.limitations).font(.footnote).foregroundStyle(.secondary) }
                    if let saved = savedReview, (saved.actualDistanceKm != nil && saved.actualDistanceKm != activity.distanceKm) || (saved.movingSeconds != nil && saved.movingSeconds != activity.movingSeconds) {
                        Text("Fields retain your saved review; observations use the recording.").font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
            Section("Execution") {
                Picker("Outcome", selection: $outcome) {
                    Text("Choose").tag(0)
                    ForEach(ReviewOutcome.allCases.filter { activity == nil || $0 != .missed }) { value in Text(value.label).tag(value.rawValue) }
                }
                DisclosureGroup("Scoring") {
                    Text("As planned 100 · Mostly 84 · Modified 58 · Missed 15. Key sessions and recent work carry more weight. Explicit misses add an adjustment.").font(.footnote).foregroundStyle(.secondary)
                    Text("Modified scores 58 even when adapting was the right decision.").font(.footnote).foregroundStyle(.secondary)
                }
            }
            Section("Context · optional") {
                if workout.isRunning {
                    TextField("Distance (km)", text: $distance).keyboardType(.decimalPad)
                    TextField("Moving time (h:mm:ss)", text: $movingTime).keyboardType(.numbersAndPunctuation)
                }
                TextField("Effort (1–10)", text: $effort).keyboardType(.numberPad)
                TextField("Notes", text: $notes, axis: .vertical).lineLimit(3...8)
            }
            if store.data.assessments[workout.id] != nil {
                Section { Button("Remove review", role: .destructive) { removing = true } }
            }
        }
        .scrollContentBackground(.hidden).buildPage().navigationTitle("Review").navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Save", action: save).buttonStyle(.glassProminent).disabled(outcome == 0) } }
        .buildError($error)
        .confirmationDialog("Remove this review?", isPresented: $removing, titleVisibility: .visible) {
            Button("Remove review", role: .destructive) { do { try store.removeReview(for: workout); dismiss() } catch { self.error = error.localizedDescription } }
        } message: { Text("The run stays available for review.") }
        .onAppear {
            guard !loaded else { return }; loaded = true
            let old = savedReview
            outcome = old?.score ?? 0; notes = old?.notes ?? ""
            if let km = old?.actualDistanceKm ?? activity?.distanceKm { distance = String(km) }
            if let seconds = old?.movingSeconds ?? activity?.movingSeconds, seconds > 0 { movingTime = BuildFormat.clock(seconds) }
            if let rpe = old?.rpe { effort = String(Int(rpe)) }
        }
    }
    private var savedReview: WorkoutReview? {
        store.data.assessments[workout.id] ?? activity.flatMap { run in store.data.assessments.values.first { $0.activityId == run.id } }
    }
    private func save() {
        do {
            guard let chosen = ReviewOutcome(rawValue: outcome) else { throw BuildError.invalid("Choose an outcome.") }
            func number(_ text: String, label: String) throws -> Double? {
                guard !text.isEmpty else { return nil }
                guard let n = Double(text.replacingOccurrences(of: ",", with: ".")), n.isFinite else { throw BuildError.invalid("Enter a valid \(label).") }
                return n
            }
            let km = try number(distance, label: "distance"), rpe = try number(effort, label: "effort")
            if let rpe, rpe.rounded() != rpe { throw BuildError.invalid("Effort must be a whole number from 1 to 10.") }
            let review = WorkoutReview(outcome: chosen, notes: notes, activityId: activity?.id,
                                       actualDistanceKm: chosen == .missed ? 0 : km, movingSeconds: try BuildFormat.seconds(movingTime), rpe: rpe)
            try store.saveReview(review, for: workout); dismiss()
        } catch { self.error = error.localizedDescription }
    }
}

struct AddRunView: View {
    @Environment(TrainingStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var name = "Run"
    @State private var date = Date()
    @State private var distance = ""
    @State private var time = ""
    @State private var error: String?
    var body: some View {
        Form {
            Section {
                TextField("Name", text: $name)
                DatePicker("Date", selection: $date, displayedComponents: .date)
                TextField("Distance (km)", text: $distance).keyboardType(.decimalPad)
                TextField("Moving time (h:mm:ss)", text: $time).keyboardType(.numbersAndPunctuation)
            }
        }
        .scrollContentBackground(.hidden).buildPage().navigationTitle("Add run")
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) { Button("Save") {
                do {
                    guard let km = Double(distance.replacingOccurrences(of: ",", with: ".")), km > 0, let seconds = try BuildFormat.seconds(time), seconds > 0 else { throw BuildError.invalid("Enter a distance and moving time.") }
                    try store.addActivity(Activity(name: name.isEmpty ? "Run" : name, date: BuildCalendar.today(date), distanceKm: km, movingSeconds: seconds)); dismiss()
                } catch { self.error = error.localizedDescription }
            }.buttonStyle(.glassProminent) }
        }.buildError($error)
    }
}
