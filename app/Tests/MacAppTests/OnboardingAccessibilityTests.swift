import AppKit
import MacClient
import MacCore
import SwiftUI
import Testing
@testable import MacApp

// MARK: - Contrast (WCAG 2.1 AA)

@Test func onboardingTextMeetsAAContrastInLightAndDark() {
    #expect(abs(OB.contrast(.black, on: .white, dark: false) - 21) < 0.01)
    let text: [(String, NSColor)] = [("ink", .labelColor), ("ink2", OB.ink2Color), ("ok", OB.okColor)]
    for (name, color) in text {
        for dark in [false, true] {
            let ratio = OB.contrast(color, on: .windowBackgroundColor, dark: dark)
            #expect(ratio >= 4.5, "\(name), dark \(dark): \(ratio)")
        }
    }
}

// MARK: - VoiceOver labels on every screen
//
// SwiftUI builds its AppKit accessibility tree only for a connected
// accessibility client, so a test process sees an empty tree. Instead every
// onboarding control sets its label and hint through `obControl` (and every
// heading or status through `obLabel`), which records what it set while the
// real view body runs. Each screen is rendered once and the record checked.

@MainActor
func onboardingState() -> AppState {
    KeychainStore.service = "ai.creativalabs.mac.onboarding-tests"  // never the real keys
    let suite = "ai.creativalabs.mac.app.onboarding-tests"
    let store = UserDefaults(suiteName: suite)!  // never the real settings
    store.removePersistentDomain(forName: suite)
    let s = AppState(store: store)
    s.keyIsSaved = { _ in false }
    s.chatgptSignIn = .missing  // no `codex` process in tests
    s.provider = "OpenAI"
    s.model = "gpt-6-luna"
    s.captureMode = .screen
    s.voiceOn = true
    s.consent = Disclosure.Consent(accepted: Set(s.recipients(includeLive: false)))
    return s
}

/// Renders one screen and returns what it gave VoiceOver. Yields the main
/// actor first, so tests in other suites waiting on the main queue keep running.
@MainActor
func spoken(_ step: OnboardingStep, _ state: AppState) async -> [OBAccessibilityLog.Entry] {
    try? await Task.sleep(nanoseconds: 2_000_000)
    _ = NSApplication.shared
    OBAccessibilityLog.entries = []
    OBAccessibilityLog.recording = true
    defer { OBAccessibilityLog.recording = false }
    // Laid out as the app does, in a hosting view, so system controls are built too.
    let host = NSHostingView(rootView: OnboardingView(state: state, flow: .walked(to: step)).environment(\.onboardingStatic, true))
    host.frame = CGRect(origin: .zero, size: OnboardingView.size)
    host.layoutSubtreeIfNeeded()
    return OBAccessibilityLog.entries
}

/// What each screen must give VoiceOver, controls and text.
let expectedLabels: [OnboardingStep: [String]] = [
    .welcome: ["Mac", "Get started"],
    .model: ["Step 1 of 6: Model", "Pick your model", "ChatGPT plan", "OpenAI key", "Other providers", "Fully local",
             "OpenAI API key", "Check and save key", "Model name", "Just looking? Use the Demo model", "Back", "Skip", "Continue"],
    .share: ["Step 2 of 6: What is sent", "What is sent, and to whom", "Mac sends your screen",
             "Share", "Back", "I understand"],
    .permissions: ["Let Mac see, hear and act", "Accessibility: ", "Screen Recording: ", "Microphone: ", "Back", "Continue"],
    .voice: ["Talk to it", "to talk, in any app", "Speech to text",
             "Also speak replies", "Reply voice", "Play a test reply", "Skip", "Continue"],
    .modes: ["How it works with you", "Background", "Guide", "Private mode", "Press Escape twice to stop everything",
             "asks first", "Skip", "Continue"],
    .firstTry: ["Try it safely", "Show me", "Practice: ", "on your screen", "to open Mac from any app", "Open Mac at login",
                "Remember my recent tasks", "Back", "Done"],
]

@MainActor
@Test func everyOnboardingScreenGivesVoiceOverLabelsAndHints() async {
    let state = onboardingState()
    for step in OnboardingStep.allCases {
        let entries = await spoken(step, state)
        let labels = entries.map(\.label)
        #expect(entries.contains { $0.control }, "\(step.name): no controls")
        for want in expectedLabels[step] ?? [] {
            #expect(labels.contains { $0.contains(want) }, "\(step.name): nothing labelled \"\(want)\"")
        }
        for e in entries {
            #expect(!e.label.isEmpty, "\(step.name): an element with no label")
            if e.control { #expect(!(e.hint ?? "").isEmpty, "\(step.name): \"\(e.label)\" has no hint") }
        }
    }
}

@MainActor
@Test func skipIsNeverOfferedOnTheDisclosureOrPermissions() async {
    let state = onboardingState()
    for step in OnboardingStep.allCases {
        let offersSkip = await spoken(step, state).contains { $0.control && $0.label == "Skip" }
        #expect(offersSkip == OnboardingFlow.walked(to: step).canSkip, "\(step.name)")
        if step == .share || step == .permissions { #expect(!offersSkip, "\(step.name) offers Skip") }
    }
}

@MainActor
@Test func theDisclosureShownIsTheDisclosureTextWordForWord() async {
    let state = onboardingState()
    let entries = await spoken(.share, state)
    #expect(entries.contains { $0.label == state.disclosureText })
}
