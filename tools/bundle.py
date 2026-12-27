"""Joins data/guides/<language>/*.json into the files the app reads: app/Resources/data/guides.<language>.json.
Usage: python -I tools/bundle.py"""
import datetime,json,os,sys

sys.stdout.reconfigure(encoding='utf-8')
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LANGUAGES = ('en', 'es')
# file in data/guides/<language> -> field in the bundle
SECTIONS = {'trophies': 'trophies', 'completion': 'completion', 'challenges': 'challenges', 'missions': 'missions', 'chapters': 'chapters',
            'missables': 'missables', 'timed-events': 'timedEvents', 'news': 'news', 'codes': 'codes', 'cheats': 'cheats', 'quick-answers': 'answers'}


def read(*path):
    with open(os.path.join(ROOT, 'data', *path), encoding='utf-8') as f:
        return json.load(f)


def bundle(language):
    guides = lambda name: read('guides', language, name + '.json')
    today = datetime.date.today()
    pack = {'version': today.strftime('%Y.%m.%d'), 'generated': today.isoformat()}
    pack |= {field: guides(name) for name, field in SECTIONS.items()}
    pack['secrets'] = guides('cases') + guides('secrets')
    pack['realMinutesPerDay'] = read('clock.json')['realMinutesPerDay']
    pack['notCounted'] = read('not-counted.json')
    return pack


if __name__ == '__main__':
    for language in LANGUAGES:
        pack, path = bundle(language), os.path.join(ROOT, 'app', 'Resources', 'data', f'guides.{language}.json')
        with open(path, 'w', encoding='utf-8', newline='\n') as f:
            json.dump(pack, f, ensure_ascii=False, separators=(',', ':'))
        print(language, {k: len(v) for k, v in pack.items() if isinstance(v, list)}, f'{os.path.getsize(path) / 1e6:.2f} MB')
