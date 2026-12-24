# Text and voice checks

The native macOS app captures audio with AVAudioEngine, converts it to mono PCM16 at 24 kHz, and sends 40 ms chunks to the brain. Push-to-talk releases the audio buffer for transcription. Qwen is the planner; it does not transcribe microphone audio in the regular task mode.

Supported local speech options include installed `whisper:small` / `whisper:turbo` models and an external `whisper-local` server. The external server defaults to `http://127.0.0.1:8178/v1` and must be running separately. In Settings > Voice, select an installed model to avoid that server dependency. The local speech runtime requires Python 3.12 or 3.13 and the `local-stt` extra.

## Validation totals

The full Python run passed 1,017 tests with 26 skips. Swift checks passed 217 core tests, four menu activity tests, and six audio/permission-related tests. Three direct Qwen3-VL 4B Instruct requests produced valid command lines. The Thinking variant is preserved; the app is configured to use Instruct with on-device Whisper Small.

## Checks performed

- Real Whisper Small: normal and fast English requests both transcribed as “Open the notes fixture and type hello.”; “Stop.” was recognized; silence produced no transcript.
- Real Whisper through the WebSocket session, a scripted planner, and simulated command acknowledgments: the request produced the expected click/type/say/done commands, and a subsequent spoken stop paused the session. No desktop input was injected.
- Automated tests cover audio buffering/resampling, cloud and local speech adapters, silence filtering, stop words, session routing, provider errors, and command safety.
- Installed Qwen3-VL Thinking returned reasoning-only responses when its token limit was exhausted. The adapter now reports this explicitly rather than letting the planner retry without a useful explanation. A non-thinking/Instruct variant is better suited to the default command budget.

Fresh real Qwen sessions completed both a text-only response request (0.64 seconds) and a synthesized voice-response request transcribed by real Whisper (1.97 seconds). Commands were acknowledged by the simulated client; no physical desktop input was injected. An “open Notes and type hello” voice recording reached Qwen and produced `open "Notes"`, then the loop guard stopped repeated attempts against the unchanged synthetic screen. This is expected for a simulated desktop and does not establish that real Notes control succeeds.

The app now waits for a connected session before starting microphone capture, requests microphone permission when needed, validates the microphone format, and removes its audio tap after a failed engine start so retries can work.

Live microphone hardware and real desktop control still require a user-session check. Allow Mac in Privacy & Security > Microphone, Screen Recording, and Accessibility, then use Settings > Readiness to check the grants. Automated recordings and simulated acknowledgments do not prove that the live microphone or physical desktop input works.
