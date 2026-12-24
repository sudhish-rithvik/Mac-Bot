import AppKit
import MacClient
import MacCore
import SwiftUI

/// First run: seven screens, one idea each (MacCore `OnboardingFlow`
/// holds the order and the gates). Laid out like a macOS setup assistant:
/// a symbol, a title, system controls, and Back and Continue along the bottom.
///
/// Gates kept from before: nothing is captured or sent before the disclosure
/// is accepted for everyone who would receive data (`AppState.connect()`
/// still refuses on its own), Skip never passes the disclosure or the
/// permissions page, and the only step that can send (a dry run on your own
/// screen) needs the consent at that moment.
struct OnboardingView: View {
    @ObservedObject var state: AppState
    @StateObject var perms = PermissionsModel()
    @StateObject var mic = MicrophonePermission()
    @State var flow: OnboardingFlow
    @State var keyDraft = KeychainDraft()
    @StateObject var keyCheck = APIKeyCheck()
    @State var apps: [String] = []
    @State var guide: GuidePhase
    @State var guideTask: Task<Void, Never>?
    @State var launchAtLogin = false
    @State var launchNote: String?
    @State var welcomePreview = false
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Environment(\.onboardingStatic) var isStatic
    /// Screenshots only: Accessibility, Screen Recording, Microphone as shown.
    var previewGrants: [Bool]?
    var finish: () -> Void

    static let size = CGSize(width: 680, height: 680)

    init(state: AppState, flow: OnboardingFlow = OnboardingFlow(), guide: GuidePhase = .idle,
         previewGrants: [Bool]? = nil, finish: @escaping () -> Void = {}) {
        self.state = state
        _flow = State(initialValue: flow)
        _guide = State(initialValue: guide)
        self.previewGrants = previewGrants
        self.finish = finish
    }

    var facts: OnboardingFlow.Facts { OnboardingFlow.Facts(consentCovered: state.disclosureAccepted) }

    var body: some View {
        ZStack {
            Group {
                if flow.step == .welcome { welcome } else { stepPage }
            }
            .id(flow.step)
            .transition(pageTransition)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .onAppear {
            perms.poll()
            mic.refresh()
            apps = SettingsView.appChoices(state.privateApp)
            launchAtLogin = state.loginItem.isOn
            launchNote = state.loginItem.note
        }
        .onDisappear {
            perms.stopPolling()
            guideTask?.cancel()
            state.testVoice?.stop()
        }
        // Back from System Settings: pick up a switch turned on there.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            mic.refresh()
            perms.refresh()
        }
    }

    var pageTransition: AnyTransition {
        reduceMotion ? .opacity
            : .asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                          removal: .move(edge: .leading).combined(with: .opacity))
    }

    var pageAnimation: Animation {
        reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.5, dampingFraction: 0.88)
    }

    // MARK: - Moves

    func move(_ change: (inout OnboardingFlow) -> Bool) {
        var f = flow
        guard change(&f) else { return }
        if f.finished { complete(); return }
        withAnimation(pageAnimation) { flow = f }
    }

    func primary() {
        switch flow.step {
        case .share:
            state.acceptDisclosure()
            move { $0.next(facts) }
        default:
            move { $0.next(facts) }
        }
    }

    func complete() {
        guideTask?.cancel()
        state.testVoice?.stop()
        state.onboarded = true
        finish()
    }

    var primaryTitle: String {
        switch flow.step {
        case .welcome: return "Get started"
        case .share: return "I understand"
        case .firstTry: return "Done"
        default: return "Continue"
        }
    }

    var primaryEnabled: Bool {
        switch flow.step {
        case .share: return !(state.captureMode == .app && state.sharedApp == nil)
        case .firstTry: return flow.canFinish(facts)
        default: return true
        }
    }

    var primaryHint: String {
        switch flow.step {
        case .share: return "Agrees to what is sent and to whom, then goes to Permissions. Nothing is sent before this."
        case .firstTry: return "Finishes setup. You can change all of this in Settings."
        default: return "Goes to \(OnboardingStep(rawValue: flow.step.rawValue + 1)?.name ?? "the next step")"
        }
    }

    // MARK: - Layout

    var welcome: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            if welcomePreview {
                PracticeStage(phase: guide).accessibilityHidden(true)
            } else {
                AppIconMark(size: 112)
            }
            Text("Mac Bot")
                .font(.largeTitle.bold())
                .obLabel("Mac Bot")
                .accessibilityAddTraits(.isHeader)
                .padding(.top, 20)
            Text(welcomePreview
                 ? "A scripted preview, on a practice screen.\nNo permissions, capture, model or network."
                 : "Say what you want done.\nMac sees your screen and does it.")
                .font(.title3)
                .multilineTextAlignment(.center)
                .foregroundStyle(OB.ink2)
                .padding(.top, 6)
                .fixedSize(horizontal: false, vertical: true)
            if welcomePreview {
                Text("Preview: \(guide.caption)")
                    .obLabel("Preview: \(guide.caption)")
                    .padding(.top, 20)
                HStack(spacing: 12) {
                    Button("Back to welcome", action: closeWelcomePreview)
                        .obControl("Back to welcome", hint: "Returns to setup without changing settings or asking for permissions")
                    Button(guide == .done ? "Play again" : "Run preview") { runGuide(speakWhenDone: false) }
                        .buttonStyle(.borderedProminent)
                        .disabled(guide.running)
                        .obControl(guide == .done ? "Play preview again" : "Run no-permission preview",
                                   hint: "Plays a scripted practice on a built-in screen. No permission, capture, model or network is used.")
                }
                .controlSize(.large)
                .padding(.top, 16)
            } else {
                Button { primary() } label: { Text(primaryTitle).frame(minWidth: 160) }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .keyboardShortcut(.defaultAction)
                    .obControl(primaryTitle, hint: "Starts setup: six short steps. Return also does this.")
                    .padding(.top, 32)
                Button("Preview without permissions", action: showWelcomePreview)
                    .buttonStyle(.link)
                    .obControl("Preview without permissions",
                               hint: "Shows a scripted practice on a built-in screen. No permissions, screen capture, model or network.")
                    .padding(.top, 12)
            }
            Spacer(minLength: 0)
            Text(welcomePreview ? "This practice stays inside the preview window." : "Six short steps. Change anything later in Settings.")
                .font(.callout).foregroundStyle(OB.ink2)
                .padding(.bottom, 24)
        }
        .padding(.horizontal, 40)
        .frame(maxWidth: .infinity)
    }

    var stepPage: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    header
                    stepBody
                }
                .padding(.horizontal, 40)
                .padding(.top, 8)
                .padding(.bottom, 20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollBounceBehavior(.basedOnSize)
            Divider()
            footer.padding(.horizontal, 20).padding(.vertical, 14)
        }
    }

    var progress: some View {
        HStack(spacing: 6) {
            ForEach(OnboardingStep.allCases.dropFirst(), id: \.self) { s in
                Circle()
                    .fill(s == flow.step ? AnyShapeStyle(.tint) : AnyShapeStyle(.quaternary))
                    .frame(width: 7, height: 7)
            }
        }
        .accessibilityElement(children: .ignore)
        .obLabel("Step \(flow.step.rawValue) of \(OnboardingFlow.count - 1): \(flow.step.name)")
    }

    var header: some View {
        VStack(spacing: 6) {
            Image(systemName: copy.symbol)
                .font(.system(size: 36)).symbolRenderingMode(.hierarchical).foregroundStyle(.tint)
                .frame(height: 44)
                .accessibilityHidden(true)
            Text(copy.title)
                .font(.title.bold())
                .obLabel(copy.title)
                .accessibilityAddTraits(.isHeader)
            Text(copy.subtitle).foregroundStyle(OB.ink2)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
    }

    var footer: some View {
        ZStack {
            progress
            HStack(spacing: 10) {
                if flow.canGoBack {
                    Button("Back") { move { $0.back() } }
                        .keyboardShortcut(.cancelAction)
                        .obControl("Back", hint: "Goes to the previous step. Esc also goes back.")
                }
                Spacer()
                if let note = footerNote {
                    Text(note).font(.callout).foregroundStyle(OB.ink2)
                }
                if flow.canSkip {
                    Button("Skip") { move { $0.skip(facts) } }
                        .obControl("Skip", hint: skipHint)
                }
                Button(primaryTitle) { primary() }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!primaryEnabled)
                    .obControl(primaryTitle, hint: primaryHint + ". Return also does this.")
            }
        }
        .controlSize(.large)
    }

    var skipHint: String {
        if let target = flow.skipTarget(facts) { return "Keeps the defaults and goes to \(target.name)" }
        return "Keeps the defaults and finishes setup"
    }

    var footerNote: String? {
        switch flow.step {
        case .permissions: return "\(grantedCount) of 3 allowed"
        case .firstTry where !flow.canFinish(facts): return "Agree to what is sent first"
        default: return nil
        }
    }

    // MARK: - Copy

    struct Copy { let symbol, title, subtitle: String }

    var copy: Copy {
        switch flow.step {
        case .welcome: return Copy(symbol: "cursorarrow", title: "Mac Bot", subtitle: "")
        case .model: return Copy(symbol: "cpu", title: "Pick your model", subtitle: "It plans every step. Each option says who gets your data.")
        case .share: return Copy(symbol: "hand.raised.fill", title: "What is sent, and to whom", subtitle: "Nothing leaves your Mac until you agree.")
        case .permissions: return Copy(symbol: "lock.shield.fill", title: "Let Mac see, hear and act", subtitle: "Each one opens the right page in System Settings.")
        case .voice: return Copy(symbol: "waveform", title: "Talk to it", subtitle: "Answers appear written on screen. Speaking them is up to you.")
        case .modes: return Copy(symbol: "cursorarrow.motionlines", title: "How it works with you", subtitle: "Background is the default. You can stop it any time.")
        case .firstTry: return Copy(symbol: "play.circle.fill", title: "Try it safely", subtitle: "A practice app, right here. Nothing on your Mac is touched.")
        }
    }

    @ViewBuilder var stepBody: some View {
        switch flow.step {
        case .welcome: EmptyView()
        case .model: modelStep
        case .share: shareStep
        case .permissions: permissionsStep
        case .voice: voiceStep
        case .modes: modesStep
        case .firstTry: firstTryStep
        }
    }

    // MARK: - 2. Model

    enum ModelKind { case chatgpt, claude, openai, other, local, demo }
    static let otherProviders = ["OpenRouter", "Anthropic", "Gemini"]

    var kind: ModelKind {
        switch state.provider {
        case ChatGPTPlan.providerName: return .chatgpt
        case ClaudePlan.providerName: return .claude
        case "OpenAI": return .openai
        case "Local": return .local
        case "Demo": return .demo
        default: return .other
        }
    }

    var chosen: BrainLaunch.Provider { BrainLaunch.provider(named: state.provider) }
    var hasKey: Bool { chosen.keyAccount.map { state.keyIsSaved($0) } ?? true }

    /// Who receives data with this provider, from the same rule as the
    /// disclosure (Live off, as it is during setup).
    func dataLine(_ provider: String) -> String {
        let model = provider == state.provider ? state.model : state.defaultModel(for: provider)
        let r = Disclosure.recipients(provider: provider, model: model, liveProvider: nil,
                                      openAIKey: state.keyIsSaved("OPENAI_API_KEY"),
                                      localBaseURL: state.localBaseURL, voiceLocal: state.voiceStaysLocal,
                                      decider: state.configuredDecider, deciderKeyAvailable: state.deciderKeyAvailable)
        let textOnlyDecider = state.configuredDecider.split(separator: ":", maxSplits: 1).first?.lowercased() == "nemotron"
            ? Disclosure.deciderCompany(state.configuredDecider) : nil
        let named = textOnlyDecider.map { recipient in r.filter { $0 != recipient } } ?? r
        let base = named.isEmpty ? "Data stays on this Mac" : "Data goes to \(Disclosure.list(named))"
        return textOnlyDecider.map { base + ". Safety-check text only goes to \($0), not screenshots or audio." } ?? base
    }

    func pick(_ name: String) {
        let before = state.provider
        state.chooseModel(name)  // restarts a running brain (Run onboarding again)
        if state.provider != before {
            keyDraft = KeychainDraft()
            keyCheck.cancel()
        }
    }

    var otherName: String { kind == .other ? state.provider : "OpenRouter" }

    /// Under the Demo model. Not "nothing leaves this Mac": with a saved key,
    /// speech to text and the safety check still go to that company.
    static let demoLine = "Demo runs on this Mac and never acts. It shows a plan and where it would act. Pick a real model to get work done."

    @ViewBuilder var modelStep: some View {
        OBGroup {
            OBChoiceRow(icon: "bubble.left.and.text.bubble.right.fill", title: "ChatGPT plan",
                         line: state.chatgptSignIn.usable || kind == .chatgpt
                            ? "Your ChatGPT subscription, through the Codex CLI. No API key."
                            : state.chatgptSignIn.summary,
                         footnote: dataLine(ChatGPTPlan.providerName), selected: kind == .chatgpt,
                         enabled: kind == .chatgpt || state.chatgptSignIn.usable) { pick(ChatGPTPlan.providerName) }
                .disabled(kind != .chatgpt && !state.chatgptSignIn.usable)
            Divider()
            OBChoiceRow(icon: "sparkles", title: "Claude plan",
                         line: state.claudeSignIn.usable || kind == .claude
                            ? "Your Claude subscription, through the Claude Code CLI. No API key."
                            : state.claudeSignIn.summary,
                         footnote: dataLine(ClaudePlan.providerName), selected: kind == .claude,
                         enabled: kind == .claude || state.claudeSignIn.usable) { pick(ClaudePlan.providerName) }
                .disabled(kind != .claude && !state.claudeSignIn.usable)
            Divider()
            OBChoiceRow(icon: "key.fill", title: "OpenAI key", line: "Your own API key, kept in the Keychain.",
                         footnote: dataLine("OpenAI"), selected: kind == .openai) { pick("OpenAI") }
            Divider()
            OBChoiceRow(icon: "square.grid.2x2.fill", title: "Other providers", line: "OpenRouter, Anthropic or Gemini, with your key.",
                         footnote: dataLine(otherName), selected: kind == .other) { pick(otherName) }
            Divider()
            OBChoiceRow(icon: "desktopcomputer", title: "Fully local", line: "Ollama on this Mac. No key, no cloud.",
                         footnote: dataLine("Local"), selected: kind == .local) { pick("Local") }
        }
        modelDetail
            // Look for a signed-in Codex CLI only when this page shows (runs `codex login status`).
            .onAppear {
                if !isStatic {
                    if state.chatgptSignIn == .unchecked { state.checkChatGPTPlan() }
                    if state.claudeSignIn == .unchecked { state.checkClaudePlan() }
                }
            }
    }

    @ViewBuilder var modelDetail: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let benchmark = ModelBenchmarks.best(), benchmark.vendor == chosen.vendor, benchmark.model == state.model {
                Text("Best benchmark result on this Mac · \(benchmark.resultLine)")
                    .font(.callout).foregroundStyle(OB.ok)
            }
            switch kind {
            case .chatgpt:
                HStack(spacing: 10) {
                    OBStatusTag(on: state.chatgptSignIn.usable, onText: "Signed in", offText: "Not signed in")
                    Text(state.chatgptSignIn.summary).font(.callout).foregroundStyle(OB.ink2)
                    Button("Check again") { state.checkChatGPTPlan() }.buttonStyle(.link)
                        .obControl("Check again", hint: "Asks the Codex CLI again whether it is signed in")
                }
            case .claude:
                HStack(spacing: 10) {
                    OBStatusTag(on: state.claudeSignIn.usable, onText: "Signed in", offText: "Not signed in")
                    Text(state.claudeSignIn.summary).font(.callout).foregroundStyle(OB.ink2)
                    Button("Check again") { state.checkClaudePlan() }.buttonStyle(.link)
                        .obControl("Check again", hint: "Asks the Claude Code CLI again whether it is signed in")
                }
            case .openai, .other:
                if kind == .other {
                    OBSegments(label: "Provider", options: Self.otherProviders.map { ($0, $0) },
                               selection: Binding(get: { state.provider }, set: { pick($0) }))
                }
                keyRow
            case .local:
                Text("Install Ollama and pull the model once. Mac never downloads it for you.")
                    .font(.callout).foregroundStyle(OB.ink2)
            case .demo:
                HStack(spacing: 10) {
                    OBStatusTag(on: true, onText: "Demo model")
                    Text(Self.demoLine).font(.callout).foregroundStyle(OB.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            HStack(spacing: 10) {
                if kind == .openai || kind == .other || kind == .local { modelRow }
                Spacer(minLength: 0)
                if kind != .demo {
                    Button("Just looking? Use the Demo model") { pick("Demo") }
                        .buttonStyle(.link)
                        .obControl("Just looking? Use the Demo model", hint: "A scripted model with no key and no network, for a first look")
                }
            }
        }
    }

    @ViewBuilder var keyRow: some View {
        if let account = chosen.keyAccount {
            HStack(spacing: 10) {
                if hasKey && !keyDraft.replacing {
                    OBStatusTag(on: true, onText: "Key saved in Keychain")
                    Button("Replace") {
                        keyCheck.cancel()
                        keyDraft.beginReplacement()
                    }.buttonStyle(.link)
                        .obControl("Replace key", hint: "Paste a new \(chosen.name) key")
                } else {
                    SecureField("Paste your \(chosen.name) key", text: $keyDraft.value)
                        .textFieldStyle(.roundedBorder)
                        .disabled(keyCheck.checking)
                        .onChange(of: keyDraft.value) { _, _ in keyCheck.cancel() }
                        .onSubmit(saveKey)
                        .obControl("\(chosen.name) API key", hint: "Checked with the provider before it is saved to the login Keychain")
                    Button(keyCheck.checking ? "Checking…" : "Check & Save key", action: saveKey)
                        .disabled(!keyDraft.canSave || keyCheck.checking)
                        .obControl("Check and save key", hint: "Checks the provider key, then saves it to the login Keychain")
                }
            }
            if let message = keyCheck.message {
                Text(message).font(.callout).foregroundStyle(keyCheck.verified ? OB.ok : OB.ink2)
                    .textSelection(.enabled)
            }
            if keyDraft.saveFailed {
                Label("Could not save to Keychain. Try again.", systemImage: "exclamationmark.triangle.fill")
                    .font(.callout).foregroundStyle(OB.ink)
            }
            Text("The check contacts \(chosen.name) without sending a model prompt. The key is saved only after verification succeeds.")
                .font(.callout).foregroundStyle(OB.ink2)
            Text("Get one at \(chosen.keyHint). Kept as \(account) in your login Keychain.")
                .font(.callout).foregroundStyle(OB.ink2)
        }
    }

    var modelRow: some View {
        HStack(spacing: 10) {
            Text("Model").accessibilityHidden(true)
            TextField("Model", text: $state.model)
                .textFieldStyle(.roundedBorder).frame(width: 220)
                .onSubmit { state.applyBrainSettings() }  // as in Settings: a running brain picks it up
                .obControl("Model name", hint: "The model id for \(chosen.name). The default is fine.")
        }
    }

    func saveKey() {
        guard let account = chosen.keyAccount else { return }
        let submitted = keyDraft.value.trimmingCharacters(in: .whitespacesAndNewlines)
        let providerName = chosen.name
        keyCheck.check(vendor: providerName, account: account, key: submitted) { valid in
            guard valid, chosen.name == providerName, chosen.keyAccount == account,
                  keyDraft.value.trimmingCharacters(in: .whitespacesAndNewlines) == submitted else { return }
            if keyDraft.save(using: { KeychainStore.save($0, account: account) }) {
                state.keySaved(account: account)
                keyCheck.saved()
            }
        }
    }

    // MARK: - 3. What is sent

    @ViewBuilder var shareStep: some View {
        // The disclosure itself, word for word (Disclosure.firstRun).
        OBGroup {
            Text(state.disclosureText)
                .font(.title3)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
                .obLabel(state.disclosureText)
            if let new = state.disclosureNewLine {
                Label(new, systemImage: "exclamationmark.circle.fill").font(.headline)
            }
        }
        OBGroup {
            OBSegments(label: "Share", options: [(CaptureMode.screen, "Whole screen"), (CaptureMode.app, "Private mode: one app")],
                       selection: $state.captureMode)
            if state.captureMode == .app {
                Divider()
                privateAppRow
            }
        }
        Text(state.captureMode == .app ? state.sendingText + "."
             : Disclosure.privateModeHint + " Turn it on here or later in Settings > Privacy.")
            .font(.callout).foregroundStyle(OB.ink2).fixedSize(horizontal: false, vertical: true)
    }

    var privateAppRow: some View {
        HStack {
            Text("App to share").accessibilityHidden(true)
            Spacer(minLength: 12)
            Picker("App to share", selection: $state.privateApp) {
                Text("Pick an app").tag("")
                ForEach(apps, id: \.self) { Text($0).tag($0) }
                if !state.privateApp.isEmpty && !apps.contains(state.privateApp) { Text(state.privateApp).tag(state.privateApp) }
            }
            .labelsHidden().frame(width: 220)
            .obControl("App to share in Private mode", hint: "Only this app's windows are sent. The rest is blacked out.")
        }
    }

    // MARK: - 4. Permissions

    var axGranted: Bool { previewGrants?[0] ?? perms.accessibility }
    var screenGranted: Bool { previewGrants?[1] ?? perms.screen }
    var micGranted: Bool { previewGrants?[2] ?? (mic.status == .authorized) }
    var grantedCount: Int { [axGranted, screenGranted, micGranted].filter { $0 }.count }

    @ViewBuilder var permissionsStep: some View {
        OBGroup {
            permissionRow(icon: "hand.tap.fill", name: "Accessibility",
                          why: "Press buttons and type for you. Stops the moment you touch the mouse.",
                          granted: axGranted, button: "Open Settings") {
                PermissionsModel.open("Privacy_Accessibility")
            }
            Divider()
            permissionRow(icon: "rectangle.dashed.badge.record", name: "Screen Recording",
                          why: "See your screen, so it knows where to click.",
                          granted: screenGranted, button: "Open Settings") {
                PermissionsModel.open("Privacy_ScreenCapture")
            }
            Divider()
            permissionRow(icon: "mic.fill", name: "Microphone",
                          why: "Hear you while you hold the talk keys.",
                          note: micNote,
                          granted: micGranted, button: mic.status == .notDetermined ? "Allow" : "Open Settings") {
                Task { await mic.resolve { PermissionsModel.open("Privacy_Microphone") } }
            }
            .disabled(mic.requesting)
        }
        Text("Not now? Continue, and turn them on later in Settings > Privacy.")
            .font(.callout).foregroundStyle(OB.ink2)
        if !screenGranted {
            Text("If you just turned on Screen Recording in System Settings, quit (⌘Q) and reopen Mac Bot for macOS to apply it.")
                .font(.callout).foregroundStyle(OB.ink2)
        }
    }

    var micNote: String? {
        switch mic.status {
        case .denied: return "Turn on Mac in Privacy & Security > Microphone."
        case .restricted: return "Your Mac restricts microphone access."
        default: return nil
        }
    }

    func permissionRow(icon: String, name: String, why: String, note: String? = nil, granted: Bool, button: String,
                       action: @escaping () -> Void) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.title2).foregroundStyle(.tint).frame(width: 32)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.headline)
                Text(why).font(.callout).foregroundStyle(OB.ink2).fixedSize(horizontal: false, vertical: true)
                if let note { Text(note).font(.callout.weight(.semibold)) }
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 8)
            OBStatusTag(on: granted, onText: "Allowed", offText: "Not yet")
                .accessibilityElement(children: .ignore)
                .obLabel("\(name): \(granted ? "allowed" : "not allowed yet")")
            if !granted {
                Button(button, action: action)
                    .obControl(button == "Allow" ? "Allow \(name)" : "Open System Settings for \(name)",
                               hint: button == "Allow" ? "macOS asks you once" : "Opens Privacy & Security > \(name). Turn on Mac there.")
            }
        }
        .padding(.vertical, 4)
    }

    // MARK: - 5. Voice

    @ViewBuilder var voiceStep: some View {
        OBGroup {
            HStack(spacing: 6) {
                Text("Hold")
                Keycap(text: state.companion.talk.display)
                Text("to talk, in any app.")
            }
            .font(.title3)
            .accessibilityElement(children: .ignore)
            .obLabel("Hold \(state.companion.talk.words) to talk, in any app. Change it in Settings > Shortcuts.")
        }
        OBGroup {
            OBSegments(label: "Speech to text", options: [(true, "On this Mac"), (false, "Cloud")],
                       selection: Binding(get: { state.voiceLocal }, set: { state.setVoiceLocal($0) }))
            Text(state.voiceLocal
                 ? "Whisper on this Mac turns speech into text. Set it up once (README: Voice that stays on your Mac). Live stays off."
                 : "Your voice is sent with your request, to the companies on the previous screen.")
                .font(.callout).foregroundStyle(OB.ink2).fixedSize(horizontal: false, vertical: true)
        }
        OBGroup {
            OBSwitch(title: "Also speak replies", detail: "Off by default. Answers are always written on screen; this reads them out loud too.",
                     isOn: $state.voiceOn, hint: "Turns spoken replies on or off. Answers stay written on screen either way.")
            if state.voiceOn {
                Divider()
                OBSegments(label: "Reply voice", options: [(SpeechSettings.Engine.system, "On this Mac"), (.openai, "OpenAI")],
                           selection: Binding(get: { state.voiceEngine }, set: { e in
                               state.voiceEngine = e
                               state.voiceName = ""
                           }))
                HStack(spacing: 12) {
                    Text(voiceNote).font(.callout).foregroundStyle(OB.ink2).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    Button("Play a test reply") { state.playTestReply() }
                        .obControl("Play a test reply", hint: "Speaks one sample line in the chosen voice. No microphone needed.")
                }
            }
        }
    }

    var voiceNote: String {
        if state.voiceEngine == .system { return "Spoken on this Mac. Nothing leaves it." }
        return state.keyIsSaved("OPENAI_API_KEY")
            ? "Each reply's text goes to OpenAI." : "Needs an OpenAI key. Until then it speaks on this Mac."
    }

    // MARK: - 6. Modes

    @ViewBuilder var modesStep: some View {
        OBGroup {
            OBChoiceRow(icon: "macwindow.on.rectangle", title: "Background",
                        line: "Acts in your apps while you keep working. Your pointer stays put.",
                        footnote: "Default", selected: state.mode == .background) { state.mode = .background }
            Divider()
            OBChoiceRow(icon: "hand.point.up.left", title: "Guide",
                        line: "Explains, points and draws. You do the clicking.",
                        footnote: "Never acts", selected: state.mode == .guide) { state.mode = .guide }
        }
        OBGroup {
            OBSwitch(title: "Private mode", detail: "Shares one app you pick. Everything else is blacked out.",
                     isOn: Binding(get: { state.captureMode == .app }, set: { state.captureMode = $0 ? .app : .screen }),
                     hint: "Sends only one app's windows instead of the whole screen")
            if state.captureMode == .app {
                Divider()
                privateAppRow
            }
        }
        OBGroup {
            safetyRow(symbol: "escape", text: "Press Esc twice to stop everything, any time.",
                      spoken: "Press Escape twice to stop everything, any time.")
            Divider()
            safetyRow(symbol: "hand.raised.fill",
                      text: state.confirmEveryAction
                        ? "It asks before every computer action. You approve each step."
                        : state.confirmRisky
                        ? "It asks first only before sends, deletes, purchases, payments and passwords."
                        : "Asking first is off. Turn it on in Settings > Safety.")
        }
    }

    func safetyRow(symbol: String, text: String, spoken: String? = nil) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).font(.title3).foregroundStyle(.tint).frame(width: 32)
            Text(text).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .ignore)
        .obLabel(spoken ?? text)
    }

    // MARK: - 7. First try

    @ViewBuilder var firstTryStep: some View {
        PracticeStage(phase: guide).accessibilityHidden(true)
        HStack(spacing: 12) {
            Button(guide == .idle ? "Show me" : "Run again", systemImage: "play.fill") { runGuide() }
                .disabled(guide.running)
                .obControl(guide == .idle ? "Show me" : "Run again",
                           hint: "Mac searches a practice directory in the picture above. Nothing on your Mac is touched.")
            Text(guide.caption).foregroundStyle(OB.ink2)
                .obLabel("Practice: \(guide.caption)")
            Spacer(minLength: 0)
        }
        HStack(spacing: 10) {
            Button(hasKey ? "Or try a dry run on your own screen" : "Or try \u{201C}\(AppState.instantDemoText)\u{201D} on your screen") {
                hasKey ? state.runDemo() : state.runInstantDemo()
            }
            .buttonStyle(.link)
            .disabled(!flow.maySend(facts) || state.demo == .running)
            .obControl(hasKey ? "Try a dry run on your own screen" : "Try \(AppState.instantDemoText) on your screen",
                       hint: "Dry run: Mac looks and plans on your real screen, and clicks nothing. Uses the model you picked.")
            if let line = demoLine { Text(line).font(.callout).foregroundStyle(OB.ink2).lineLimit(2) }
        }
        OBGroup {
            OBSwitch(title: "Open Mac at login", detail: launchNote,
                     isOn: Binding(get: { launchAtLogin }, set: { on in
                         state.loginItem.set(on)
                         launchAtLogin = state.loginItem.isOn
                         launchNote = state.loginItem.note
                     }), hint: "Starts Mac when you log in")
            Divider()
            OBSwitch(title: "Remember my recent tasks", detail: "Kept on this Mac. A short summary goes with each request.",
                     isOn: $state.companion.memoryEnabled, hint: "Memory of your recent tasks and stated preferences")
        }
        openLine
        Text("You can change all of this in Settings.").font(.callout).foregroundStyle(OB.ink2)
    }

    /// How to open the command box later, also when the menu-bar icon hides behind the notch.
    /// Only a shortcut that works on this Mac is offered; a clash is said plainly.
    var openLine: some View {
        let open = state.workingOpenShortcut
        let fallback = "Open Mac any time from its menu-bar icon, or open the app again from Finder."
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                if let open { Keycap(text: open.display) }
                Text(open == nil ? fallback : "opens Mac from any app, even when its menu-bar icon is hidden.")
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let note = state.openShortcutNote {
                Label(note, systemImage: "exclamationmark.triangle.fill")
                    .font(.callout).foregroundStyle(OB.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .ignore)
        .obLabel((open.map { "Press \($0.words) to open Mac from any app, even when its menu-bar icon is hidden." }
                  ?? fallback) + (state.openShortcutNote.map { " " + $0 } ?? ""))
    }

    var demoLine: String? {
        switch state.demo {
        case .idle: return nil
        case .running: return state.brainNote ?? "Planning on your screen"
        case .done(let n, _): return state.demoInstant ? "Ran instantly. Dry run, nothing moved." : "Planned \(n) step\(n == 1 ? "" : "s"). Nothing was clicked."
        case .failed(let why): return why
        }
    }

    func showWelcomePreview() {
        guideTask?.cancel()
        guide = .idle
        welcomePreview = true
        runGuide(speakWhenDone: false)
    }

    func closeWelcomePreview() {
        guideTask?.cancel()
        guide = .idle
        welcomePreview = false
    }

    func runGuide(speakWhenDone: Bool = true) {
        guideTask?.cancel()
        guideTask = Task { @MainActor in
            for phase in GuidePhase.script {
                withAnimation(reduceMotion ? nil : .spring(response: 0.6, dampingFraction: 0.8)) { guide = phase }
                AccessibilityNotification.Announcement(phase.caption).post()
                do { try await Task.sleep(for: .milliseconds(reduceMotion ? 700 : 1100)) } catch { return }
            }
            if speakWhenDone, state.voiceOn { state.playTestReply("Found one result: Jev Lindqvist.") }
        }
    }

}

// MARK: - The practice run

/// The scripted first try: Background mode on a practice directory drawn in
/// the window. No model, no capture, no event is posted.
enum GuidePhase: Int, CaseIterable {
    case idle, asked, clickField, typing, pressSearch, done

    static let script: [GuidePhase] = [.asked, .clickField, .typing, .pressSearch, .done]

    var running: Bool { self != .idle && self != .done }

    var caption: String {
        switch self {
        case .idle: return "Watch it search a practice app."
        case .asked: return "You said: search the directory for Jev."
        case .clickField: return "Clicking the search field"
        case .typing: return "Typing Jev"
        case .pressSearch: return "Pressing Search"
        case .done: return "Done. Your pointer never moved."
        }
    }
}

// MARK: - Environment

private struct OnboardingStaticKey: EnvironmentKey { static let defaultValue = false }

extension EnvironmentValues {
    /// True while rendering onboarding to PNG or in a test: nothing asks the
    /// ChatGPT or Claude command line tools whether they are signed in.
    var onboardingStatic: Bool {
        get { self[OnboardingStaticKey.self] }
        set { self[OnboardingStaticKey.self] = newValue }
    }
}
