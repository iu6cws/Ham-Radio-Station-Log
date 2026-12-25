<p align="center"><img src="docs/icon.png" width="128" alt="Log di Stazione icon"></p>

# Log di Stazione

▶️ **Video:** [Log di Stazione on YouTube](https://youtu.be/dw58PLb9cbc)

**A native macOS station logbook that looks like a paper log.**

Log di Stazione ("station log" in Italian) shows your amateur radio QSOs laid out like a classic paper station logbook: ruled sheets, handwritten-style entries, punched holes and a signature line. It fills itself in automatically from your logging software and prints clean A4 landscape sheets, or saves them as PDF.

![Log di Stazione showing 8,729 QSOs in English](docs/screenshot.png)

## Features

- **Reads your log automatically, read-only.** It never modifies your data.
  - **MacLoggerDX:** reads the SQLite database (`~/Documents/MLDX_Logs/MacLoggerDX.sql`) and picks up new QSOs within seconds.
  - **QRZ.com Logbook:** downloads your logbook with your QRZ API key. It fetches new QSOs every 2 minutes and the full log, including QSL confirmations, every 30 minutes or on demand. A local cache lets the log appear instantly at startup.
- **Paper-log look:** sheet number, station data (callsign, operator, QTH, locator, rig), columns for date, UTC start and end time, callsign, frequency, mode, RST sent and received, power, QSL sent and received, name, QTH / country and notes.
- **Bilingual:** Italian and English, for both the app menus and the printed sheets. You can switch at any time.
- **Printing:** A4 landscape with no margins. You can print the current sheet, a range of sheets or everything shown, and save as PDF from the macOS print dialog.
- **Filters:** date range, band, mode and callsign search.
- **Appearance:** 20, 25 or 30 rows per sheet, handwritten or typewriter style, blue or black ink.
- **☕ Buy me a Coffee** button (Ko-fi) in the toolbar.
- **Native app:** Swift with AppKit, WebKit and SQLite. It needs no Python, no local server and no third-party dependencies.

![Settings with QRZ.com source](docs/settings-qrz.png)

## Download

Get the ready-to-use app from [Releases](https://github.com/iu6cws/Ham-Radio-Station-Log/releases/latest): `LogDiStazione-2.1-macOS-arm64.zip` (Apple Silicon). Unzip, drag **Log di Stazione.app** into Applications and, the first time, right-click it → **Open** (the app is not notarized).

## Requirements

- macOS 11 Big Sur or later. It was built for Apple Silicon and can also be built as a Universal binary.
- Apple Command Line Tools (`xcode-select --install`). The full Xcode app is not required.
- For the QRZ.com source, a QRZ.com subscription. Downloading a logbook through the QRZ Logbook API (`FETCH`) requires one.

## Build

```bash
git clone https://github.com/iu6cws/Ham-Radio-Station-Log.git
cd Ham-Radio-Station-Log
./compila.sh               # Apple Silicon
./compila.sh universal     # Apple Silicon + Intel
```

The app is created in `build/Log di Stazione.app`. Drag it into **Applications**.
On first launch, allow access to the **Documents** folder when using MacLoggerDX.

## Using QRZ.com

1. On QRZ.com, open **Logbook › Settings** and copy your **API Access Key**.
2. In the app, open **Settings** (⌘,) and set **Read log from** to **QRZ.com Logbook (API key)**.
3. Paste the key and click **Save**.

The key is stored only on your Mac, in `~/Library/Application Support/LogStazione/config.json`, and only your user account can read that file.

## Keyboard shortcuts

| Shortcut | Action |
|---|---|
| ⌘P | Print |
| ⌘, | Settings |
| ⌘F | Find callsign |
| ⌘R | Reload log |
| ⌘[ / ⌘] | Previous / next sheet |
| ⌥⌘[ / ⌥⌘] | First / last sheet |
| ← / → | Previous / next sheet |

## Project layout

```
Sorgenti/main.swift     App: window, menus, MacLoggerDX (SQLite) and QRZ.com readers, printing
Risorse/registro.html   The paper-log page (HTML/CSS/JS) shown in the app
Risorse/Info.plist      Bundle info
Risorse/AppIcon.icns    App icon
compila.sh              Build script (swiftc, no Xcode project needed)
```

## Author

Damian, **IU6CWS** – Cupello (JN72ib), Italy. 73!

- 🌐 QRZ.com: [qrz.com/db/IU6CWS](https://www.qrz.com/db/IU6CWS)
- ▶️ YouTube: [Radio Station IU6CWS](https://www.youtube.com/@RadioStationIU6CWS)
- 💻 GitHub: [github.com/iu6cws](https://github.com/iu6cws)
- ☕ Ko-fi: [ko-fi.com/iu6cws](https://ko-fi.com/iu6cws)

## License
PolyForm Noncommercial 1.0.0 – free for personal, amateur radio and other non-commercial use; commercial use only with the author's written permission. See [LICENSE](LICENSE) and [NOTICE.md](NOTICE.md).

## Support
If you find this software useful, you can support its development with a voluntary tip (no goods or services are provided in exchange):

[![Support IU6CWS on Ko-fi](https://img.shields.io/badge/Ko--fi-Support%20IU6CWS-FF5E5B?logo=ko-fi&logoColor=white)](https://ko-fi.com/iu6cws)

