import MacClient
import MacCore
import SwiftUI

/// Menu-bar panel: ask, pick a mode, watch the steps. System controls on the
/// popover's own material. Width 360.
struct PopoverView: View {
    @ObservedObject var state: AppState
    var openSettings: () -> Void = {}
    var openHistory: () -> Void = {}
    @FocusState var askFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            header.padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 12)
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if let note = state.brainNote, state.status != .connected { brainProblem(note) }
                    if let offer = state.modelOffer { modelOffer(offer) }
                    VStack(alignment: .leading, spacing: 8) {
                        askField
                        talkHint
                    }
                    if let note = state.talkMovedNote ?? state.shortcutNote {
                        shortcutNotice(note, dismissable: state.talkMovedNote != nil)
                    }
                    if let note = state.updateNote { updateNotice(note) }
                    if let answer = state.answer { answerCard(answer) }
                    if let task = state.current { now(task) }
                    Divider()
                    mode
                    Divider()
                    recent
                }
                .padding(.horizontal, 16).padding(.bottom, 14)
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(maxHeight: 560)
            Divider()
            footer.padding(.horizontal, 16).padding(.vertical, 10)
        }
        .frame(width: 360)
    }

    private var canSend: Bool { !state.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    private func submitDraft() {
        let text = state.draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        state.ask(text)
    }

    var statusText: (String, Color) {
        switch state.status {
        case .off: return ("Not connected", P.ink3)
        case .connecting: return ("Connecting", P.hold)
        case .unreachable: return ("Not reachable", P.cutaway)
        case .connected:
            let s = state.menuBarActivity.displayLabel
            return s == .idle ? ("Ready", P.landed) : (s.word, s.dot)
        }
    }

    /// Name and status; while connected, what streams and to whom.
    var header: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Text("Mac Bot").font(.headline)
                Spacer()
                Circle().fill(statusText.1).frame(width: 7, height: 7)
                Text(statusText.0).font(T.caption).foregroundStyle(.secondary)
            }
            if state.status == .connected {
                Text(state.sendingText).font(T.caption).foregroundStyle(.secondary).lineLimit(2)
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// One line of explanation with a symbol, and what to do about it.
    func notice<Actions: View>(_ symbol: String, _ color: Color, _ text: String,
                               @ViewBuilder actions: () -> Actions) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: symbol).foregroundStyle(color).accessibilityHidden(true)
            Text(text).font(T.callout).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
            Spacer(minLength: 0)
            actions().buttonStyle(.link).font(T.callout)
        }
        .accessibilityElement(children: .contain)
    }

    /// Why the brain is not there, in plain words, with a retry.
    @ViewBuilder func brainProblem(_ note: String) -> some View {
        if case .unreachable = state.status {
            notice("exclamationmark.triangle.fill", P.cutaway, note) { Button("Retry") { state.connect() } }
        } else {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text(note).font(T.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
        }
    }

    /// The selected model cannot do real work (the Demo model, or no key):
    /// say so plainly and offer one click to a model that can.
    func modelOffer(_ offer: ModelChoice.Offer) -> some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 10) {
                notice("exclamationmark.triangle.fill", P.hold, offer.note) { EmptyView() }
                HStack {
                    if offer.provider != nil { Button("Other Models…") { openSettings() } }
                    Spacer()
                    Button(offer.title) { if !state.acceptModelOffer() { openSettings() } }
                        .buttonStyle(.borderedProminent)
                }
            }
            .padding(4)
        }
        .onAppear {
            if state.chatgptSignIn == .unchecked { state.checkChatGPTPlan() }
            if state.claudeSignIn == .unchecked { state.checkClaudePlan() }
        }
    }

    var askField: some View {
        HStack(spacing: 6) {
            TextField("Ask Mac to do something", text: $state.draft)
                .textFieldStyle(.roundedBorder)
                .focused($askFocused)
                .onSubmit { submitDraft() }
            Button { state.listening ? state.stopListening() : state.startListening() } label: {
                Image(systemName: state.listening ? "mic.fill" : "mic").frame(width: 14)
            }
            .tint(state.listening ? P.cutaway : nil)
            .accessibilityLabel(state.listening ? "Stop listening" : "Talk")
            .help("Talk: hold \(state.companion.talk.display)")
            Button(action: submitDraft) { Image(systemName: "arrow.up").frame(width: 14) }
                .buttonStyle(.borderedProminent)
                .disabled(!canSend)
                .accessibilityLabel("Send request")
                .help("Send")
        }
        .controlSize(.large)
    }

    /// The talk shortcut, in words, right under the field (users asked for a
    /// shortcut that already existed).
    var talkHint: some View {
        HStack(spacing: 5) {
            Text("Hold")
            Keycap(text: state.companion.talk.display)
            Text("to talk from any app")
        }
        .font(T.caption).foregroundStyle(.secondary)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Talk shortcut: hold \(state.companion.talk.words), from any app")
    }

    /// Under the talk hint: the shortcut was changed for this Mac, or the
    /// chosen one is held by macOS or another app (also in Settings > Shortcuts).
    func shortcutNotice(_ note: String, dismissable: Bool) -> some View {
        notice("keyboard", P.hold, note) {
            if dismissable {
                Button("OK") { state.talkMovedNote = nil }
            } else {
                Button("Change…") { openSettings() }
            }
        }
    }

    /// The opt-in daily check found a newer release: it only tells, the user downloads.
    func updateNotice(_ note: String) -> some View {
        notice("arrow.down.circle.fill", P.accent, note) {
            HStack(spacing: 8) {
                Button("Download…") { state.openUpdate() }
                Button("Later") { state.updateNote = nil }
            }
        }
    }

    var mode: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Mode").font(.headline)
            ModeSegments(mode: $state.mode, driveAllowed: state.driveConsent)
            Text(BrainLaunch.provider(named: state.provider).scripted && state.mode != .guide
                 ? "The Demo model always runs as a dry run (or Guide): it plans and clicks nothing."
                 : state.mode.note).font(T.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            liveToggle.padding(.top, 4)
        }
    }

    /// Live: always-on voice + screen session (README: Live mode).
    var liveToggle: some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text("Live")
                Text(state.liveDetail ?? (state.live ? "Listening and watching" : "Talk while it watches and acts"))
                    .font(T.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            .accessibilityHidden(true)
            Spacer()
            Toggle("Live mode", isOn: Binding(get: { state.live }, set: { state.setLive($0) }))
                .toggleStyle(.switch).controlSize(.small).labelsHidden()
        }
    }

    /// The latest answer in words: copy it, or type it into the field you were in.
    func answerCard(_ text: String) -> some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 10) {
                Text(text).lineLimit(6).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                HStack {
                    Button("Copy") { state.copyAnswer() }
                    Button("Insert") { state.insertAnswer() }
                        .help("Types the answer into the field you were in, through the safety checks, in the current mode.")
                    if let note = state.answerNote { Text(note).font(T.caption).foregroundStyle(.secondary) }
                    Spacer()
                    Button("Dismiss") { state.answer = nil }
                }
                .controlSize(.small)
            }
            .padding(4)
        } label: {
            Text("Answer").font(.headline)
        }
    }

    func now(_ t: TaskRecord) -> some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(t.steps) { s in stepRow(s) }
            }
            .padding(4)
            .animation(Theme.Motion.soft, value: t.steps)
        } label: {
            HStack {
                Text(t.title).font(.headline).lineLimit(1)
                Spacer()
                TimelineView(.periodic(from: .now, by: 0.5)) { _ in
                    Text(elapsed(t.duration)).font(T.caption.monospacedDigit()).foregroundStyle(.secondary)
                }
                Button("Stop", role: .destructive) { state.stop() }
                    .controlSize(.small)
                    .accessibilityLabel("Stop task")
            }
        }
    }

    func stepRow(_ s: Step) -> some View {
        HStack(spacing: 8) {
            StepGlyph(status: s.status)
            Text(s.text).fontWeight(s.status == .active || s.status == .waiting ? .semibold : .regular)
                .foregroundStyle(s.status == .todo ? .secondary : .primary).lineLimit(1)
            Spacer()
            if s.status == .waiting {
                Text("in \(state.countdown) s").foregroundStyle(P.hold)
            } else if s.totalMs > 0 {
                Text(String(format: "%.1f s", s.totalMs / 1000)).foregroundStyle(.secondary)
            }
        }
        .font(T.callout.monospacedDigit())
        .accessibilityElement(children: .combine)
        .accessibilityValue("\(s.status.rawValue), \(String(format: "%.1f", s.totalMs / 1000)) seconds")
    }

    var recent: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Recent").font(.headline)
            if state.recent.isEmpty {
                Text("Your recent tasks will appear here.").font(T.callout).foregroundStyle(.secondary)
            }
            ForEach(Array(state.recent.prefix(3))) { t in
                HStack(spacing: 8) {
                    StepGlyph(status: t.landed ? .done : .failed)
                    Text(t.title).lineLimit(1).truncationMode(.middle)
                    Spacer()
                    Text(ago(t.started)).font(T.caption).foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    var footer: some View {
        HStack {
            Button("Settings…", action: openSettings)
            Button("History…", action: openHistory)
            Spacer()
            Button("Quit") { NSApp.terminate(nil) }
        }
    }

    func elapsed(_ s: Double) -> String { String(format: "%d:%02d", Int(s) / 60, Int(s) % 60) }

    func ago(_ d: Date) -> String {
        let s = Date().timeIntervalSince(d)
        if s < 3600 { return "\(max(1, Int(s / 60))) min ago" }
        if s < 86400 { return "\(Int(s / 3600)) hr ago" }
        return d.formatted(.dateTime.weekday(.wide))
    }
}
