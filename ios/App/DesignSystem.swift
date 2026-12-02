import SwiftUI
import BuildCore

enum BuildDesign {
    static let paper = Color("Paper")
    static let surface = Color("Surface")
    static let accent = Color.accentColor
    static let spacing: CGFloat = 28
    static func title(_ size: CGFloat = 38) -> Font { .system(size: size, weight: .medium, design: .serif) }
}

enum Appearance: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    var colorScheme: ColorScheme? { switch self { case .system: nil; case .light: .light; case .dark: .dark } }
}

struct PaperCard<Content: View>: View {
    let content: Content
    init(@ViewBuilder content: () -> Content) { self.content = content() }
    var body: some View {
        VStack(alignment: .leading, spacing: 22) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(26)
            .background(BuildDesign.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(.primary.opacity(0.06)))
    }
}

struct Metric: View {
    var title: String
    var value: String
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.system(.title3, design: .rounded).weight(.medium)).monospacedDigit()
        }.accessibilityElement(children: .combine)
    }
}

struct SectionLabel: View {
    var title: String
    var trailing: String? = nil
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.system(.title2, design: .serif).weight(.medium))
            Spacer()
            if let trailing { Text(trailing).font(.caption).foregroundStyle(.secondary) }
        }
    }
}

struct ScoreDial: View {
    let assessment: ProgressAssessment
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        ZStack {
            Circle().stroke(.primary.opacity(0.08), lineWidth: 5)
            Circle().trim(from: 0, to: Double(assessment.score ?? 0) / 100)
                .stroke(BuildDesign.accent, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(reduceMotion ? nil : .smooth(duration: 0.35), value: assessment.score)
            VStack(spacing: 2) {
                Text(assessment.score.map(String.init) ?? "—").font(.system(size: 46, weight: .regular, design: .serif)).monospacedDigit().contentTransition(.numericText())
                Text(assessment.score == nil ? "No score" : "/ 100").font(.caption2).foregroundStyle(.secondary)
            }
        }
        .frame(width: 124, height: 124)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(assessment.score.map { "BUILD Progress \($0) out of 100" } ?? "No progress score yet")
    }
}

struct WorkoutRow: View {
    let workout: Workout
    let status: String
    var body: some View {
        HStack(alignment: .top, spacing: 20) {
            Text(workout.day.uppercased()).font(.system(.caption, design: .monospaced).weight(.medium))
                .foregroundStyle(.secondary).frame(width: 34, alignment: .leading).padding(.top, 4)
            VStack(alignment: .leading, spacing: 8) {
                Text(workout.typeName).font(.caption).foregroundStyle(workout.isKey ? BuildDesign.accent : .secondary)
                Text(workout.title).font(.body.weight(.medium)).foregroundStyle(.primary)
                if let km = workout.distanceKm { Text("\(BuildFormat.distance(km)) km").font(.subheadline).foregroundStyle(.secondary) }
                Text(status).font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }.padding(.vertical, 14)
    }
}

extension View {
    func buildPage() -> some View { self.background(BuildDesign.paper) }
    func buildError(_ message: Binding<String?>) -> some View {
        alert("Unable to save", isPresented: Binding(get: { message.wrappedValue != nil }, set: { if !$0 { message.wrappedValue = nil } })) {
            Button("OK", role: .cancel) { message.wrappedValue = nil }
        } message: { Text(message.wrappedValue ?? "") }
    }
}
