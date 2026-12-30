<div align="center">

<h1><img src="Demos/icon.png" alt="" width="46" align="absmiddle">&nbsp;MacSpaces</h1>

**MacSpaces turns your notch or menu bar into a workstation.**

[![Release](https://img.shields.io/github/v/release/zlichtman/MacSpaces?label=release&color=ff5c8a)](https://github.com/zlichtman/MacSpaces/releases/latest)
[![macOS 13+](https://img.shields.io/badge/macOS-13%2B-black?logo=apple)](#install)
[![Apple Silicon + Intel](https://img.shields.io/badge/Apple%20Silicon%20%2B%20Intel-universal-555)](#install)
[![Signed and notarized](https://img.shields.io/badge/signed%20%26%20notarized-Developer%20ID-2ea44f)](#install)
[![Homebrew](https://img.shields.io/badge/Homebrew-cask-fbb040?logo=homebrew&logoColor=white)](#install)
[![License: MITNC-1.0](https://img.shields.io/badge/license-MITNC--1.0-blue)](LICENSE)

[macspaces.dev](https://macspaces.dev)

<img src="Demos/screenshots/nook/home.webp" alt="Home in Snow: I Melt With You by Modern English, a small timer, the clock and Keep Awake" width="92%">

</div>

## Install

[Download the latest MacSpaces.dmg](https://github.com/zlichtman/MacSpaces/releases/latest/download/MacSpaces.dmg) or install with Homebrew.

```sh
brew install --cask zlichtman/tap/macspaces
```

## Requirements

- MacSpaces needs macOS 13 or later, on Apple Silicon or Intel
- On Macs with Dynamic Island, the Nook opens from the menu bar on macOS 27 or later
- Personal Voice needs macOS 14
- The on-device model needs macOS 26, with Apple Intelligence

## Nook

*Small tools. Right where you need them.*

On Macs with Dynamic Island, click the MacSpaces icon in the menu bar to open the Nook. Right-click for the MacSpaces menu.

Turn on **Swipe Up to Open** in Settings → General → Opening to use either gesture.

- Quickly flick the pointer up into Dynamic Island.
- With the pointer over Dynamic Island, swipe up with two fingers on the trackpad.

On other displays, click the notch or pill to open the Nook. You can also enable hover in Settings → General → Opening.

<table>
<tr>
<td width="50%"><img src="Demos/screenshots/nook/calendar.webp" alt="Calendar with today’s events"><br><b>Calendar</b> · See today’s events</td>
<td width="50%"><img src="Demos/screenshots/nook/weather.webp" alt="Local conditions and hourly forecast"><br><b>Weather</b> · Check the hourly forecast</td>
</tr>
<tr>
<td width="50%"><img src="Demos/screenshots/nook/clock.webp" alt="World clocks and a globe"><br><b>Clock</b> · Compare time zones</td>
<td width="50%"><img src="Demos/screenshots/nook/timers.webp" alt="Three named countdowns"><br><b>Timers</b> · Run up to four timers</td>
</tr>
<tr>
<td width="50%"><img src="Demos/screenshots/nook/system.webp" alt="Power controls and system readings"><br><b>System</b> · Check system stats</td>
<td width="50%"><img src="Demos/screenshots/nook/shortcuts.webp" alt="Saved shortcuts and quick actions"><br><b>Shortcuts</b> · Run a shortcut</td>
</tr>
<tr>
<td width="50%"><img src="Demos/screenshots/nook/notes.webp" alt="A note with a checklist"><br><b>Notes</b> · Write a checklist</td>
<td width="50%"><img src="Demos/screenshots/nook/todos.webp" alt="Checkboxes grouped by note"><br><b>To-Dos</b> · See tasks across notes</td>
</tr>
<tr>
<td width="50%"><img src="Demos/screenshots/nook/homebrew.webp" alt="Available formula and cask updates"><br><b>Homebrew</b> · Upgrade packages</td>
<td width="50%"><img src="Demos/screenshots/nook/coding.webp" alt="Claude Code and Codex sessions in Terminal"><br><b>Agents</b> · Claude Code and Codex</td>
</tr>
<tr>
<td width="50%"><img src="Demos/screenshots/nook/mirror.webp" alt="Mirror with the camera off"><br><b>Mirror</b> · Preview your camera</td>
<td width="50%"><img src="Demos/screenshots/nook/status.webp" alt="Battery, Wi-Fi and volume in the menu bar"><br><b>Status icon</b> · Battery, Wi-Fi and volume</td>
</tr>
</table>

- **To-Dos** lets you set due times, start timers and get reminders.
- The **Status icon** is off by default.
- **Welcome** in Settings walks you through the Nook and its apps.

## Tsukumo

*A helpful assistant. A private life.*

<table>
<tr>
<td width="50%"><img src="Demos/screenshots/tsukumo/wisp-hello.webp" alt="Wisp's greeting"><br><b>Wisp</b>: ask in plain words</td>
<td width="50%"><img src="Demos/screenshots/tsukumo/kemosabe-sarah-poster.webp" alt="Claude asks KemoSabe whether Sarah can come over, and hears only when you're free"><br><b>KemoSabe</b>: Claude asks, your rules answer</td>
</tr>
</table>

- **Gateway:** Claude asks your on-device agent; your rules decide what it shares
- **Web search:** switch it on and Claude looks things up, naming the sites it used

## Heartable

*Your music, in time with the words.*

<table>
<tr>
<td width="33%"><img src="Demos/screenshots/heartable/music.webp" alt="Music with synced lyrics"><br><b>Lyrics</b>: in time with the song</td>
<td width="33%"><img src="Demos/screenshots/heartable/music-terminal-poster.webp" alt="The Vinyl look: a turning ASCII record, plain lyrics and a text player"><br><b>Vinyl</b>: a record in ASCII</td>
<td width="33%"><img src="Demos/screenshots/heartable/shelf.webp" alt="The Shelf look: the Euphoric playlist as a row of covers, Mouthful of Diamonds in front with its record half out"><br><b>Shelf</b>: a row of covers</td>
</tr>
</table>

- **Heartable:** lyrics, ASCII album art, the Shelf's row of covers, Spotify stats, and playlist backups that show what changed, with covers

## Tape

*Your windows, side by side.*

<img src="Demos/screenshots/tape/tape-poster.webp" alt="Tape: windows side by side in a strip you scroll, the focused one centred" width="100%">

- **Tape:** keep windows side by side in a strip you scroll, off until you turn it on
- **Start:** turn on Tape in the MacSpaces menu, then ⌃⌥← and ⌃⌥→ step through windows
- **Per desktop:** leave Tape off on the desktops you'd rather arrange by hand

## Folio

*Everything you keep, in the notch.*

<table>
<tr>
<td width="33%" align="center"><img src="Demos/screenshots/folio/tray.webp" alt="Folio's Tray laid out as a board: a mountain panorama, a Mucha poster, a painting, a blossom photo, an invoice and a PDF"><br><b>Tray</b>: everything you keep</td>
<td width="33%" align="center"><img src="Demos/screenshots/folio/folio-search.webp" alt="Searching Folio for print finds four pictures tagged print, the Mucha poster selected with its tags"><br><b>Search</b>: by a word or a tag</td>
<td width="33%" align="center"><img src="Demos/screenshots/tools/converter-poster.webp" alt="The File Converter wheel" width="57%"><br><b>File Converter</b>: drag to convert</td>
</tr>
</table>

- **Library:** the Tray, baskets, clipboard and watched folders in one place
- **Search:** by your own tags, the words in pictures and PDFs, and what photos show
- **Tools:** hold Shift while dragging to convert, or open File Tools in Folio

## Themes

<table>
<tr>
<td width="33%"><img src="Demos/screenshots/themes/themes-macspaces.webp" alt="Editorial: live scenes with their pictures, then MacSpaces colours"></td>
<td width="33%"><img src="Demos/screenshots/themes/themes-terminal.webp" alt="Classics: the famous terminal themes"></td>
<td width="33%"><img src="Demos/screenshots/themes/themes-custom.webp" alt="One search across every theme"></td>
</tr>
</table>

- **Editorial:** MacSpaces' own colours and 24 live scenes, from flowers and forests to night skies and neon
- **Classics and packs:** the famous terminal themes, plus every Ghostty, Base16 and Gogh theme
- **Shuffle:** a different theme each time the Nook opens, from the ones you filter to
- **Your look:** edit any colour, then add glass, blur, a fade or your own picture
- **Agents:** Wisp or KemoSabe, lively and in any theme, felt to glass

## Privacy

- No account, no ads
- Access is asked for only when you turn a feature on
- Clipboard history and keys are encrypted on your Mac
- Folio reads pictures and PDFs on your Mac; Links fetch only pages you save
- Weather and places use Open-Meteo, ipapi.co and Apple's geocoder
- Music uses LRCLIB, lyrics.ovh, Spotify, iTunes, Deezer and YouTube
- Currency uses frankfurter.app; contributions use GitHub
- Updates come from GitHub releases through Sparkle, signed and checked
- An anonymous count (a random ID and the version) goes to zlichtman.com from every copy
- Homebrew's tab runs `brew update` when you open it, at most hourly
- Spotify and Claude connect only with your own app, login or key
- Wisp can use another service you choose; your prompts go there only once you set it up
- Claude never sees your calendar; your rules decide what's shared
- Claude searches the web only once you switch it on; Anthropic runs the searches

## Build

- Xcode 26 and [XcodeGen](https://github.com/yonaskolb/XcodeGen), then `make`
- [Engineering guide](docs/ENGINEERING.md) · [Report an issue](https://github.com/zlichtman/MacSpaces/issues)

## Credits

- [MIT + NO CLAUDE License (MITNC-1.0)](LICENSE)
- Calendar design from Aaron Lichtman's DayDrop
- Terminal by [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm)
- Updates by [Sparkle](https://sparkle-project.org)
