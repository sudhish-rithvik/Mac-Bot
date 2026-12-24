# Mac Bot

Mac Bot is an open-source desktop assistant built from [Open Skydive](https://github.com/Anil-matcha/open-skydive). It can read your screen, take voice or text requests, and control apps through a planner and a safety gate. The primary desktop app is for macOS; the repository also includes Windows and Linux clients.

This first stage establishes Mac Bot’s project identity while retaining the existing agent behavior. A dedicated local AI model and custom startup options are planned for the next stage. Existing provider adapters remain available.

## Run from source

macOS 14 or later, Apple silicon, Command Line Tools, and Python 3.11+ (or `uv`):

```bash
git clone https://github.com/sudhish-rithvik/Mac-Bot.git
cd Mac-Bot
make app
open app/build/Mac.app
make demo
make doctor
```

`make demo` uses a scripted model in dry-run mode. Real computer control requires permissions and explicit live mode. See [CONTRIBUTING.md](CONTRIBUTING.md) for development checks.

Mac Bot uses the `mac` command, Python package `mac_bot`, and its own app identity and data folders. It does not automatically import Open Skydive settings or permissions. Grant permissions to Mac Bot when onboarding. The upstream app icon and visual illustrations are retained for now.

Packaged Mac Bot releases have not been established. Build from source for now. Built-in release checks remain inactive until Mac Bot has its own update signing keys; the upstream project’s key is not trusted by this fork.

## Choosing a model

Pick one in onboarding or Settings, or on the command line with `--provider vendor:model`:

| You have | Use |
|---|---|
| A ChatGPT plan | `chatgpt:` (runs your signed-in Codex CLI, `codex login`) |
| A Claude plan | `claudecode:` (runs your signed-in Claude Code CLI, `claude auth login`) |
| An API key | `openai:`, `anthropic:`, `gemini:`, `openrouter:`, `deepseek:` |
| Nothing to send to the cloud | `ollama:`, `lmstudio:`, `vllm:` or any OpenAI-compatible server |
| Just curious | `fake:` / Demo, a scripted model that never acts |

The plan-based options only run the other tool's command line. Mac never reads its credentials, never passes it an API key, and runs it with every tool switched off so the model can only write commands.

## Using it

```bash
mac doctor                                       # permissions, keys, models
mac run --dry-run --text "open Safari and search for flights"
mac run --live --text "scroll down"              # real input; asks first
mac run --live --check-steps --text "find and open a settings page" # verify each action before continuing
mac run --voice --provider claudecode:           # talk instead of type
mac replay runs/                                 # timing table of the last run
mac mcp                                          # let other agents use it
```

The MCP server offers both `mac_bot_act` (validated command lines) and
typed controls such as `mac_bot_click`, `mac_bot_type_text`,
`mac_bot_press`, `mac_bot_scroll`, and `mac_bot_drag`. Each uses the
same mode checks and safety gate. Set **Settings > Brain > Check each step in a
multi-step task**, or pass `check_steps: true` to `mac_bot_run_task`, to
verify each action on the screen before the planner continues.

The safety decision backend can be set with `--decider` or `decider` in
`~/.config/mac_bot/config.toml`:

```bash
mac run --decider gemini-decision:gemini-decision-2 --text "open Notepad"
mac run --decider nemotron --text "open Notepad"  # local System One endpoint; text only
```

Gemini Decisions uses `GEMINI_API_KEY` and can inspect the current frame.
Nemotron uses `base_urls.nemotron` (default `http://127.0.0.1:8000/v1`), needs
no key, and never sends screenshots; it combines its risk score with the local
safety check. Its visual Live `check` tool is unavailable. The macOS app names
the configured decision backend in its data-sharing disclosure when it will
receive data.

On macOS, **Settings > Readiness** also records a private, machine-readable
snapshot at `~/Library/Application Support/Mac/readiness.json`.
`mac doctor` reads it to report Mac.app's own permissions and
talk shortcut separately from the terminal's grants. The snapshot contains
status categories only, not keys, model IDs, URLs, logs, requests, or screen
content.

In the app, hold the talk shortcut (Control+Space by default), speak, and release. Three modes:

- **Dry-run** shows what it would do and sends nothing.
- **Background** acts inside another app while your pointer stays where it is.
- **Drive** uses the real mouse and keyboard.

A fourth, **Guide**, explains and points at things on screen and never acts.

### Download and manage on-device speech models

In the macOS app, open **Settings > Voice**. Download a model, select **Use** to make it the speech-to-text provider, or remove it there. For an installed Windows MSI, use the bundled command from PowerShell:

```powershell
mac-speech-model status
mac-speech-model install parakeet:v3
mac-speech-model remove parakeet:v3
```

For a Windows source install, run these from the project folder instead:

```powershell
.\.venv\Scripts\python.exe -m pip install -e ".[local-stt]"
.\.venv\Scripts\python.exe -m mac_bot.cli speech-model status
.\.venv\Scripts\python.exe -m mac_bot.cli speech-model install parakeet:v3
.\.venv\Scripts\python.exe -m mac_bot.cli speech-model remove parakeet:v3
```

To select a downloaded model for Windows microphone input, run the packaged brain with `mac-run --live --voice --stt parakeet:v3` and pass your configured provider options. The launcher uses the bundled Python runtime and local speech engine.

On macOS and Linux, use the `mac speech-model` command instead. Windows also includes a desktop task window from the Start menu; the command-line client and speech-model command remain available for scripts and PowerShell.

Available models are `whisper:tiny`, `parakeet:v3`, `canary:180m-flash`, `whisper:small` and `whisper:turbo`. Downloads range from about 42 MB to 1.1 GB. `whisper:tiny` is the smallest and mishears short commands often; use `parakeet:v3` for English. Files are saved under `~/.mac_bot/models` on Windows and Linux, or `~/Library/Application Support/Mac/models` on macOS. Each file is checked against a pinned SHA-256 hash before it is accepted. After download, transcription runs locally and does not send audio to a speech provider.

The on-device runtime requires Python 3.12 or 3.13. A source install needs the `local-stt` extra; the macOS DMG includes it. A source install can add it with `pip install -e ".[local-stt]"`. Cloud speech remains selected until you choose an installed local model in Settings.

## How it works

1. A change-gated, downscaled stream of screenshots and your request go to the planner model.
2. The planner writes one command per line, and each line runs as soon as it is complete.
3. Every line passes the safety gate first, then the executor on your machine.
4. Fresh frames come back and the loop continues until the planner says it is done.

Commands: `move`, `click`, `double`, `drag`, `scroll`, `type`, `press`, `wait`, `open`, `say`, `done`, plus element-by-number actions and on-screen drawing for Guide mode. Coordinates are screenshot pixels, mapped to screen points for you. Plain requests such as "scroll down", "next tab" or "open Safari" skip the model entirely.

## Safety

- The command line is dry-run unless you pass `--live` and confirm.
- Press **Esc twice** to stop everything. Touching the mouse or keyboard pauses it.
- It asks before anything hard to undo: sending, deleting, paying, entering credentials.
- Dangerous shell text is refused outright.
- Password fields are never read or sent.
- No telemetry. Run logs stay on your machine. To debug a run, read its JSONL file in `runs/`: it records the system prompt and context of each turn, the model's reply, and each command's verdict, deny reason and error. Frames go only to the provider you chose, so pick a local model if that is not acceptable.

App-only notes are managed in **Settings > Privacy > Memory** on macOS. They are sent only when Private mode targets the matching app. The Windows client manages notes with `mac-windows notes set|list|remove` and applies them only when launched with the matching `--private APP` target.

On Windows, open **Mac** from the Start menu. On Linux, launch the
Mac AppImage from your desktop environment. The task window can start
the bundled brain, preview a task in Dry run or Guide, and run Background mode
inside one selected app. Background mode refuses steps that need a user
confirmation; use the macOS app for its interactive confirmation flow.

## Repository layout

| Path | What is there |
|---|---|
| `src/mac_bot/` | The Python brain: planner loop, providers, safety gate, voice, MCP server |
| `app/` | The macOS app (SwiftUI) and its client library |
| `clients/` | Windows and Linux clients (Rust) |
| `protocol/` | The wire protocol between the brain and the clients |
| `scripts/` | DMG build, install and release helpers |
| `tests/` | Python test suite (`make test`) |

## Contributing

Run `make test` before opening a pull request. See [CONTRIBUTING.md](CONTRIBUTING.md) and [SECURITY.md](SECURITY.md).

## License

MIT. See [LICENSE](LICENSE), which also keeps the copyright notice of the code this project grew from.
