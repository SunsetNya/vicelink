"""Checks the guides: required fields, known values, places that exist, and that every language says the same.
Usage: python -I tools/validate.py"""
import collections,json,os,re,sys

sys.stdout.reconfigure(encoding='utf-8')
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FILES = ('trophies', 'completion', 'challenges', 'missions', 'chapters', 'missables', 'cases', 'secrets', 'timed-events', 'news', 'codes', 'cheats', 'quick-answers')
VALUES = {
    'verification': {'confirmed', 'single-source', 'disputed', 'theory', 'rumor', 'debunked'},
    'character': {'jason', 'lucia', 'either', 'together'},
    'precision': {'exact', 'area'},
    'category': {'paranormal', 'murders', 'aliens', 'conspiracy', 'puzzle', 'gta-reference', 'rockstar-reference', 'screen', 'ambient', 'character', 'hidden-message', 'creature'},
}
BUTTONS = {'square', 'triangle', 'circle', 'cross', 'L1', 'R1', 'L2', 'R2', 'L3', 'R3', 'dpad', 'dpad-up', 'dpad-down', 'dpad-left', 'dpad-right', 'left-stick', 'right-stick', 'touchpad', 'options'}
# Fields that hold ids, names or numbers and therefore are the same in every language.
SHARED = {'id', 'icon', 'loc', 'point', 'kind', 'character', 'status', 'verification', 'precision', 'category', 'mapKinds', 'mapKind', 'completionLine', 'countingKinds', 'related', 'trophies', 'date', 'from', 'until',
          'value', 'possible', 'seenList', 'arrows', 'englishName', 'goal', 'total', 'weight', 'difficulty', 'minutes', 'chapter', 'minChapter', 'order', 'number', 'url', 'secrets', 'isCase', 'singleSource',
          'spoilsStory', 'nameSpoils', 'hidden', 'affectsTrophy', 'affectsCompletion', 'indoors'}
TIME, TOKEN = re.compile(r'^\d\d:\d\d$'), re.compile(r'\{([\w-]+)\}')
# Lower-case words that give away a text left in Spanish. Proper nouns keep theirs, such as Ponce de León or La Perle.
SPANISH = re.compile(r'\b(con|para|por|desde|hasta|cuando|está|están|una|unos|todos|todas|según|más|qué|cómo|dónde|sin|también|los|las|el|del|y(?!=)|guía|lista|mapa|códigos|misiones|trofeos|logros|carreras|cartas|otras|pistas|filas?|puerta|cajas?|dinero|como|garaje|capítulo|relación|misterio|[Cc]uaderno)\b|\d \d{3}\b|\d \$')
IN_SPANISH = {'spanishName', 'texts', 'keywords', 'url', 'id', 'related', 'icon', 'loc'}
problems = collections.Counter()


def fail(where, what):
    problems[where.split(' ')[0]] += 1
    if sum(problems.values()) <= 80:
        print(f'{where}: {what}')


def read(path):
    with open(os.path.join(ROOT, path), encoding='utf-8') as f:
        return json.load(f)


PLACES = {p['id'] for p in read('app/Resources/data/places.en.json')}
KINDS = {c['k'] for c in read('app/Resources/data/categories.en.json')}


def check(x, where, key=''):
    """One language on its own."""
    if isinstance(x, dict):
        if 'from' in x and 'until' in x and not (TIME.match(x['from']) and TIME.match(x['until'])):
            fail(where, f'bad time {x["from"]}–{x["until"]}')
        if x.get('loc') and x['loc'] not in PLACES:
            fail(where, f'unknown place {x["loc"]}')
        if x.get('point') and not all(0 <= x['point'][a] <= 1024 for a in 'xy'):
            fail(where, 'point outside the map')
        for k, v in x.items():
            check(v, where, k)
    elif isinstance(x, list):
        if key == 'sources' and not x:
            fail(where, 'no sources')
        for v in x:
            check(v, where, key)
    elif isinstance(x, str):
        if key in VALUES and x not in VALUES[key]:
            fail(where, f'{key} cannot be "{x}"')
        if key in ('mapKinds', 'mapKind', 'countingKinds') and x not in KINDS:
            fail(where, f'unknown map kind {x}')
        for t in TOKEN.findall(x):
            if t not in BUTTONS:
                fail(where, f'unknown button {{{t}}}')
        if ' en ' in where + ' ' and key not in IN_SPANISH and SPANISH.search(x):
            fail(where, f'{key} looks like Spanish: {x[:80]!r}')
        if not x.strip():
            fail(where, f'empty text in {key}')


def compare(a, b, where, key=''):
    """The same entry in two languages: same shape, same facts, same buttons."""
    if type(a) is not type(b) and not (isinstance(a, (int, float)) and isinstance(b, (int, float))):
        return fail(where, f'{key} differs between languages')
    if isinstance(a, dict):
        if a.keys() != b.keys():
            fail(where, f'fields differ: {sorted(a.keys() ^ b.keys())}')
        for k in a.keys() & b.keys():
            compare(a[k], b[k], where, k)
    elif isinstance(a, list):
        if len(a) != len(b):
            return fail(where, f'{key} has {len(a)} and {len(b)} items')
        for x, y in zip(a, b):
            compare(x, y, where, key)
    elif key == 'value' and isinstance(a, str) and isinstance(b, str) and re.search('[a-z]{3}', a) and re.findall('[A-Z0-9]{3,}', a) == re.findall('[A-Z0-9]{3,}', b):
        pass  # a code with an explanation, not only the code
    elif key in SHARED and a != b:
        fail(where, f'{key} differs: {a!r} / {b!r}')
    elif isinstance(a, str) and sorted(TOKEN.findall(a)) != sorted(TOKEN.findall(b)):
        fail(where, f'different buttons: {a[:70]!r} / {b[:70]!r}')


if __name__ == '__main__':
    for name in FILES:
        en, es = (read(f'data/guides/{language}/{name}.json') for language in ('en', 'es'))
        for language, entries in (('en', en), ('es', es)):
            seen = collections.Counter(e.get('id') for e in entries if 'id' in e)
            for i in (i for i, n in seen.items() if n > 1):
                fail(f'{name} {i}', 'repeated id')
            for e in entries:
                check(e, f'{name} {language} {e.get("id", e.get("number", "?"))}')
        if [e.get('id') for e in en] != [e.get('id') for e in es]:
            fail(name, 'the languages do not have the same entries in the same order')
        else:
            for a, b in zip(en, es):
                compare(a, b, f'{name} {a.get("id", a.get("number", "?"))}')
        print(f'{name}: {len(en)} entries')
    # The marks of the first saves, which had Spanish ids, have to lead to entries that still exist.
    here = {f'{p}/{e["id"]}' for p, f in (('s', 'cases'), ('s', 'secrets'), ('p', 'missables'), ('q', 'missions')) for e in read(f'data/guides/en/{f}.json')}
    here |= {f'e/{e["id"]}/{s["id"]}' for f in ('cases', 'secrets') for e in read(f'data/guides/en/{f}.json') for s in e['stages']}
    for old, new in read('app/Resources/data/legacy-ids.json').items():
        if new not in here:
            fail(f'legacy-ids {old}', f'leads to {new}, which does not exist')
    print('problems:', sum(problems.values()), dict(problems) or '')
    sys.exit(bool(problems))
