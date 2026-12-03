<p align="center">
  <img src="docs/img/icon.png" width="104" alt="ClothLedger app icon">
</p>

<h1 align="center">ClothLedger</h1>

<p align="center"><strong>A dark-academia laundry ledger for iPhone: what went out, what came back, what it cost.</strong></p>

<p align="center">
  ClothLedger records every bag you hand to the laundry, piece by piece, then reconciles it when it
  comes back. One tap if everything returned, a clear <strong>N MISSING</strong> if something didn't.
  Reminders nudge you when a batch is due, overdue, unpaid or short. No account, no server, no
  internet. Built in SwiftUI + SwiftData with zero third-party dependencies.
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Swift-5-F05138?logo=swift&logoColor=white" alt="Swift">
  <img src="https://img.shields.io/badge/iOS-17%2B-000000?logo=apple&logoColor=white" alt="iOS 17+">
  <img src="https://img.shields.io/badge/SwiftUI-C6A15B" alt="SwiftUI">
  <img src="https://img.shields.io/badge/SwiftData-3D5A45" alt="SwiftData">
  <img src="https://img.shields.io/badge/Dependencies-0-8C2D2D" alt="Zero dependencies">
  <img src="https://img.shields.io/badge/License-MIT-2FB95D" alt="License: MIT">
</p>

<p align="center">
  <img src="docs/img/home.png" width="260" alt="ClothLedger — ledger home">
  &nbsp;&nbsp;
  <img src="docs/img/editor.png" width="260" alt="ClothLedger — logging a new batch">
  &nbsp;&nbsp;
  <img src="docs/img/detail.png" width="260" alt="ClothLedger — reconciling a batch with a missing piece">
</p>

## What it is

ClothLedger is a personal ledger for laundry batches.

- **Log a bag in seconds.** Tap a garment tile once per piece. Forty-odd presets sit in four tabs (Everyday, Ethnic, Home, Winter & Formal), and you can add your own.
- **Reconcile on return.** Usually everything comes back, so **Mark All Returned** is one tap. If something's short, step the count down and the batch turns into a **Discrepancy** that shows exactly what's missing.
- **Track money.** Record the amount in ₹ and flip Paid / Unpaid with a tap. The home summary shows what's still unpaid.
- **Get reminded.** Each batch gets local notifications at a time you choose.

Everything lives on your device.

## Features

| | |
|---|---|
| 🧺 **Fast logging** | Garment tiles: tap = +1, a − appears once counted; sticky "Save Batch · N pcs" |
| 👕 **~43 garments** | Everyday · Ethnic · Home · Winter & Formal, plus custom items |
| ✅ **One-tap return** | Mark All Returned, or reconcile item by item with steppers |
| 🔴 **Discrepancies** | Short returns flag the batch and show an "N MISSING" chip per item |
| ₹ **Payments** | Amount in INR, tap-to-flip Paid / Unpaid, unpaid total on the home screen |
| 📷 **Photos** | Camera or library, compressed on device, full-screen zoomable viewer |
| ⏰ **Reminders** | Due back, overdue (×3), unpaid and missing-items notifications, with the time set per batch |
| 💾 **Backups** | Auto-backup to a folder you pick (latest + 4 weekly copies), plus manual Export / Import |
| 🔏 **Free Apple ID friendly** | Shows when the 7-day signature expires and reminds you 2 days, 1 day and 3 hours before |
| 🔒 **Private** | 100% on-device: no account, server, analytics or network access |

## Screenshots

| Ledger | New batch | Discrepancy |
|:---:|:---:|:---:|
| ![Ledger home](docs/img/home.png) | ![New batch](docs/img/editor.png) | ![Discrepancy](docs/img/detail.png) |
| Summary of pieces in wash and unpaid ₹, filters, and status, paid and due labels on every batch. | Tap-to-count garment tiles by category, with a running "In this bag" list. | A sock pair didn't come back: the batch flips to Discrepancy and marks the line. |

| In wash | Settings |
|:---:|:---:|
| ![Batch in wash](docs/img/wash.png) | ![Settings](docs/img/settings.png) |
| A batch still out: due date, and one big brass button for when it all comes back. | Signing expiry, notification status, auto-backup folder, Export and Import. |

## Tech stack

- **SwiftUI**: the entire UI, with a custom Dark Academia theme (espresso, parchment, antique brass, sage, oxblood)
- **SwiftData**: on-device persistence (`LaundryBatch`, `ClothingItem`, `BatchPhoto` with external storage)
- **UserNotifications**: local reminders, scheduled per batch and re-synced on launch
- **ImageIO**: photo downsampling (2048 px, JPEG 0.7) and memory-light thumbnails
- **XcodeGen**: the project is defined in `project.yml` (text); there's no checked-in `.xcodeproj`

See [ARCHITECTURE.md](ARCHITECTURE.md) for how the pieces fit together.

## Build &amp; run it yourself

You need a **Mac** with **Xcode 16 or newer** and **[XcodeGen](https://github.com/yonaskolb/XcodeGen)**.

```bash
# install XcodeGen once (Homebrew)
brew install xcodegen

git clone https://github.com/Saaamyak/ClothLedger.git
cd ClothLedger
xcodegen generate          # creates ClothLedger.xcodeproj from project.yml
open ClothLedger.xcodeproj
```

In Xcode, pick an **iPhone simulator** and press **▶ Run**.

> **`ClothLedger.xcodeproj` is generated and git-ignored.** Always run `xcodegen generate` after cloning or editing `project.yml`, and never hand-edit the `.xcodeproj`.

### On a real iPhone

Select your iPhone as the destination, set your own **Team** under *Signing &amp; Capabilities* (a free Apple ID works) and press Run. With a **free** Apple ID the signature expires every 7 days. `scripts/refresh.sh` rebuilds and reinstalls in one step, and your ledger is kept. Never change the bundle id after the first install: iOS would treat it as a new app and its data would be lost.

## Project structure

```
ClothLedger/
├── project.yml                 # XcodeGen — the source of truth for the project
├── ClothLedger/
│   ├── App/                    # @main, model container, notification delegate
│   ├── Models/                 # LaundryBatch (+ reconcile rules), ClothingItem, BatchPhoto,
│   │                           # BatchStatus, GarmentCatalog
│   ├── Theme/Theme.swift       # palette, serif type, cards, buttons, ₹/date formatting
│   ├── Views/                  # Ledger home, batch editor, batch detail, settings
│   │   └── Components/         # pills, garment tile, stepper, photo viewer
│   ├── Utilities/              # reminders, backup, signing expiry, image processing, camera
│   └── Debug/                  # self-tests and demo data (Debug builds only)
├── Resources/Assets.xcassets   # app icon, brass accent, launch colour
├── Design/                     # wax-seal icon source (SVG + 1024 PNG)
├── scripts/refresh.sh          # one-step rebuild + reinstall for a free Apple ID
└── docs/img/                   # screenshots
```

## Privacy

ClothLedger stores batches, photos and reminders only in an on-device SwiftData database. Backups go only to a folder you pick yourself. There's no account, no server, no analytics and no network access of any kind.

## License

[MIT](LICENSE) © Samyak Goel
