import SwiftUI
import UniformTypeIdentifiers
import BuildCore

struct SettingsView: View {
    @Environment(TrainingStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @AppStorage("build.appearance") private var appearance = Appearance.system.rawValue
    @State private var editing = false
    @State private var exporting = false
    @State private var backup: BackupFile?
    @State private var recovery: ImportDraft?
    @State private var error: String?
    var body: some View {
        Form {
            if let plan = store.plan {
                Section("Race") {
                    LabeledContent("Marathon", value: plan.race)
                    LabeledContent("Goal", value: plan.goal.isEmpty ? "Not set" : plan.goal)
                    LabeledContent("Date", value: plan.raceDate ?? "Not set")
                    Button("Edit race details") { editing = true }
                }
            }
            Section("Appearance") {
                Picker("Theme", selection: $appearance) { ForEach(Appearance.allCases) { value in Text(value.title).tag(value.rawValue) } }.pickerStyle(.segmented)
            }
            GarminSection()
            Section {
                ImportControl(title: store.plan == nil ? "Import plan" : "Replace plan", prominent: false)
                ImportControl(title: "Restore backup", prominent: false)
                Button("Export backup", systemImage: "square.and.arrow.up") {
                    do { backup = BackupFile(data: try store.backupData()); exporting = true }
                    catch { self.error = error.localizedDescription }
                }.disabled(store.plan == nil)
                Button("Recover previous revision") {
                    do { recovery = try store.recoveryDraft() }
                    catch { self.error = "No readable previous revision is available. Restore an exported backup instead." }
                }
            } header: { Text("Training data") } footer: { Text("Stored on this iPhone. Export a backup before changing devices. Garmin keeps your runs, not your plan or reviews.") }
            Section {
                LabeledContent("App", value: "BUILD 1.0 · native preview")
                LabeledContent("Storage", value: "On this iPhone")
                LabeledContent("Pace", value: "min/km")
            }
        }
        .scrollContentBackground(.hidden).buildPage().navigationTitle("Settings")
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        .sheet(isPresented: $editing) { if let plan = store.plan { NavigationStack { GoalEditor(plan: plan) } } }
        .sheet(item: $recovery) { draft in NavigationStack { ImportPreview(draft: draft) } }
        .fileExporter(isPresented: $exporting, document: backup, contentType: .json, defaultFilename: "BUILD-backup-\(BuildCalendar.today())") { result in
            if case .failure(let issue) = result { error = issue.localizedDescription }
        }
        .buildError($error)
    }
}

struct GarminSection: View {
    @Environment(TrainingStore.self) private var store
    @State private var code = ""
    @State private var error: String?
    var body: some View {
        Section {
            if store.hasSyncCode {
                LabeledContent("Garmin", value: store.syncing ? "Syncing…" : "Connected")
                if let last = store.lastSync { LabeledContent("Last sync", value: last.formatted(.relative(presentation: .named))) }
                Button("Sync now", systemImage: "arrow.triangle.2.circlepath") { Task { await store.syncGarmin() } }.disabled(store.syncing)
                Button("Forget sync code", role: .destructive) { store.forgetSyncCode() }
            } else {
                SecureField("BUILD sync code", text: $code).textContentType(.password).autocorrectionDisabled().textInputAutocapitalization(.never)
                Button("Connect Garmin") {
                    do { try store.saveSyncCode(code); code = ""; Task { await store.syncGarmin() } }
                    catch { self.error = error.localizedDescription }
                }.disabled(code.isEmpty)
            }
            if let message = store.syncMessage { Text(message).font(.footnote).foregroundStyle(store.syncFailed ? .red : .secondary) }
        } header: { Text("Garmin") } footer: {
            Text("Runs sync through BUILD's server with your sync code, kept in this iPhone's Keychain. Your Garmin key never leaves the server.")
        }
        .buildError($error)
    }
}

struct GoalEditor: View {
    @Environment(TrainingStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State var plan: TrainingPlan
    @State private var dated = false
    @State private var raceDate = Date()
    @State private var manualStart = false
    @State private var startDate = Date()
    @State private var loaded = false
    @State private var error: String?
    var body: some View {
        Form {
            Section {
                TextField("Marathon", text: $plan.race)
                TextField("Goal time (h:mm:ss)", text: $plan.goal).keyboardType(.numbersAndPunctuation)
                Toggle("Set race date", isOn: $dated)
                if dated {
                    DatePicker("Race date", selection: $raceDate, displayedComponents: .date)
                    Toggle("Use a different start date", isOn: $manualStart)
                    if manualStart { DatePicker("Plan starts", selection: $startDate, displayedComponents: .date) }
                    else { LabeledContent("Plan starts", value: BuildCalendar.start(raceDate: BuildCalendar.today(raceDate), weeks: plan.weeks) ?? "Not set") }
                } else { Stepper("Current week: \(plan.currentWeek)", value: $plan.currentWeek, in: 1...plan.weeks) }
            }
        }
        .scrollContentBackground(.hidden).buildPage().navigationTitle("Race details").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) { Button("Save") {
                do {
                    guard !plan.race.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw BuildError.invalid("Enter a marathon name.") }
                    if !plan.goal.isEmpty && !["No time goal", "Your race goal"].contains(plan.goal) && BuildFormat.goalSeconds(plan.goal) == nil { throw BuildError.invalid("Use a goal such as 3:30:00, or leave it blank.") }
                    plan.raceDate = dated ? BuildCalendar.today(raceDate) : nil
                    if dated { plan.startDate = manualStart ? BuildCalendar.today(startDate) : BuildCalendar.start(raceDate: plan.raceDate!, weeks: plan.weeks) }
                    try store.savePlan(plan); dismiss()
                } catch { self.error = error.localizedDescription }
            }.buttonStyle(.glassProminent) }
        }
        .buildError($error)
        .onAppear {
            guard !loaded else { return }; loaded = true
            dated = BuildCalendar.pickerDate(plan.raceDate) != nil; raceDate = BuildCalendar.pickerDate(plan.raceDate) ?? Date()
            startDate = BuildCalendar.pickerDate(plan.startDate) ?? Date()
            manualStart = plan.startDate != nil && plan.startDate != plan.raceDate.flatMap { BuildCalendar.start(raceDate: $0, weeks: plan.weeks) }
        }
    }
}
