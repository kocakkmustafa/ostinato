"""Rebuild lib/app/app_message_ids.dart from reviewed EN/TR source pairs.

A message id is the first 16 hex digits of sha256(en + "\\0" + tr); the 14
locale catalogs (assets/l10n/<tag>.json) are keyed by that id. The original
generator was not kept in the repo; this one reproduces the checked-in table
byte for byte (--check) and can add new pairs from lesson sources.

  python3 tool/build_message_ids.py --check
  python3 tool/build_message_ids.py --pending content/v1   # ids not yet in the table
  python3 tool/build_message_ids.py --add content/v1       # add them to the table
  python3 tool/build_message_ids.py --prune content/v1 content/ui docs/practice/copy --dry-run
  python3 tool/build_message_ids.py --prune content/v1 content/ui docs/practice/copy   # OST-137

--prune removes orphan ids from the table and the 14 catalogs. An id is an
orphan when its EN or TR text appears in no JSON source root and no Dart
literal under --dart (default lib/; the table file itself is never a
source). The two halves may come from different sources. Default runs only
ever add; --prune is explicit and --dry-run lists without writing.

Plural sources are hand-reviewed and kept verbatim. Adding a pair only adds
its id: translations for the 12 other locales are a separate, reviewed step
(--pending lists what each catalog is missing).
"""
from __future__ import annotations

import argparse
import hashlib
import json
import re
import sys
from collections import Counter
from pathlib import Path

APP = Path(__file__).resolve().parents[1]
TABLE = APP / 'lib' / 'app' / 'app_message_ids.dart'
L10N = APP / 'assets' / 'l10n'
HEADER = ('// Generated from reviewed source pairs; '
          'presentation IDs do not own progress.\n')
PAIR_RE = re.compile(r'^  \("((?:[^"\\]|\\.)*)", "((?:[^"\\]|\\.)*)"\): "([0-9a-f]{16})",$')
PLACEHOLDER_RE = re.compile(r'\{([A-Za-z]\w*)\}')


def message_id(en: str, tr: str) -> str:
    return hashlib.sha256(f'{en}\0{tr}'.encode('utf-8')).hexdigest()[:16]


def _unescape(s: str) -> str:
    return re.sub(r'\\(.)', lambda m: '\n' if m[1] == 'n' else m[1], s)


def _escape(s: str) -> str:
    return (s.replace('\\', '\\\\').replace('"', '\\"').replace('$', '\\$')
            .replace('\n', '\\n'))


def parse(text: str) -> tuple[dict[tuple[str, str], str], str]:
    """Return the id table and the verbatim plural-source block."""
    lines = text.split('\n')
    if lines[0] + '\n' != HEADER or lines[1] != \
            'const appMessageIds = <(String, String), String>{':
        raise ValueError('unexpected table header')
    pairs: dict[tuple[str, str], str] = {}
    i = 2
    while lines[i] != '};':
        m = PAIR_RE.match(lines[i])
        if not m:
            raise ValueError(f'line {i + 1}: not a pair entry')
        pairs[(_unescape(m[1]), _unescape(m[2]))] = m[3]
        i += 1
    plural_start = text.index('const appMessagePluralSources')
    return pairs, text[plural_start:]


def placeholders(pairs: dict[tuple[str, str], str]) -> dict[str, dict[str, int]]:
    out = {}
    for (en, _tr), mid in pairs.items():
        # Counter keeps first-appearance order, which the table follows.
        names = Counter(PLACEHOLDER_RE.findall(en))
        if names:
            out[mid] = dict(names)
    return out


def render(pairs: dict[tuple[str, str], str], plural_block: str) -> str:
    rows = sorted(pairs.items(), key=lambda kv: kv[1])
    out = [HEADER, 'const appMessageIds = <(String, String), String>{\n']
    out += [f'  ("{_escape(en)}", "{_escape(tr)}"): "{mid}",\n'
            for (en, tr), mid in rows]
    out.append('};\n\nconst appMessagePlaceholders = <String, Map<String, int>>{\n')
    for mid, names in sorted(placeholders(pairs).items()):
        body = ', '.join(f'"{k}": {v}' for k, v in names.items())
        out.append(f'  "{mid}": {{{body}}},\n')
    out.append('};\n\n')
    return ''.join(out) + plural_block


def source_pairs(root: Path) -> dict[tuple[str, str], str]:
    """Every {en, tr} object in the JSON files under root."""
    found: dict[tuple[str, str], str] = {}

    def walk(value: object) -> None:
        if isinstance(value, dict):
            if isinstance(value.get('en'), str) and isinstance(value.get('tr'), str):
                found[(value['en'], value['tr'])] = message_id(value['en'], value['tr'])
            for child in value.values():
                walk(child)
        elif isinstance(value, list):
            for child in value:
                walk(child)

    for path in sorted(root.rglob('*.json')):
        walk(json.loads(path.read_text('utf-8')))
    return found


_ESCAPES = {'n': '\n', 't': '\t', 'r': '\r', 'b': '\b', 'f': '\f', 'v': '\v'}
_QUOTES = '\'"'


def _skip_interpolation(text: str, i: int) -> int:
    """`i` is just after `${`; return the index after the matching `}`."""
    depth = 1
    while i < len(text) and depth:
        c = text[i]
        if c in _QUOTES or (c == 'r' and text[i + 1:i + 2] in tuple(_QUOTES)):
            _, _, i = _read_literal(text, i)
            continue
        depth += (c == '{') - (c == '}')
        i += 1
    return i


def _read_literal(text: str, i: int) -> tuple[str, bool, int]:
    """Read one Dart string literal at `i`: (decoded value, interpolated?, next index)."""
    raw = text[i] == 'r'
    i += raw
    q = text[i]
    triple = text[i:i + 3] == q * 3
    end = q * 3 if triple else q
    i += len(end)
    out: list[str] = []
    dynamic = False
    while i < len(text) and not text.startswith(end, i):
        c = text[i]
        if raw or c not in '\\$':
            out.append(c)
            i += 1
        elif c == '\\':
            nxt = text[i + 1:i + 2]
            if nxt == 'x':
                out.append(chr(int(text[i + 2:i + 4], 16)))
                i += 4
            elif nxt == 'u' and text[i + 2:i + 3] == '{':
                close = text.index('}', i)
                out.append(chr(int(text[i + 3:close], 16)))
                i = close + 1
            elif nxt == 'u':
                out.append(chr(int(text[i + 2:i + 6], 16)))
                i += 6
            else:
                out.append(_ESCAPES.get(nxt, nxt))
                i += 2
        elif text[i + 1:i + 2] == '{':
            dynamic = True
            i = _skip_interpolation(text, i + 2)
        elif re.match(r'[A-Za-z_]', text[i + 1:i + 2]):
            dynamic = True
            i += 2
        else:
            out.append(c)
            i += 1
    return ''.join(out), dynamic, i + len(end)


def dart_literals(text: str) -> set[str]:
    """Every string a Dart source spells out statically.

    Adjacent literals concatenate; a run with any `$` interpolation is dynamic
    and dropped; comments are skipped."""
    found: set[str] = set()
    run: list[str] = []
    dynamic = False

    def flush() -> None:
        nonlocal run, dynamic
        if run and not dynamic:
            found.add(''.join(run))
        run, dynamic = [], False

    i = 0
    while i < len(text):
        c = text[i]
        if c.isspace():
            i += 1
        elif text.startswith('//', i):
            nl = text.find('\n', i)
            i = len(text) if nl < 0 else nl
        elif text.startswith('/*', i):
            depth = 1
            i += 2
            while i < len(text) and depth:
                if text.startswith('/*', i):
                    depth, i = depth + 1, i + 2
                elif text.startswith('*/', i):
                    depth, i = depth - 1, i + 2
                else:
                    i += 1
        elif c in _QUOTES or (c == 'r' and text[i + 1:i + 2] in tuple(_QUOTES)
                              and not (text[i - 1:i].isalnum() or text[i - 1:i] == '_')):
            value, dyn, i = _read_literal(text, i)
            run.append(value)
            dynamic = dynamic or dyn
        else:
            flush()
            i += 1
    flush()
    return found


def dart_root_literals(root: Path, exclude: Path | None = None) -> set[str]:
    """Literals of every .dart file under root, except `exclude` (the table
    itself spells out every pair and would make every pair look used)."""
    found: set[str] = set()
    for path in sorted(root.rglob('*.dart')):
        if exclude is None or path.resolve() != exclude.resolve():
            found |= dart_literals(path.read_text('utf-8'))
    return found


def json_strings(root: Path) -> set[str]:
    """Every string value in the JSON files under root."""
    found: set[str] = set()
    stack: list[object] = [json.loads(p.read_text('utf-8')) for p in sorted(root.rglob('*.json'))]
    while stack:
        value = stack.pop()
        if isinstance(value, str):
            found.add(value)
        elif isinstance(value, dict):
            stack.extend(value.values())
        elif isinstance(value, list):
            stack.extend(value)
    return found


def orphans(pairs: dict[tuple[str, str], str],
            strings: set[str]) -> dict[tuple[str, str], str]:
    """Table pairs whose EN or TR text no source spells out. The two halves
    may come from different sources (EN from a JSON catalog, TR from a Dart
    map: the pair is composed at run time), so the test is conservative: a
    pair is orphaned only when nothing can possibly look it up."""
    return {pair: mid for pair, mid in pairs.items()
            if not (pair[0] in strings and pair[1] in strings)}


PLURAL_ID_RE = re.compile(r'^  "([0-9a-f]{16})": \{', re.M)


def prune_table(text: str, drop: set[str]) -> str:
    """The table without the dropped ids (placeholders follow the pairs).
    Plural sources are hand-reviewed: an id kept there is never dropped."""
    pairs, plural = parse(text)
    held = drop & set(PLURAL_ID_RE.findall(plural))
    if held:
        raise ValueError(f'plural-source ids cannot be pruned: {sorted(held)}')
    return render({p: m for p, m in pairs.items() if m not in drop}, plural)


def prune_catalog(text: str, drop: set[str]) -> str:
    """A locale catalog without the dropped ids, same JSON layout."""
    data = json.loads(text)
    for mid in drop:
        data['messages'].pop(mid, None)
    return json.dumps(data, ensure_ascii=False, indent=2) + '\n'


def check(text: str) -> list[str]:
    pairs, plural = parse(text)
    errors = [f'{mid}: id does not match sha256 of its pair'
              for (en, tr), mid in pairs.items() if message_id(en, tr) != mid]
    if len(set(pairs.values())) != len(pairs):
        errors.append('duplicate ids')
    if render(pairs, plural) != text:
        errors.append('regenerated table differs from the checked-in file')
    return errors


def pending(pairs: dict[tuple[str, str], str], new: dict[tuple[str, str], str]) -> dict:
    """New ids, and for each locale catalog the ids it still lacks."""
    known = set(pairs.values())
    add = {mid: {'en': en, 'tr': tr} for (en, tr), mid in sorted(new.items(), key=lambda kv: kv[1])
           if mid not in known}
    wanted = {mid for mid in new.values()}
    missing = {}
    for catalog in sorted(L10N.glob('*.json')):
        locale = catalog.stem
        if locale in ('en', 'tr'):
            continue
        have = json.loads(catalog.read_text('utf-8'))['messages']
        missing[locale] = sorted(wanted - have.keys())
    return {'newIds': add, 'missingTranslations': missing}


def prune(text: str, roots: list[Path], dart: Path, dry_run: bool) -> int:
    """List (--dry-run) or remove table pairs nothing in the code can look up."""
    pairs, _ = parse(text)
    strings = dart_root_literals(APP / dart, exclude=TABLE)
    for root in roots:
        strings |= json_strings(APP / root)
    gone = orphans(pairs, strings)
    drop = set(gone.values())
    catalogs = sorted(L10N.glob('*.json'))
    report = {
        'tableBefore': len(pairs),
        'orphans': len(gone),
        'tableAfter': len(pairs) - len(gone),
        'dryRun': dry_run,
        'items': [{'id': mid, 'en': en, 'tr': tr} for (en, tr), mid in
                  sorted(gone.items(), key=lambda kv: kv[1])],
        'catalogKeysRemoved': {
            c.stem: len(drop & json.loads(c.read_text('utf-8'))['messages'].keys())
            for c in catalogs},
    }
    json.dump(report, sys.stdout, ensure_ascii=False, indent=2)
    sys.stdout.write('\n')
    if dry_run or not drop:
        return 0
    new_table = prune_table(text, drop)
    new_catalogs = {c: prune_catalog(c.read_text('utf-8'), drop) for c in catalogs}
    TABLE.write_text(new_table, 'utf-8')
    for c, body in new_catalogs.items():
        c.write_text(body, 'utf-8')
    return 0


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser()
    mode = ap.add_mutually_exclusive_group(required=True)
    mode.add_argument('--check', action='store_true')
    mode.add_argument('--pending', type=Path)
    mode.add_argument('--add', type=Path)
    mode.add_argument('--prune', type=Path, nargs='+', metavar='SOURCE_ROOT')
    ap.add_argument('--dart', type=Path, default=Path('lib'),
                    help='Dart root scanned for spelled-out pairs (--prune)')
    ap.add_argument('--dry-run', action='store_true',
                    help='--prune: list what would go, change nothing')
    args = ap.parse_args(argv)
    text = TABLE.read_text('utf-8')
    if args.prune:
        return prune(text, args.prune, args.dart, args.dry_run)
    if args.check:
        errors = check(text)
        for e in errors:
            print(e, file=sys.stderr)
        return 1 if errors else 0
    pairs, plural = parse(text)
    new = source_pairs(APP / (args.pending or args.add))
    if args.pending:
        json.dump(pending(pairs, new), sys.stdout, ensure_ascii=False, indent=2)
        sys.stdout.write('\n')
        return 0
    clash = {mid for pair, mid in new.items() if mid in pairs.values() and pairs.get(pair) != mid}
    if clash:
        print(f'id collision: {sorted(clash)}', file=sys.stderr)
        return 1
    TABLE.write_text(render({**pairs, **new}, plural), 'utf-8')
    return 0


if __name__ == '__main__':
    sys.exit(main())
