# FM-1 Emulator for macOS

> **Based on the work of Joakim Eriksson.**
> This project is built on [**fm1-emu**](https://github.com/joakimeriksson/fm1-emu), Copyright (c) 2026 Joakim Eriksson, released under the MIT License. The emulation engine (`fm1-live`) is his; this repository only adds a native macOS front end and a small patch to the engine. Please visit and support the original repository: <https://github.com/joakimeriksson/fm1-emu>

> [!WARNING]
> **AI-generated code, no warranty.**
> The macOS app and the engine patch in this repository were written by an AI assistant (Claude, by Anthropic) and have had only limited testing, mostly on a single Apple-silicon Mac. They are provided **"as is", without warranty of any kind**, express or implied. Review the code before you rely on it, and use it at your own risk. The authors and contributors accept no liability for any damage or data loss.
> MIDI input, MIDI output and MIDI learn have **not** been tested with real MIDI hardware.

---

<p align="center">
  <img src="Screenshot.png" alt="FM-1 Emulator running a firmware, with the toolbar, firmware search, favourites, MIDI and preferences buttons" width="760">
</p>

## What it is

A standalone macOS app that runs the emulated **M-VAVE FM-1** synthesizer in its own window. It wraps the `fm1-live` engine from fm1-emu with a toolbar, a firmware picker, a configurable computer-keyboard mapping and a MIDI settings panel.

The engine boots a real FM-1 firmware package (`.fwsc`), draws the front panel (LCD, knobs, buttons, keys) and plays the audio.

## Features

- **Native app window** with a unified toolbar and a status footer. The window resizes and keeps the panel's proportions.
- **Firmware selector in the toolbar**
  - Lists every `.fwsc` file placed **next to the app** or in a **`firmware` folder next to the app**.
  - Works as a **search field**: type to get ranked suggestions (prefix, then substring, then in-order letters). Enter or a click loads the firmware.
  - Firmwares seen using MIDI are marked with ♪.
  - A **★ favourites** control next to it: click the star to add or remove the loaded firmware, and the arrow lists your favourites. They also appear under Firmware ▸ Favourites (with Clear All) and in a Favourites tab in Preferences.
  - Switching firmware restarts the engine on it. Each firmware keeps its own flash (saved patches) in `~/Library/Application Support/FM-1 Emulator/`.
  - *Firmware ▸ Open Firmware File…* adds a firmware from anywhere.
- **Play from the computer keyboard**
  - The default layout matches the original: `A W S E D F T G Y H U J K O L P ; '` play C4–F5, `Z`/`X` change octave, `Space` is PLAY, `⇧Space` is REC, `1`…`0` are the function buttons, arrows and `, .` turn the encoders.
  - Mouse and scroll wheel work on the panel: click keys, drag or scroll knobs.
- **Key mapping preferences (⌘,)** – assign any key or combination (⇧ ⌃ ⌥ ⌘) to every note, panel button, encoder direction (SELECT, PRESETS, ALGORITHM, KNOB 1–4), MASTER volume, next/previous firmware, WAV recording, controller labels and all-notes-off. Conflicts move automatically; Delete clears; Restore Defaults is one click away.
- **MIDI**
  - Choose the MIDI input devices, a channel filter, and a channel to remap incoming notes to.
  - Optional MIDI output (the firmware's USB-MIDI) to a virtual port or a real device, with its own channel.
  - A toolbar MIDI icon shows a green dot when the running firmware has set up its MIDI IN jack, and opens the MIDI settings.
  - **MIDI learn:** right-click a knob, button or MASTER, then move or press a control on your MIDI device. Mappings are saved automatically. The footer turns red and explains what to do while learning.
- **Audio recording** to WAV from the toolbar or a shortcut, into a folder you choose (default `~/Music/fm1-emu`).
- **Sound and engine settings:** panel color theme, emulated clock (120–240 MHz), audio buffer size, keyboard note velocity.
- **Performance footer:** real-time factor, clock, queued audio and underruns at a glance.

## Compatibility

| | |
|---|---|
| **macOS** | 12 Monterey or later |
| **CPU** | **Apple silicon (arm64) only.** The engine was rebuilt without an Intel target; Intel Macs are not supported by this build. |
| **Audio** | The system default output device |
| **MIDI** | CoreMIDI devices |
| **Firmware** | Not included. Provide your own `.fwsc` packages (community firmwares, or M-VAVE's own). Firmwares belong to their authors. |

The app is **ad-hoc signed and not notarized**. If macOS refuses to open it, run `xattr -cr "FM-1 Emulator.app"` or right-click the app and choose **Open**. Keep the app in a normal folder (not running straight from a downloaded zip) so that "next to the app" resolves correctly.

## Getting started

1. Put the app and your firmware files together:
   ```
   FM-1 Emulator.app
   firmware/
     felucca-1.8.5.fwsc
     sloop-2.8.5.fwsc
     …
   ```
2. Open the app, pick a firmware in the toolbar (type to search) and play.
3. Open **Preferences (⌘,)** to remap keys, set up MIDI or change the recordings folder.

## Building from source

Requires the Xcode command line tools and, to rebuild the engine, a Rust toolchain.

```bash
# 1. engine: apply engine-patch/fm1-live-embed.diff to a copy of fm1-emu 0.6.0, then
cargo build --release -p fm1-live
cp target/release/fm1-live app/engine-bin/

# 2. app
cd app && ./build.sh        # produces "FM-1 Emulator.app" in the repository root
```

### How it works

The Swift/AppKit app starts the engine as a helper (`Contents/Helpers/fm1-live --embed`). The `--embed` mode, added by `app/engine-patch/fm1-live-embed.diff`, removes the engine's own window: the changed rows of the panel image go to the app over a pipe, and mouse, keyboard and MIDI-learn commands come back as text lines. Audio, MIDI and emulation stay inside the unmodified engine. The patch also adds multi-device MIDI selection, a channel filter, MIDI output routing, a `--midi-list` helper, MIDI-setup detection and a configurable recordings folder.

## Repository layout

| Path | Contents |
|---|---|
| `app/Sources/main.swift` | The macOS app |
| `app/engine-patch/` | Patch against fm1-emu 0.6.0 |
| `app/build.sh`, `app/Info.plist` | Build script and bundle metadata |
| `source/` | The original fm1-emu sources and release (unmodified) |

## License and credits

- **Emulation engine and original work:** Copyright (c) 2026 Joakim Eriksson, MIT License — <https://github.com/joakimeriksson/fm1-emu>. The MIT license text and copyright notice must stay with any copy of this work.
- **macOS front end and engine patch:** AI-generated, released under the same MIT License, **without warranty**.
- **Firmwares** are the property of their respective authors and are not distributed here.
- "M-VAVE" and "FM-1" are names of their respective owners; this project is unofficial and not affiliated with them.
