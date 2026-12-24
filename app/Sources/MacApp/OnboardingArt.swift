import AppKit
import MacClient
import SwiftUI

/// The practice directory with the cursor doing the search (first try).
struct PracticeStage: View {
    let phase: GuidePhase

    static let size = CGSize(width: 600, height: 168)

    // Stage coordinates: the card's search field and button
    // (header 14 + 17, gap 10, field 28 high).
    static let card = CGRect(x: 40, y: 21, width: 380, height: 126)
    static let field = CGPoint(x: 40 + 16 + 150, y: 21 + 14 + 17 + 10 + 14)
    /// Near the button's right edge, so the cursor does not hide its label.
    static let search = CGPoint(x: 40 + 16 + 230 + 8 + 66, y: 21 + 14 + 17 + 10 + 20)
    static let rest = CGPoint(x: 500, y: 96)

    var query: String { phase.rawValue >= GuidePhase.typing.rawValue ? "Jev" : "" }
    var result: String { phase == .done ? "Results for Jev: Jev Lindqvist" : "No search yet" }

    var target: CGPoint {
        switch phase {
        case .idle, .asked: return Self.rest
        case .clickField, .typing: return Self.field
        case .pressSearch, .done: return Self.search
        }
    }

    var buddy: BuddyState {
        switch phase {
        case .idle: return .idle
        case .asked: return .thinking
        case .clickField, .typing, .pressSearch: return .working
        case .done: return .done
        }
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 5) {
                    ForEach([0xFF5F57, 0xFEBC2E, 0x28C840] as [UInt32], id: \.self) {
                        Circle().fill(Color(nsColor: NSColor(hex: $0))).frame(width: 9, height: 9)
                    }
                    Text("Practice: Directory").font(.system(size: 13, weight: .semibold)).foregroundStyle(.primary).padding(.leading, 8)
                }
                HStack(spacing: 8) {
                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass").font(.system(size: 11)).foregroundStyle(.secondary)
                        Text(query.isEmpty ? "Search people" : query).font(.system(size: 13))
                            .foregroundStyle(query.isEmpty ? .secondary : .primary)
                        Spacer()
                    }
                    .padding(.horizontal, 9).frame(width: 230, height: 28)
                    .background(RoundedRectangle(cornerRadius: 7).fill(Color(nsColor: .textBackgroundColor)))
                    .overlay(RoundedRectangle(cornerRadius: 7).stroke(phase == .clickField || phase == .typing ? P.accent : P.hairline,
                                                                      lineWidth: phase == .clickField || phase == .typing ? 2 : 1))
                    Text("Search").font(.system(size: 13, weight: .semibold)).foregroundStyle(.primary)
                        .frame(width: 76, height: 28)
                        .background(RoundedRectangle(cornerRadius: 7).fill(P.surfaceSunken))
                        .overlay(RoundedRectangle(cornerRadius: 7).stroke(phase == .pressSearch ? P.accent : P.hairline,
                                                                          lineWidth: phase == .pressSearch ? 2 : 1))
                }
                HStack(spacing: 6) {
                    if phase == .done {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(OB.ok)
                    }
                    Text(result).font(.system(size: 12, design: .monospaced)).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 16).padding(.top, 14)
            .frame(width: Self.card.width, height: Self.card.height, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: 12).fill(P.surface))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(P.hairline, lineWidth: 0.5))
            .compositingGroup()
            .shadow(color: .black.opacity(0.18), radius: 10, y: 5)
            .offset(x: Self.card.minX, y: Self.card.minY)

            if phase == .asked {
                Text("\u{201C}Search the directory for Jev\u{201D}")
                    .font(.system(size: 13, weight: .semibold)).foregroundStyle(.primary)
                    .padding(.horizontal, 12).frame(height: 32)
                    .background(Capsule().fill(P.surface))
                    .shadow(color: .black.opacity(0.14), radius: 8, y: 4)
                    .fixedSize()
                    .offset(x: 340, y: 36)
            }
            // The cursor's point sits on the target.
            BuddyView(state: buddy)
                .offset(x: target.x - Theme.Buddy.tip.x, y: target.y - Theme.Buddy.tip.y)
            if phase.running && phase != .asked {
                Text(phase.caption).font(.system(size: 12, weight: .semibold)).padding(.horizontal, 10).frame(height: 26)
                    .background(Capsule().fill(P.surface))
                    .overlay(Capsule().stroke(P.hairline, lineWidth: 0.5))
                    .fixedSize()
                    .offset(x: target.x + 46, y: target.y + 30)
            }
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .background(P.surfaceSunken, in: RoundedRectangle(cornerRadius: 10))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }
}
