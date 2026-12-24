import AppKit
import SwiftUI

/// Mac design tokens, built on the system's own colours and text styles, so the
/// app follows the user's accent colour, light or dark mode and Increase Contrast.
public enum Theme {
    /// Light/dark colour from two hex values.
    static func dynamic(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { app in
            let isDark = app.bestMatch(from: [.darkAqua, .vibrantDark, .accessibilityHighContrastDarkAqua]) != nil
            return NSColor(hex: isDark ? dark : light)
        })
    }

    public enum Palette {
        /// The colour chosen in System Settings > Appearance: controls and the cursor.
        public static let accent = Color(nsColor: .controlAccentColor)
        /// Default ink for on-screen drawings. The model is told its drawings are
        /// orange (brain/prompt.py), so this one does not follow the accent.
        public static let canopy = dynamic(0xFF6233, 0xFF7246)
        public static let sky = Color(nsColor: .systemBlue)
        public static let hold = Color(nsColor: .systemOrange)
        public static let cutaway = Color(nsColor: .systemRed)
        public static let landed = Color(nsColor: .systemGreen)
        public static let ink = Color(nsColor: .labelColor)
        public static let ink2 = Color(nsColor: .secondaryLabelColor)
        /// Glyphs and dots only: too faint for text.
        public static let ink3 = Color(nsColor: .tertiaryLabelColor)
        public static let hairline = Color(nsColor: .separatorColor)
        public static let surface = Color(nsColor: .windowBackgroundColor)
        public static let surfaceSunken = Color(nsColor: .quaternarySystemFill)
    }

    public enum Typography {
        public static let title = Font.title2.weight(.semibold)
        public static let headline = Font.headline
        public static let body = Font.body
        public static let bubble = Font.system(size: 13.5, weight: .medium)
        public static let label = Font.callout.weight(.medium)
        public static let callout = Font.callout
        public static let caption = Font.subheadline
        public static let mono = Font.system(.subheadline, design: .monospaced)
        public static let monoStrong = Font.system(.subheadline, design: .monospaced, weight: .semibold)
    }

    public enum Radius {
        public static let bubble: CGFloat = 14, card: CGFloat = 12
    }

    public enum Motion {
        public static var reduce: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
        static func spring(_ r: Double, _ d: Double) -> Animation {
            reduce ? .easeOut(duration: 0.2) : .spring(response: r, dampingFraction: d)
        }
        public static var snappy: Animation { spring(0.28, 0.82) }
        public static var buddy: Animation { spring(0.42, 0.72) }
        public static var soft: Animation { spring(0.55, 0.90) }
        public static var pop: Animation { spring(0.32, 0.60) }
    }

    public enum Duration {
        public static let micro = 0.12, fast = 0.18, base = 0.24, slow = 0.40
    }

    /// The on-screen cursor: a large arrow in a square box.
    public enum Buddy {
        public static let size: CGFloat = 48
        /// The hotspot inside the box: the arrow's point.
        public static let tip = CGPoint(x: 5, y: 4)
        /// From the hotspot to the middle of the arrow.
        public static let tipToCenter = CGSize(width: 12, height: 19)
        /// Beside the user's own pointer, clear of it.
        public static let restOffset = CGSize(width: 26, height: 22)
        public static let breathPeriod: Double = 3.6
        public static func flightDuration(_ d: CGFloat) -> Double { min(max(Double(d) / 900, 0.55), 1.2) / speed.factor }

        /// How fast the companion glides to a target (Settings > Drawings).
        public enum Speed: String, CaseIterable, Sendable {
            case slow, normal, fast
            public var factor: Double { self == .slow ? 0.65 : self == .fast ? 1.6 : 1 }
        }
        nonisolated(unsafe) public static var speed: Speed = .normal
        public static func arcLift(_ d: CGFloat) -> CGFloat { min(d * 0.22, 110) }
        public static let trailSamples = 12
        public static let trailStep: Double = 0.022
        public static let maxTilt: Double = 18
        /// From the arrow's middle to the label pill, and to a speech bubble's tail.
        public static let pillGap: CGFloat = 30
        public static let bubbleGap: CGFloat = 28
    }

    public enum Accessibility {
        public static var increaseContrast: Bool { NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast }
        public static var reduceTransparency: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency }
    }
}

/// What the cursor shows. One mapping from protocol labels, in one place.
public enum BuddyState: String, CaseIterable, Sendable {
    case idle, listening, thinking, working, waiting, paused, error, done

    public init(label: String) {
        switch label {
        case "Listening": self = .listening
        case "Thinking": self = .thinking
        case "Working": self = .working
        case "Paused": self = .paused
        case "Waiting for you": self = .waiting
        default: self = .idle
        }
    }

    public var word: String {
        switch self {
        case .idle: return ""
        case .listening: return "Listening"
        case .thinking: return "Thinking"
        case .working: return "Working"
        case .waiting: return "Waiting for you"
        case .paused: return "Paused"
        case .error: return "Error"
        case .done: return "Done"
        }
    }

    public var dot: Color {
        switch self {
        case .waiting, .paused: return Theme.Palette.hold
        case .error: return Theme.Palette.cutaway
        case .done: return Theme.Palette.landed
        default: return Theme.Palette.accent
        }
    }
}

extension NSColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }
}

/// Material that honours Reduce Transparency and Increase Contrast.
public struct FloatingSurface<S: Shape>: ViewModifier {
    let shape: S
    let material: Material
    public func body(content: Content) -> some View {
        let solid = Theme.Accessibility.reduceTransparency || Theme.Accessibility.increaseContrast
            || ProcessInfo.processInfo.environment["MAC_BOT_SOLID"] == "1"
        content
            .background {
                if solid {
                    shape.fill(Theme.Palette.surface)
                } else {
                    shape.fill(material).overlay(shape.fill(Theme.Palette.surface.opacity(0.55)))
                }
            }
            .overlay(shape.stroke(Theme.Accessibility.increaseContrast ? Theme.Palette.ink.opacity(0.35) : Theme.Palette.hairline,
                                  lineWidth: Theme.Accessibility.increaseContrast ? 1 : 0.5))
            .shadow(color: .black.opacity(0.16), radius: 9, y: 6)
            .shadow(color: .black.opacity(0.10), radius: 1, y: 1)
    }
}

extension View {
    public func floatingSurface<S: Shape>(_ shape: S, material: Material = .ultraThinMaterial) -> some View {
        modifier(FloatingSurface(shape: shape, material: material))
    }
}
