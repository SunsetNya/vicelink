# Data format

The guides live in `data/guides/`, one folder per language (`en`, `es`) with the same files in each. Every file is a JSON array in UTF-8. `tools/bundle.py` joins them into `app/Resources/data/guides.<language>.json`, which is what the app reads.

## Rules

- **Our own words.** Check the facts, never copy sentences. Only the official trophy name and description are literal.
- Names from the game (missions, places, characters, shops) stay as the English version of the game shows them, in every language.
- **Nothing made up.** If no source gives a value, the field is `null` or an empty list. If two sources disagree, explain it in `doubts`.
- Every entry has `sources`: title and URL of pages that were actually opened and read. `"verification": "confirmed"` needs at least two independent ones.
- For a place, use the `loc` id of a location on the map whenever there is one (find it with `tools/find_place.py`). Otherwise give a `point` in map units (0 to 1024, with y growing south) and its `precision`.
- **Both languages say the same.** `python -I tools/validate.py` compares them entry by entry: same ids, places, codes, numbers and buttons.

**The hint levels are strict:** `safeName`, `summary` and `subtleHint` must not reveal the solution, the exact spot or any code. `guidance` gives the area and the conditions, still without the exact spot or codes.

## Writing steps

The player follows one step per screen while playing, so:

- Each step stands alone: what to do, to what, and how many. "Kick 10 pedestrians in under 60 seconds", not "chain 10".
- What you need first goes in `prerequisites`, never repeated as a step.
- A place where it is easier is not a requirement: say it works anywhere and put the suggestion in `help`.
- `help` is one optional line in small type: why, a tip, or where to get something. `null` when there is nothing useful to add.
- Controller buttons are tokens with their PlayStation name, and the app draws the ones on the user's controller: `{square}` `{triangle}` `{circle}` `{cross}` `{L1}` `{R1}` `{L2}` `{R2}` `{L3}` `{R3}` `{dpad}` `{dpad-up}` `{dpad-down}` `{dpad-left}` `{dpad-right}` `{left-stick}` `{right-stick}` `{touchpad}` `{options}`.

```json
{"text": "Ride slowly past a person and press {square} when they're right beside you to kick them.",
 "help": "It has to be a kick: running people over does not count.",
 "location": null}
```

## Location

Used inside everything else.

```json
{"name": "Ocean View Rooftop Bar", "loc": "food-and-drink-012", "point": null, "precision": "exact", "indoors": true, "note": "On the roof"}
```

`point` is `{"x": 571.2, "y": 480.1}` when there is no `loc`; `precision` is `exact` or `area`.

## Files

| File | Contents | Main fields |
|---|---|---|
| `trophies.json` | The 55 trophies | `whatToDo`, `subtleHint` (hint 1), `guidance` (hint 2), `prerequisites`, `steps`, `fastestMethod`, `mistakes`, `ifItDoesNotUnlock`, `missable`, `counter` |
| `completion.json` | The 35 lines of 100% completion | `goal`, `total`, `weight`, `whatCounts`, `howTo`, `texts` (how the game's screen shows it) |
| `challenges.json` | The 80 challenges | `group`, `whatToDo`, `tip` |
| `missions.json`, `chapters.json` | Missions and chapters | `chapter`, `kind` (`main`, `optional`, `strangers`), `safeSummary`, `unlockedAfter`, `location` |
| `missables.json` | Things you can miss | `warnAfter`, `limit`, `whatToDo`, `affectsTrophy`, `trophies` |
| `cases.json` | Mysteries told in stages | `stages` (each with its hints, `steps`, `codes` and `locations`), `whatHappens`, `meaning`, `theories`, `debunked`, `openQuestions` |
| `secrets.json` | Single-spot secrets | The same, with one stage |
| `codes.json`, `cheats.json`, `timed-events.json`, `news.json`, `quick-answers.json` | Codes, cheats, timed events, news and answers to common searches | |

`data/clock.json` has the length of an in-game day and `data/not-counted.json` the map marks that do not count towards 100%.

## Shared values

- `verification`: `confirmed`, `single-source`, `disputed`; for mysteries also `theory`, `rumor`, `debunked`.
- `character`: `jason`, `lucia`, `either`, `together`.
- `timeWindow`: `{"from": "22:00", "until": "04:00"}` in in-game time.
