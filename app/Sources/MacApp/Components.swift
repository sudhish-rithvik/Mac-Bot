import AppKit
import MacClient
import MacCore
import SwiftUI

typealias P = Theme.Palette
typealias T = Theme.Typography

/// The app's own icon, as macOS shows it.
struct AppIconMark: View {
    var size: CGFloat = 48
    var body: some View {
        Image(nsImage: NSApplication.shared.applicationIconImage)
            .resizable().interpolation(.high).frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// A shortcut, written the way macOS menus write it.
struct Keycap: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.callout.monospaced())
            .foregroundStyle(.secondary)
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 5))
    }
}

/// Dry-run | Background | Drive | Guide in the system's segmented control.
/// AppKit's own control, because SwiftUI's segmented picker cannot disable one segment.
struct ModeSegments: NSViewRepresentable {
    @Binding var mode: InputMode
    var driveAllowed: Bool

    func makeCoordinator() -> Coordinator { Coordinator(mode: $mode) }

    func makeNSView(context: Context) -> NSSegmentedControl {
        let modes = InputMode.allCases
        let c = NSSegmentedControl(labels: modes.map(\.title), trackingMode: .selectOne,
                                   target: context.coordinator, action: #selector(Coordinator.picked))
        c.segmentDistribution = .fillProportionally
        c.setAccessibilityLabel("Mode")
        c.setContentHuggingPriority(.defaultLow, for: .horizontal)
        return c
    }

    func updateNSView(_ c: NSSegmentedControl, context: Context) {
        context.coordinator.mode = $mode
        for (i, m) in InputMode.allCases.enumerated() {
            let off = m == .drive && !driveAllowed
            c.setEnabled(!off, forSegment: i)
            c.setToolTip(off ? "Turn on Allow Drive mode in Settings first" : m.note, forSegment: i)
            if m == mode { c.selectedSegment = i }
        }
    }

    final class Coordinator: NSObject {
        var mode: Binding<InputMode>
        init(mode: Binding<InputMode>) { self.mode = mode }
        @objc func picked(_ c: NSSegmentedControl) {
            let modes = InputMode.allCases
            guard modes.indices.contains(c.selectedSegment) else { return }
            mode.wrappedValue = Array(modes)[c.selectedSegment]
        }
    }
}

extension InputMode {
    var title: String {
        switch self {
        case .dryRun: return "Dry-run"
        case .background: return "Background"
        case .drive: return "Drive"
        case .guide: return "Guide"
        }
    }
    var note: String {
        switch self {
        case .dryRun: return "Shows what it would do. Nothing is clicked."
        case .background: return "Acts in your apps while you keep working. Your pointer stays put."
        case .drive: return "Uses your real mouse and keyboard. Move to take over."
        case .guide: return "Explains, points and draws. You do the clicking; it never acts."
        }
    }
}

/// Status symbol for a step or task.
struct StepGlyph: View {
    let status: Step.Status
    var body: some View {
        Group {
            switch status {
            case .done: Image(systemName: "checkmark.circle.fill").foregroundStyle(P.landed)
            case .active: ProgressView().controlSize(.mini)
            case .waiting: Image(systemName: "pause.circle.fill").foregroundStyle(P.hold)
            case .todo: Image(systemName: "circle").foregroundStyle(.tertiary)
            case .failed: Image(systemName: "xmark.circle.fill").foregroundStyle(P.cutaway)
            }
        }
        .frame(width: 16, height: 16)
        .accessibilityHidden(true)
    }
}

func formatDuration(_ s: Double) -> String {
    if s < 10 { return String(format: "%.1f s", s) }
    if s < 60 { return String(format: "%.0f s", s) }
    if s < 3600 { return String(format: "%.0f min", s / 60) }
    return String(format: "%.0f h", s / 3600)
}
