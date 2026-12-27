"""Checks that every text of the app is in app/Resources/Localizable.xcstrings, in every language and with the same gaps.
In the code, texts are written in English as loc("Step \\(i) of \\(n)"); in the catalog each gap is %@ (or %1$@ to reorder) and % is %%.
Usage: python -I tools/check_strings.py [--add]     --add writes the missing ones, marked as new, so that they can be translated"""
import glob,json,os,re,sys

sys.stdout.reconfigure(encoding='utf-8')
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CATALOG = os.path.join(ROOT, 'app', 'Resources', 'Localizable.xcstrings')
LANGUAGES = ('en', 'es')
ESCAPES = {'n': '\n', 't': '\t', '"': '"', '\\': '\\', "'": "'"}


def literal(t, i):
    """Reads the string literal that opens at t[i] and returns its catalog key and where it ends."""
    key, i = '', i + 1
    while t[i] != '"':
        if t[i] != '\\':
            key += '%%' if t[i] == '%' else t[i]
            i += 1
        elif t[i + 1] == '(':
            i, depth, key = i + 2, 1, key + '%@'
            while depth:
                if t[i] == '"':
                    i = literal(t, i)[1]
                    continue
                depth += {'(': 1, ')': -1}.get(t[i], 0)
                i += 1
        elif t[i + 1] == 'u':
            end = t.index('}', i)
            key += chr(int(t[i + 3:end], 16))
            i = end + 1
        else:
            key += ESCAPES[t[i + 1]]
            i += 2
    return key, i + 1


def used():
    keys = {}
    for path in sorted(glob.glob(os.path.join(ROOT, 'app', '*', '**', '*.swift'), recursive=True)):
        if re.search(r'[\\/](Tests|UITests)[\\/]', path):
            continue
        with open(path, encoding='utf-8') as f:
            t = f.read()
        name = os.path.basename(path)
        for m in re.finditer(r'\bloc\((?=")', t):
            keys.setdefault(literal(t, m.end())[0], name)
        # Shortcuts and enum cases shown with `.shown` are plain literals.
        for m in re.finditer(r'(?:LocalizedStringResource = |IntentDescription\(|@Parameter\(title: |shortTitle: )(?=")', t):
            keys.setdefault(literal(t, m.end())[0], name)
        for m in re.finditer(r'enum \w+: String, CaseIterable, Identifiable \{\s*case ([^;\n]*)', t):
            for s in re.findall(r'= "([^"]*)"', m[1]):
                keys.setdefault(s.replace('%', '%%'), name)
    return keys


def gaps(s):
    """The gaps of a pattern, in the order of the arguments."""
    s, n, r = s.replace('%%', ''), 0, []
    for m in re.finditer(r'%(?:(\d)\$)?@', s):
        n += 1
        r.append(int(m[1] or n))
    return sorted(r)


if __name__ == '__main__':
    with open(CATALOG, encoding='utf-8') as f:
        catalog = json.load(f)
    strings, keys, problems = catalog['strings'], used(), 0
    for key, name in keys.items():
        if key not in strings:
            problems += 1
            print(f'missing ({name}): {key}')
            if '--add' in sys.argv:
                strings[key] = {'extractionState': 'manual', 'localizations': {'en': {'stringUnit': {'state': 'translated', 'value': key}}, 'es': {'stringUnit': {'state': 'new', 'value': key}}}}
    for key, entry in strings.items():
        for language in LANGUAGES:
            unit = entry.get('localizations', {}).get(language, {}).get('stringUnit')
            if not unit or not unit['value'] or unit['state'] != 'translated':
                problems += 1
                print(f'no {language}: {key}')
            elif gaps(unit['value']) != gaps(key):
                problems += 1
                print(f'different gaps in {language}: {key} / {unit["value"]}')
        if key not in keys:
            problems += 1
            print(f'unused: {key}')
    if '--add' in sys.argv:
        with open(CATALOG, 'w', encoding='utf-8', newline='\n') as f:
            json.dump(catalog, f, ensure_ascii=False, indent=2, sort_keys=True)
    print(f'{len(keys)} texts, {problems} problems')
    sys.exit(bool(problems))
