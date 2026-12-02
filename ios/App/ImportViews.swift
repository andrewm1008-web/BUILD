import SwiftUI
import UniformTypeIdentifiers
import BuildCore

struct ImportControl: View {
    @Environment(TrainingStore.self) private var store
    var title: String
    var prominent: Bool
    @State private var choosing = false
    @State private var draft: ImportDraft?
    @State private var error: String?
    var body: some View {
        Group {
            if prominent { Button(title) { choosing = true }.buttonStyle(.glassProminent).controlSize(.large) }
            else { Button(title) { choosing = true }.buttonStyle(.glass).controlSize(.large) }
        }
        .fileImporter(isPresented: $choosing, allowedContentTypes: [.json, .commaSeparatedText]) { result in
            do {
                let url = try result.get(), access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
                guard size <= 10_000_000 else { throw BuildError.invalid("Choose a file under 10 MB.") }
                draft = try PlanImporter.parse(Data(contentsOf: url), filename: url.lastPathComponent)
            } catch { self.error = error.localizedDescription }
        }
        .sheet(item: $draft) { draft in NavigationStack { ImportPreview(draft: draft) } }
        .buildError($error)
    }
}

struct ImportPreview: View {
    @Environment(TrainingStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let draft: ImportDraft
    @State private var plan: TrainingPlan
    @State private var suggestions: [ClassificationSuggestion]
    @State private var chosen: Set<String> = []
    @State private var dated: Bool
    @State private var raceDate: Date
    @State private var manualStart: Bool
    @State private var startDate: Date
    @State private var error: String?
    init(draft: ImportDraft) {
        self.draft = draft
        let plan = draft.snapshot.plan!
        _plan = State(initialValue: plan); _suggestions = State(initialValue: ClassificationSuggestion.all(in: plan))
        _dated = State(initialValue: BuildCalendar.pickerDate(plan.raceDate) != nil)
        _raceDate = State(initialValue: BuildCalendar.pickerDate(plan.raceDate) ?? Date())
        _manualStart = State(initialValue: plan.startDate != nil && plan.startDate != plan.raceDate.flatMap { BuildCalendar.start(raceDate: $0, weeks: plan.weeks) })
        _startDate = State(initialValue: BuildCalendar.pickerDate(plan.startDate) ?? Date())
    }
    var body: some View {
        Form {
            Section {
                Text("\(plan.sessions.count) sessions · \(plan.weeks) weeks").font(.headline)
                if draft.isBackup { Text("\(draft.snapshot.activities.count) runs · \(draft.snapshot.assessments.count) reviews").foregroundStyle(.secondary) }
            }
            if !draft.isBackup {
                Section("Plan") {
                    TextField("Plan name", text: $plan.name)
                    TextField("Marathon", text: $plan.race)
                    TextField("Goal time (h:mm:ss)", text: $plan.goal).keyboardType(.numbersAndPunctuation)
                    Toggle("Set race date", isOn: $dated)
                    if dated {
                        DatePicker("Race date", selection: $raceDate, displayedComponents: .date)
                        Toggle("Use a different start date", isOn: $manualStart)
                        if manualStart { DatePicker("Plan starts", selection: $startDate, displayedComponents: .date) }
                        else { LabeledContent("Plan starts", value: BuildCalendar.start(raceDate: BuildCalendar.today(raceDate), weeks: plan.weeks) ?? "Not set") }
                    }
                }
                if !suggestions.isEmpty {
                    Section {
                        ForEach(suggestions) { suggestion in
                            if let workout = plan.sessions.first(where: { $0.id == suggestion.workoutID }) {
                                Toggle(isOn: Binding(get: { chosen.contains(suggestion.id) }, set: { selected in
                                    if selected { chosen.insert(suggestion.id) } else { chosen.remove(suggestion.id) }
                                })) {
                                    VStack(alignment: .leading, spacing: 8) {
                                        Text("W\(workout.week) · \(workout.day) · \(workout.title)")
                                        Text("\(suggestion.original.capitalized) → \(suggestion.proposed.capitalized)").font(.subheadline).foregroundStyle(BuildDesign.accent)
                                        Text(suggestion.reason).font(.caption).foregroundStyle(.secondary)
                                    }.padding(.vertical, 8)
                                }
                            }
                        }
                    } header: { Text("Optional type corrections") } footer: { Text("Original types are retained. Workout text and distances stay unchanged.") }
                }
            }
            Section("Sessions") {
                ForEach(1...plan.weeks, id: \.self) { week in
                    DisclosureGroup("Week \(week)") {
                        ForEach(plan.sessions.filter { $0.week == week }) { workout in
                            VStack(alignment: .leading, spacing: 8) {
                                Text("\(workout.day) · \(workout.title)")
                                Text(workout.target).font(.caption).foregroundStyle(.secondary)
                                Text(workout.distanceKm.map { "\(BuildFormat.distance($0)) km supplied" } ?? "Distance not specified").font(.caption).foregroundStyle(.secondary)
                            }.padding(.vertical, 10)
                        }
                    }
                }
            }
            if store.plan != nil {
                Section { Text(draft.isBackup ? "Replaces this iPhone’s current training. A previous revision is retained." : "Replaces the plan and clears its reviews. Existing runs are kept. A previous revision is retained.").font(.footnote).foregroundStyle(.secondary) }
            }
        }
        .scrollContentBackground(.hidden).buildPage().navigationTitle(draft.isBackup ? "Restore backup" : "Review import").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) { Button(draft.isBackup ? "Restore" : "Import", action: save).buttonStyle(.glassProminent) }
        }.buildError($error)
    }
    private func save() {
        do {
            var next = draft
            if !draft.isBackup {
                if dated {
                    plan.raceDate = BuildCalendar.today(raceDate)
                    plan.startDate = manualStart ? BuildCalendar.today(startDate) : BuildCalendar.start(raceDate: plan.raceDate!, weeks: plan.weeks)
                } else {
                    plan.raceDate = nil
                    // A supplied explicit start date stays intact if no race date is entered.
                }
                for suggestion in suggestions where chosen.contains(suggestion.id) {
                    if let index = plan.sessions.firstIndex(where: { $0.id == suggestion.workoutID }) {
                        plan.sessions[index].type = suggestion.proposed; plan.sessions[index].originalType = suggestion.original
                        plan.sessions[index].classificationNote = suggestion.reason
                    }
                }
                next.snapshot.plan = try plan.validated()
            }
            try store.importDraft(next); dismiss()
        } catch { self.error = error.localizedDescription }
    }
}
