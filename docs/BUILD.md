# Building Parrot

Hold a key, talk, let go. Your words are typed where the cursor is. Speech recognition is
[TinyASR](https://github.com/dkaraush/tinyasr) and runs entirely on this Mac.

| Do this | And it |
|---|---|
| Hold **Right ⌘**, talk, let go | types what you said |
| Double-tap **Right ⌘**, or press **Space** while holding | goes hands-free; press Right ⌘ once to finish |
| **Esc** | throws it away |

Insights are counted from your saved dictations, on this Mac.

The key can also be right ⌘, ⌥ or ⌃ (Settings).

## Build

    ./build.sh          # build/release/Parrot.app (needs Xcode and Rust)
    swift test          # shortcut, text and catalog tests

The app is signed for this Mac only, so Accessibility has to be allowed again after each rebuild (Continue in the sidebar, then Turn it on).
`SIGN_ID="certificate name" ./build.sh` uses your own key and avoids that.

`build.sh debug`, then `scripts/check_ui.sh` (pictures of each screen) or `scripts/check_languages.sh` (downloads a pack).

## Where things are

- `Sources/ParrotCore`: engine wrapper, shortcut logic, text clean-up, language catalog
- `Sources/Parrot`: the app. `AppModel.swift` runs a dictation from key press to paste
- `~/Library/Application Support/Parrot`: history, recordings and downloaded languages

The only network use is downloading a language you add, from a fixed revision on Hugging Face, checked by SHA-256.
TinyASR is Apache 2.0; Instrument Sans and Roboto Serif are under the SIL Open Font License.
