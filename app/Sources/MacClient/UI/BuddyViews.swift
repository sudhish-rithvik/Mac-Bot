import SwiftUI

/// The cursor's outline: a classic Mac arrow whose point is at `Theme.Buddy.tip`.
/// Drawn in the 48 pt cursor box and scaled to `rect`.
public struct CursorShape: Shape {
    public init() {}
    /// From the point, in points at full size.
    static let outline: [CGPoint] = [
        CGPoint(x: 0, y: 0), CGPoint(x: 0, y: 33), CGPoint(x: 7.8, y: 26), CGPoint(x: 12.8, y: 37.6),
        CGPoint(x: 18.4, y: 35.2), CGPoint(x: 13.4, y: 23.8), CGPoint(x: 24, y: 23.8),
    ]
    public func path(in rect: CGRect) -> Path {
        let k = rect.width / Theme.Buddy.size, tip = Theme.Buddy.tip
        var path = Path()
        path.addLines(Self.outline.map { CGPoint(x: rect.minX + (tip.x + $0.x) * k, y: rect.minY + (tip.y + $0.y) * k) })
        path.closeSubpath()
        return path
    }
}

/// A round badge at the arrow's tail, like the ones macOS adds to its own
/// pointer (the green plus while copying): what the task is doing now.
struct CursorBadge: View {
    let state: BuddyState
    let time: Double
    static let center = CGPoint(x: 35, y: 34)

    var symbol: String? {
        switch state {
        case .paused, .waiting: return "pause.fill"
        case .error: return "exclamationmark"
        case .done: return "checkmark"
        default: return nil
        }
    }

    var body: some View {
        Group {
            if state == .thinking {
                ZStack {
                    Circle().fill(Theme.Palette.surface)
                    Circle().stroke(Theme.Palette.accent.opacity(0.25), lineWidth: 2.5).padding(3.5)
                    Circle().trim(from: 0, to: 0.3)
                        .stroke(Theme.Palette.accent, style: StrokeStyle(lineWidth: 2.5, lineCap: .round)).padding(3.5)
                        .rotationEffect(.degrees(Theme.Motion.reduce ? -90 : time.truncatingRemainder(dividingBy: 1) * 360))
                }
            } else if let symbol {
                Image(systemName: symbol).font(.system(size: 9, weight: .heavy)).foregroundStyle(.white)
                    .frame(width: 18, height: 18)
                    .background(Circle().fill(state.dot))
                    .overlay(Circle().stroke(.white, lineWidth: 1.5))
            }
        }
        .frame(width: 18, height: 18)
        .position(Self.center)
        .transition(.scale.combined(with: .opacity))
    }
}

/// The large arrow cursor with its state effects. 48 x 48, point at `Theme.Buddy.tip`.
public struct BuddyView: View {
    public let state: BuddyState
    public var micLevel: Double = 0
    public var time: Double = 0
    public var breath: Double = 0
    public var burst: Double? = nil  // seconds since a done burst started

    public init(state: BuddyState, micLevel: Double = 0, time: Double = 0, breath: Double = 0, burst: Double? = nil) {
        self.state = state
        self.micLevel = micLevel
        self.time = time
        self.breath = breath
        self.burst = burst
    }

    /// The arrow's point as an anchor: scaling and tilting never move it off its target.
    public static let hotspot = UnitPoint(x: Theme.Buddy.tip.x / Theme.Buddy.size, y: Theme.Buddy.tip.y / Theme.Buddy.size)

    /// Where the view's centre goes so that its point is at `p`.
    public static func center(pointingAt p: CGPoint) -> CGPoint {
        CGPoint(x: p.x - Theme.Buddy.tip.x + Theme.Buddy.size / 2, y: p.y - Theme.Buddy.tip.y + Theme.Buddy.size / 2)
    }

    func ring(_ color: Color, width: CGFloat, scale: Double, opacity: Double) -> some View {
        Circle().stroke(color, lineWidth: width).frame(width: 28, height: 28)
            .scaleEffect(scale).opacity(opacity).position(Theme.Buddy.tip)
    }

    public var body: some View {
        let reduce = Theme.Motion.reduce
        let round = { (w: CGFloat) in StrokeStyle(lineWidth: w, lineCap: .round, lineJoin: .round) }
        ZStack {
            // Your voice, and a finished task, ripple out from the point.
            if state == .listening {
                ring(Theme.Palette.accent, width: 2, scale: reduce ? 1.2 : 0.8 + micLevel * 0.8, opacity: reduce ? 0.2 + micLevel * 0.5 : 0.6)
                if !reduce { ring(Theme.Palette.accent, width: 1.5, scale: 1.1 + micLevel * 1.2, opacity: 0.25) }
            }
            if let b = burst, b < 0.6 {
                ring(Theme.Palette.landed, width: 2.5, scale: 0.5 + 1.5 * (b / 0.6), opacity: 0.6 * (1 - b / 0.6))
            }
            ZStack {
                // Round-joined strokes under the fill round the corners.
                if Theme.Accessibility.increaseContrast { CursorShape().stroke(.black, style: round(8)) }
                CursorShape().stroke(.white, style: round(5.5))
                CursorShape().stroke(Theme.Palette.accent, style: round(1.5))
                CursorShape().fill(Theme.Palette.accent)
            }
            .compositingGroup()
            .shadow(color: .black.opacity(0.30), radius: 3, y: 2)
            CursorBadge(state: state, time: time)
        }
        .frame(width: Theme.Buddy.size, height: Theme.Buddy.size)
        .scaleEffect(1 + 0.03 * breath, anchor: Self.hotspot)
        .animation(.easeInOut(duration: Theme.Duration.fast), value: state)
        .accessibilityHidden(true)
    }
}

/// Capsule under the cursor: state dot, word, stop button.
public struct LabelPill: View {
    public let state: BuddyState
    public let text: String
    public var time: Double = 0
    public var onStop: () -> Void

    public init(state: BuddyState, text: String, time: Double = 0, onStop: @escaping () -> Void) {
        self.state = state
        self.text = text
        self.time = time
        self.onStop = onStop
    }

    public var body: some View {
        HStack(spacing: 7) {
            Circle().fill(state.dot).frame(width: 6, height: 6)
                .opacity(state == .listening ? 0.55 + 0.45 * cos(2 * .pi * time / 1.2) : 1)
            labelText
            Button(action: onStop) {
                ZStack {
                    Circle().fill(Theme.Palette.ink.opacity(0.10))
                    RoundedRectangle(cornerRadius: 1.5).fill(Theme.Palette.ink).frame(width: 7, height: 7)
                }
                .frame(width: 18, height: 18)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Stop task")
        }
        .padding(.leading, 10)
        .padding(.trailing, 4)
        .frame(height: 26)
        .floatingSurface(Capsule(), material: .ultraThinMaterial)
        .fixedSize()
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Mac, \(text)")
    }

    @ViewBuilder var labelText: some View {
        let t = Text(text).font(Theme.Typography.label).foregroundStyle(Theme.Palette.ink)
        if state == .thinking && !Theme.Motion.reduce {
            let phase = time.truncatingRemainder(dividingBy: 1.1) / 1.1
            t.overlay(
                LinearGradient(stops: [.init(color: .clear, location: max(0, phase - 0.25)),
                                       .init(color: Theme.Palette.sky, location: phase),
                                       .init(color: .clear, location: min(1, phase + 0.25))],
                               startPoint: .leading, endPoint: .trailing)
                    .mask(t)
            )
        } else {
            t.contentTransition(.interpolate)
        }
    }
}

/// Countdown ring + summary + Cancel / Now. Replaces the label pill.
public struct ConfirmPill: View {
    public let summary: String
    public let remaining: Double
    public let total: Double
    public var hovering = false
    public var onApprove: () -> Void
    public var onCancel: () -> Void

    public init(summary: String, remaining: Double, total: Double, hovering: Bool = false,
                onApprove: @escaping () -> Void, onCancel: @escaping () -> Void)
    {
        self.summary = summary
        self.remaining = remaining
        self.total = total
        self.hovering = hovering
        self.onApprove = onApprove
        self.onCancel = onCancel
    }

    public var body: some View {
        let secs = Int(remaining.rounded(.up))
        HStack(spacing: 8) {
            ZStack {
                Circle().stroke(hovering ? Theme.Palette.hold.opacity(0.2) : Theme.Palette.ink.opacity(0.12), lineWidth: 2.2)
                Circle().trim(from: 0, to: total > 0 ? remaining / total : 0)
                    .stroke(Theme.Palette.hold, style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text("\(secs)").font(Theme.Typography.monoStrong).foregroundStyle(Theme.Palette.ink)
            }
            .frame(width: 22, height: 22)
            Text(summary).font(Theme.Typography.label).foregroundStyle(Theme.Palette.ink).lineLimit(1)
            Text("in \(secs) s").font(Theme.Typography.callout.monospacedDigit()).foregroundStyle(Theme.Palette.ink2)
            Rectangle().fill(Theme.Palette.hairline).frame(width: 0.5, height: 18)
            Button("Cancel", action: onCancel)
                .buttonStyle(PillTextButton(color: Theme.Palette.ink, filled: true))
                .keyboardShortcut(.cancelAction)
            Button("Now", action: onApprove)
                .buttonStyle(PillTextButton(color: Theme.Palette.accent, filled: false))
                .keyboardShortcut(.defaultAction)
        }
        .padding(.leading, 6)
        .padding(.trailing, 6)
        .frame(height: 34)
        .floatingSurface(Capsule(), material: .ultraThinMaterial)
        .fixedSize()
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Mac wants to \(summary.lowercased()) in \(secs) seconds")
        .accessibilityAction(named: "Cancel", onCancel)
        .accessibilityAction(named: "Do it now", onApprove)
    }
}

struct PillTextButton: ButtonStyle {
    let color: Color
    let filled: Bool
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.Typography.label)
            .foregroundStyle(color)
            .padding(.horizontal, 9)
            .frame(height: 22)
            .background(Capsule().fill(filled ? Theme.Palette.ink.opacity(configuration.isPressed ? 0.14 : 0.07) : .clear))
            .contentShape(Capsule())
    }
}

/// Rounded bubble with a tail toward the cursor.
public struct BubbleShape: Shape {
    public var tailOnLeft: Bool
    public func path(in r: CGRect) -> Path {
        let tail: CGFloat = 8
        let rect = CGRect(x: tailOnLeft ? r.minX + tail : r.minX, y: r.minY, width: r.width - tail, height: r.height)
        var p = Path(roundedRect: rect, cornerRadius: min(Theme.Radius.bubble, rect.height / 2), style: .continuous)
        let cy = r.midY
        if tailOnLeft {
            p.move(to: CGPoint(x: rect.minX + 1, y: cy - 5))
            p.addQuadCurve(to: CGPoint(x: r.minX, y: cy), control: CGPoint(x: rect.minX - 2, y: cy - 1))
            p.addQuadCurve(to: CGPoint(x: rect.minX + 1, y: cy + 5), control: CGPoint(x: rect.minX - 2, y: cy + 1))
        } else {
            p.move(to: CGPoint(x: rect.maxX - 1, y: cy - 5))
            p.addQuadCurve(to: CGPoint(x: r.maxX, y: cy), control: CGPoint(x: rect.maxX + 2, y: cy - 1))
            p.addQuadCurve(to: CGPoint(x: rect.maxX - 1, y: cy + 5), control: CGPoint(x: rect.maxX + 2, y: cy + 1))
        }
        return p
    }
}

public struct SpeechBubble: View {
    public let bubble: BuddyModel.Bubble
    public let time: Double
    public let tailOnLeft: Bool

    public var body: some View {
        let shown = String(bubble.text.prefix(bubble.visible(at: time)))
        HStack(spacing: 1) {
            Text(shown)
                .font(Theme.Typography.bubble)
                .foregroundStyle(bubble.style == .transcript ? Theme.Palette.ink2 : Theme.Palette.ink)
            if bubble.style == .transcript {
                Rectangle().fill(Theme.Palette.accent).frame(width: 1.5, height: 15)
                    .opacity(time.truncatingRemainder(dividingBy: 1) < 0.5 ? 1 : 0)
            }
        }
        .lineLimit(4)
        .frame(maxWidth: 240 - 24, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.vertical, 9)
        .padding(.leading, 12 + (tailOnLeft ? 8 : 0))
        .padding(.trailing, 12 + (tailOnLeft ? 0 : 8))
        .floatingSurface(BubbleShape(tailOnLeft: tailOnLeft), material: .regularMaterial)
        .opacity(bubble.opacity(at: time))
        .offset(y: -4 * (1 - bubble.opacity(at: time)))
        .accessibilityHidden(true)
    }
}
