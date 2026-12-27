# Contributing to ViceLink

Thanks for helping out. Issues and pull requests are welcome in English or Spanish. Code, comments and commit messages are in English.

## Reporting something

- **Wrong data** (a location, a code, a guide): use the "Wrong or missing data" template and say where the right information comes from.
- **An app bug:** use the "App bug" template. If the app closes on its own, the iPhone's report helps a lot: Settings → Privacy & Security → Analytics & Improvements → Analytics Data → the file starting with "ViceLink".

Never paste passwords or PlayStation tokens (`npsso`) into an issue.

## Changing the guides

You do not need a Mac, only Python 3.

1. Edit the entry in `data/guides/en/` and the same one in `data/guides/es/`. If you only speak one of the languages, say so in the pull request and someone will do the other. The format and rules are in [docs/DATA_FORMAT.md](docs/DATA_FORMAT.md).
2. Look up location ids: `python -I tools/find_place.py "rusty anchor"`.
3. Check: `python -I tools/validate.py` must report 0 problems. It also makes sure both languages say the same.
4. Bundle: `python -I tools/bundle.py`, and commit the files it writes in `app/Resources/data/` too.

Three rules:

- **Nothing made up.** Every entry lists its sources. With only one, it is marked `single-source`; if they disagree, that goes in `doubts`.
- **Your own words.** Check the facts, do not copy sentences.
- **No spoilers.** `safeName`, `summary` and `subtleHint` never give the solution away.

## Changing the app

```
app/ViceLink/     the app: App, Core, Map, PSN, Capture, Screens, Design
app/Widgets/      Lock Screen and Dynamic Island
app/Shared/       used by both
app/Resources/    guides, map, pins and texts
app/Tests/        unit tests
app/UITests/      tours that use the app and take pictures
data/guides/      the guides, one folder per language
tools/            scripts for data, map and tests
```

- Build steps are in the [README](README.md#-build).
- The project is `MainActor` by default: data types are marked `nonisolated`.
- Texts are written in English as `loc("Step \(i) of \(n)")` and translated in `app/Resources/Localizable.xcstrings`. `python -I tools/check_strings.py --add` adds the new ones and tells you what is missing.
- Controller buttons are written as `{square}` or `{L2}` and drawn for the user's console.
- If you fix a bug, add a test that fails without your fix.
- Screenshots help when reviewing anything visible.

When you open a pull request, GitHub checks the texts, the guides and the syntax, and runs search, plans, routing and the screenshot reader on Linux with the real data.

`build_map.py`, `build_road_graph.py` and `build_buildings.py` rebuild the map and need the original data from [Open GTA 6 Map](https://github.com/fbritoferreira/gta6) and [GTADB](https://map.gtadb.org) in `references/` and `research/`, which are not in the repository. Everything else works with what is here.

## License of your contributions

By sending a change you agree to publish it under the same license: [MIT](LICENSE) for code and [CC BY 4.0](data/LICENSE.md) for guides.
