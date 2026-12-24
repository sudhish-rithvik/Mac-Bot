import AppKit
import MacClient
import SwiftUI

/// Onboarding look: system controls on the window's own background. The two
/// text colours that differ from the system's are here because
/// `secondaryLabelColor` and `systemGreen` text miss WCAG AA (4.5:1); the
/// contrast test measures them on the real window background, light and dark.
enum OB {
    static let ink2Color = pair(0x55555A, 0xB4B4BA)
    static let okColor = pair(0x176C30, 0x4FD39A)

    static let ink = Color.primary
    static let ink2 = Color(nsColor: ink2Color)
    static let ok = Color(nsColor: okColor)

    private static func pair(_ light: UInt32, _ dark: UInt32) -> NSColor {
        NSColor(name: nil) { app in
            NSColor(hex: app.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light)
        }
    }

    // MARK: - WCAG

    /// `text` as drawn over `background` in one appearance: their contrast ratio.
    static func contrast(_ text: NSColor, on background: NSColor, dark: Bool) -> Double {
        var ratio = 0.0
        NSAppearance(named: dark ? .darkAqua : .aqua)?.performAsCurrentDrawingAppearance {
            guard let t = text.usingColorSpace(.sRGB), let b = background.usingColorSpace(.sRGB) else { return }
            let a = t.alphaComponent
            func mix(_ x: CGFloat, _ y: CGFloat) -> Double { Double(x * a + y * (1 - a)) }
            let lt = luminance(mix(t.redComponent, b.redComponent), mix(t.greenComponent, b.greenComponent), mix(t.blueComponent, b.blueComponent))
            let lb = luminance(Double(b.redComponent), Double(b.greenComponent), Double(b.blueComponent))
            ratio = (max(lt, lb) + 0.05) / (min(lt, lb) + 0.05)
        }
        return ratio
    }

    private static func luminance(_ r: Double, _ g: Double, _ b: Double) -> Double {
        func ch(_ c: Double) -> Double { c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return 0.2126 * ch(r) + 0.7152 * ch(g) + 0.0722 * ch(b)
    }
}

extension NSColor {
    convenience init(hex: UInt32) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

// MARK: - VoiceOver

/// What the onboarding views gave VoiceOver while rendering. Tests turn it on,
/// render each screen and check that every control has a label and a hint.
@MainActor
enum OBAccessibilityLog {
    struct Entry: Equatable { let label: String; let hint: String?; let control: Bool }
    static var recording = false
    static var entries: [Entry] = []
    static func note(_ e: Entry) { if recording { entries.append(e) } }
}

extension View {
    /// A control: label and hint for VoiceOver (and the onboarding accessibility test).
    /// Pass `value` only for hand-made controls: system ones report their own.
    @MainActor @ViewBuilder
    func obControl(_ label: String, hint: String, value: String? = nil) -> some View {
        let _ = OBAccessibilityLog.note(.init(label: label, hint: hint, control: true))
        if let value {
            accessibilityLabel(label).accessibilityHint(hint).accessibilityValue(value)
        } else {
            accessibilityLabel(label).accessibilityHint(hint)
        }
    }

    /// Something VoiceOver reads that is not a control (a heading, a status).
    @MainActor
    func obLabel(_ label: String) -> some View {
        OBAccessibilityLog.note(.init(label: label, hint: nil, control: false))
        return accessibilityLabel(label)
    }
}

// MARK: - Rows

/// Rows in one system group box, with dividers between them.
struct OBGroup<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 10) { content }
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// One option in a radio group: icon, title, one line, and who gets the data.
struct OBChoiceRow: View {
    let icon: String
    let title: String
    let line: String
    var footnote: String?
    let selected: Bool
    var enabled = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: selected ? "largecircle.fill.circle" : "circle")
                    .foregroundStyle(selected ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline)
                    Text(footnote.map { "\(line) \($0)." } ?? line).font(.callout).foregroundStyle(OB.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Image(systemName: icon).font(.title3).foregroundStyle(OB.ink2).frame(width: 26)
            }
            .padding(.horizontal, 4).padding(.vertical, 2)
            .contentShape(Rectangle())
            .opacity(enabled ? 1 : 0.5)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .obControl(title, hint: [line, footnote].compactMap { $0 }.joined(separator: " "),
                   value: selected ? "Selected" : "Not selected")
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }
}

/// A label with a segmented control at the trailing edge.
struct OBSegments<V: Hashable>: View {
    let label: String
    let options: [(value: V, title: String)]
    @Binding var selection: V

    var body: some View {
        HStack {
            Text(label).accessibilityHidden(true)
            Spacer(minLength: 12)
            Picker(label, selection: $selection) {
                ForEach(options, id: \.value) { Text($0.title).tag($0.value) }
            }
            .pickerStyle(.segmented).labelsHidden().fixedSize()
            .obControl(label, hint: "Choose " + options.map(\.title).joined(separator: " or "))
        }
    }
}

/// A title, an explanation and a system switch at the trailing edge.
struct OBSwitch: View {
    let title: String
    var detail: String?
    @Binding var isOn: Bool
    var hint: String

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let detail {
                    Text(detail).font(.callout).foregroundStyle(OB.ink2).fixedSize(horizontal: false, vertical: true)
                }
            }
            .accessibilityHidden(true)
            Spacer(minLength: 8)
            Toggle(title, isOn: $isOn).toggleStyle(.switch).labelsHidden()
                .obControl(title, hint: hint)
        }
    }
}

/// "On" with a check, or "Off" with an empty circle: never colour alone.
struct OBStatusTag: View {
    let on: Bool
    var onText = "On"
    var offText = "Off"
    var body: some View {
        Label(on ? onText : offText, systemImage: on ? "checkmark.circle.fill" : "circle")
            .font(.callout).foregroundStyle(on ? OB.ok : OB.ink2)
    }
}
