# New Frame — Interactive MacBook Notch Island

A native macOS (Swift + SwiftUI + AppKit) interactive notch overlay for MacBook.

## Features

- **Hardware Notch Integration**: Automatically aligns to your MacBook's physical notch (`NSScreen.safeAreaInsets.top` & `auxiliaryTopLeftArea`/`auxiliaryTopRightArea`) with a seamless concave silhouette, and falls back to a top-center pill on external monitors.
- **Today & Meeting Reminders**: Reads macOS Calendar (`EventKit`), surfaces upcoming meetings, detects Zoom/Google Meet/Teams links for 1-click joining, and triggers pre-meeting notch alerts before every event.
- **Music & Visualizer**: Controls Spotify & Apple Music via AppleScript with a live animated equalizer (plus a built-in synth preview when neither player is open).
- **File Shelf & Files**: Drag and drop any file directly onto the notch to pin it, search your Mac via Spotlight (`mdfind`), convert images (`PNG`, `JPEG`, `PDF`), compress to `.zip`, or share via macOS Share Sheet / AirDrop.
- **Search (`⌥ Space`)**: Fuzzy app launcher, crash-safe instant math evaluator (`15% of 420`), `#HEX` color swatch previews, Spotlight file lookup, and web search.
- **Ask & Talk (`⌥ ⇧ Space`)**: Multi-provider AI assistant (**OpenAI**, **Claude**, **Gemini**) with macOS Keychain API key storage, **MCP Server** endpoint manager, **Typing Companion** rewriter, **Voice Dictation**, and **Clap-to-Wake** detection.
- **FreeUp**: Safe disk cleaner scanning `~/Library/Caches`, `~/Library/Logs`, Xcode `DerivedData`, and `~/.Trash`.
- **Pets**: Interactive notch companion (**Mochi Cat**, **Kitsune Fox**, **Aura Blob**) with break reminder nudges.
- **Draw (`⌥ ⇧ D`)**: Full-screen transparent annotation overlay ("pens over everything") with Pen, Highlighter, Arrow, Rectangle, Eraser, Undo, and Color Palette.

## Keyboard Shortcuts

| Shortcut | Action |
|---|---|
| `⌥ Space` | Toggle Notch & open Search |
| `⌥ N` | Toggle Notch Island |
| `⌥ ⇧ Space` | Open Ask & Talk AI |
| `⌥ ⇧ D` | Toggle Draw Over Screen |

## Build & Run

```bash
./build_app.sh
open XenericNotch.app
```
