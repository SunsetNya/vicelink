<div align="center">

<img src="docs/img/logo.png" width="150" alt="ViceLink icon: a flamingo wearing sunglasses">

# ViceLink

**Your GTA VI companion on iPhone.**<br>
The map of Leonida, your PlayStation trophies, 100% completion and the mysteries, right next to your controller.

[![Release](https://img.shields.io/github/v/release/SunsetNya/vicelink?label=release&color=ff6f75)](https://github.com/SunsetNya/vicelink/releases/latest)
[![Downloads](https://img.shields.io/github/downloads/SunsetNya/vicelink/total?label=downloads&color=35e0cb)](https://github.com/SunsetNya/vicelink/releases)
[![Build](https://github.com/SunsetNya/vicelink/actions/workflows/build.yml/badge.svg)](https://github.com/SunsetNya/vicelink/actions/workflows/build.yml)
![iOS 26.1 or later](https://img.shields.io/badge/iOS-26.1%2B-000000?logo=apple&logoColor=white)
![Swift and SwiftUI](https://img.shields.io/badge/Swift-SwiftUI-f05138?logo=swift&logoColor=white)
[![MIT License](https://img.shields.io/badge/license-MIT-f3be62)](LICENSE)
[![Support on Ko-fi](https://img.shields.io/badge/Ko--fi-support-ff5e5b?logo=kofi&logoColor=white)](https://ko-fi.com/sunsetnya)

[**⬇️ Download**](https://github.com/SunsetNya/vicelink/releases/latest) · [📲 Install](docs/INSTALL.md) · [🛠️ How it works](#️-how-it-works) · [🤝 Contribute](CONTRIBUTING.md) · [🌐 Español](README.es.md)

</div>

> [!NOTE]
> Free fan-made app, not affiliated with Rockstar Games, Take-Two Interactive, Sony or Microsoft. Available in **English and Spanish**.

<table>
  <tr>
    <td align="center" width="25%"><img src="docs/img/map.webp" alt="Map with reticle"><br><sub><b>Map with reticle</b></sub></td>
    <td align="center" width="25%"><img src="docs/img/map-3d.webp" alt="3D view"><br><sub><b>3D view</b></sub></td>
    <td align="center" width="25%"><img src="docs/img/goals.webp" alt="Trophies and 100%"><br><sub><b>Trophies and 100%</b></sub></td>
    <td align="center" width="25%"><img src="docs/img/trophy.webp" alt="Trophy guide"><br><sub><b>Trophy guide</b></sub></td>
  </tr>
  <tr>
    <td align="center" width="25%"><img src="docs/img/mysteries.webp" alt="Mysteries"><br><sub><b>Mysteries</b></sub></td>
    <td align="center" width="25%"><img src="docs/img/plan.webp" alt="A 30-minute plan"><br><sub><b>A 30-minute plan</b></sub></td>
    <td align="center" width="25%"><img src="docs/img/companion.webp" alt="Companion mode"><br><sub><b>Companion mode</b></sub></td>
    <td align="center" width="25%"><img src="docs/img/today.webp" alt="Today"><br><sub><b>Today</b></sub></td>
  </tr>
</table>

## 🎯 What it is for

GTA VI has no official companion app and no public stats. ViceLink puts on your phone what you would otherwise look up in ten browser tabs: what you are missing, where it is, how to do it and what you can miss for good. It hides the story you have not played yet, and the guides and map work offline.

## ✨ Features

| Feature | What you get |
|---|---|
| 🗺️ **Map of Leonida** | 11,257 locations. Moves like the in-game map: a centre reticle that snaps to icons, road routing, day and night styles, and 3D buildings |
| 🏆 **Trophies** | All 55, with step-by-step guides, the fastest method and common mistakes. They tick themselves off if you connect PlayStation |
| 💯 **100% completion** | The 35 requirements and the 80 challenges, including what does not count |
| 👁️ **Mysteries** | 318 secrets with layered hints: first a nudge, then the area, and the solution only at the end |
| ⏳ **Missables** | 95 warnings by chapter, with a filter for the ones that touch a trophy |
| 📷 **Reads your screenshots** | Recognises the in-game progress screen and records the numbers |
| ⏱️ **Plans** | "I have 30 minutes": it picks what to do, sorts it by distance and draws the route |
| 🎮 **Companion mode** | The current step in large type, also on the Lock Screen, plus alarms at in-game time |
| 🕹️ **Your controller** | Pick PlayStation or Xbox and every guide draws the right buttons |
| 🔎 **Search** | Understands phrases like "secrets at 3 in the morning". Includes 128 codes and 61 cheats |

## 📲 Install

| Requirement | Details |
|---|---|
| Phone | iPhone on **iOS 26.1 or later** (iPhone 11 or newer) |
| Computer | Windows or macOS, for the first install |
| Apple ID | A free one works |

1. Download the `.ipa` from the [latest release](https://github.com/SunsetNya/vicelink/releases/latest).
2. Open it in [Sideloadly](https://sideloadly.io) with your iPhone connected and your Apple ID.
3. On the iPhone, trust your Apple ID and turn on Developer Mode.

Full steps, updating and troubleshooting are in **[docs/INSTALL.md](docs/INSTALL.md)**.

> [!IMPORTANT]
> ViceLink is not on the App Store. With a free Apple ID, Apple makes the signature expire after 7 days and it has to be renewed. Sideloadly can do that for you. You do not lose your progress.

## 🔐 Privacy and PlayStation

- **No server, no accounts, no ads, no analytics.** Your progress stays on your iPhone.
- The app connects to GitHub and the Open GTA 6 Map site (news, map updates and location photos), and to Sony for the trophy art.
- **Connecting PlayStation is optional.** You type your password on Sony's own page and the app never sees it. It keeps an expiring token in the iPhone keychain and only reads: trophies, play time and screenshots.

> [!WARNING]
> Sony offers no official sign-in for apps like this one. ViceLink uses the same one as the PlayStation App, which Sony's terms do not provide for: **the risk to your account is not zero**. Without it everything else works the same and you tick trophies yourself.

## 🛠️ How it works

A native Swift and SwiftUI app with no backend. The guides and the map ship inside the `.ipa`.

```mermaid
flowchart LR
    A["data/guides<br>JSON guides with sources"] -->|validate.py<br>bundle.py| B["guides.en.json<br>guides.es.json"]
    C["Open GTA 6 Map<br>GTADB"] -->|build_map.py<br>build_road_graph.py<br>build_buildings.py| D["GeoJSON, PMTiles<br>and road graph"]
    B --> E((ViceLink))
    D --> E
    F[PlayStation Network] -.->|trophies, play time<br>and screenshots| E
    G["Community<br>news"] -.-> E
    E --> H["Lock Screen,<br>alarms and Shortcuts"]
```

| Part | How it is built | Where |
|---|---|---|
| Map | [MapLibre Native](https://github.com/maplibre/maplibre-native) on Metal, with PMTiles bundled in the app | [`Map/`](app/ViceLink/Map) |
| Routing | A* over a custom graph of Leonida's roads, stored in a compact binary | [`Gps.swift`](app/ViceLink/Core/Gps.swift) |
| Plans | Picks goals by value, time and distance, then trims until they fit the time you have | [`Planner.swift`](app/ViceLink/Core/Planner.swift) |
| Screenshot reader | On-device text recognition with Vision, matched against the 35 requirements in English and Spanish | [`ProgressReader.swift`](app/ViceLink/Capture/ProgressReader.swift) |
| Search | Custom index plus semantic similarity with NaturalLanguage, offline | [`SearchEngine.swift`](app/ViceLink/Core/SearchEngine.swift) |
| In-game clock | Works out the time in Leonida, with different day and night rates | [`LeonidaClock.swift`](app/ViceLink/Core/LeonidaClock.swift) |
| PlayStation | Read-only client that renews its token on its own | [`PSN/`](app/ViceLink/PSN) |
| Languages | Texts in a String Catalog and one guide file per language; the app follows the iPhone or your own choice | [`Localizable.xcstrings`](app/Resources/Localizable.xcstrings) |
| System | ActivityKit, AlarmKit, App Intents and background tasks | [`App/`](app/ViceLink/App), [`Widgets/`](app/Widgets) |

## 🧪 Build

On a Mac with Xcode 26.6 or later and [XcodeGen](https://github.com/yonaskolb/XcodeGen):

```bash
git clone https://github.com/SunsetNya/vicelink.git
cd vicelink/app
mkdir -p Resources/tiles && cd Resources/tiles
curl -LO https://github.com/fbritoferreira/gta6/releases/download/tiles/leonida-night.pmtiles
curl -LO https://github.com/fbritoferreira/gta6/releases/download/tiles/leonida-day.pmtiles
cd ../.. && xcodegen generate && open ViceLink.xcodeproj
```

**No Mac? No problem:** in your fork, GitHub Actions builds the `.ipa` ([`build.yml`](.github/workflows/build.yml)) and runs the tests on a simulated iPhone ([`tests.yml`](.github/workflows/tests.yml)).

## 📚 The data

Each guide is a JSON file in [`data/guides/`](data/guides) with its sources, how far they can be trusted and any open questions. When two guides disagree, the app says so. The format is described in [docs/DATA_FORMAT.md](docs/DATA_FORMAT.md), and you can use the data in your own project.

## 🚧 Known limits

- iPhone only. Automatic trophy sync is for PlayStation 5; on Xbox you tick achievements yourself.
- The in-game clock rate was measured by day. The night rate is worked out from one full day.
- Guides are updated with each app release. The map and the news update on their own.

## 🤝 Contribute

Wrong data, a bug or an idea? [Open an issue](https://github.com/SunsetNya/vicelink/issues/new/choose). To change code or guides, start with [CONTRIBUTING.md](CONTRIBUTING.md).

## ☕ Support

ViceLink is free, with no ads and nothing locked behind a payment. If it helps you in Leonida and you feel like it, you can leave a tip on Ko-fi. Starring the repository helps too.

[![Support me on Ko-fi](https://ko-fi.com/img/githubbutton_sm.svg)](https://ko-fi.com/sunsetnya)

## 🙏 Credits

The map and much of the data come from [Open GTA 6 Map](https://github.com/fbritoferreira/gta6), [Mysteries of Leonida](https://github.com/BeCyberNL/MysteriesOfLeonida), [GTADB](https://map.gtadb.org) and [GTA6SafeCode](https://gta6safecode.com). The full list is in **[CREDITS.md](CREDITS.md)**.

## 📄 License

You can use, change, share and even sell what you make with ViceLink, **as long as you keep the credits**:

- **Code:** [MIT](LICENSE) © 2026 SunsetNya.
- **Guides:** [CC BY 4.0](data/LICENSE.md) © 2026 SunsetNya.
- **Map and locations:** by their authors, under [their own licenses](CREDITS.md).

*Grand Theft Auto* and everything from the game belongs to Rockstar Games and Take-Two Interactive.
