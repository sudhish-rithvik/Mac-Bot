# Mac project status

Mac Bot is a fork of Open Skydive. This pass establishes the fork’s identity and checks the connections between its components. It is not a security audit or a claim of feature parity with ChatGPT’s desktop agent.

## Components reviewed

| Component | Location | Role |
|---|---|---|
| Python brain | `src/mac_bot/` | Planning, provider adapters, voice, safety checks, tasks, MCP, and client sessions |
| Native macOS app | `app/` | SwiftUI onboarding and settings, permissions, screen/audio capture, input execution, and agent UI |
| Windows/Linux clients | `clients/` | Rust client libraries, desktop task window, OS backends, and packaging |
| Protocol | `protocol/mac_bot-protocol.v1.json` | Shared brain/client message contract |
| Build/release helpers | `scripts/`, `app/scripts/`, `docs/install.sh` | Source installation, app bundles, platform installers, and release checks |

## Changes in this stage

- Product name: Mac. Python distribution: `mac-bot`; import package: `mac_bot`; terminal command: `mac`.
- Swift modules: `MacCore`, `MacClient`, and `MacApp`; native command: `mac-client`; bundle: `Mac.app`.
- macOS bundle and Keychain service: `ai.creativalabs.mac.app`. Support files live in `~/Library/Application Support/Mac`; cross-platform agent state lives in `~/.mac_bot` and configuration in `~/.config/mac_bot`.
- Rust crates and binaries use the `mac-` prefix. Windows installer upgrade/component identifiers are separate from upstream.
- Source imports, protocol references, fixtures, tests, build scripts, and installation instructions follow the new identity.
- Release URLs point at `creativalabsai-products/Mac-Bot`. Shipped update keys are empty until this fork establishes its own signing setup. Release checks make no network request without a trusted key.
- CI runs Python tests and Swift core tests; the latter also compiles the native targets. Full interactive client checks remain available through `make test-swift`.
- Original MIT copyright notices remain in `LICENSE`. Existing icons and illustrations are retained; no new visual identity is claimed.

## Next stage

Existing Ollama, LM Studio, vLLM, and OpenAI-compatible adapters provide starting points for local inference. A dedicated local model, its hardware requirements, model acquisition, and the startup choices are still to be designed. Relevant integration points are `src/mac_bot/config.py`, `providers/`, `live/`, `app/Sources/MacCore/ModelChoice.swift`, and the app’s onboarding/settings views.

Previous upstream settings, Keychain entries, and macOS permission grants are not automatically migrated. Mac needs its own onboarding permissions. Packaged fork releases are not yet published.
