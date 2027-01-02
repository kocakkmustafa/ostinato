"""Rebuild lib/app/app_message_ids.dart from reviewed EN/TR source pairs.

A message id is the first 16 hex digits of sha256(en + "\\0" + tr); the 14
locale catalogs (assets/l10n/<tag>.json) are keyed by that id. The original
generator was not kept in the repo; this one reproduces the checked-in table
byte for byte (--check) and can add new pairs from lesson sources.

  python3 tool/build_message_ids.py --check
  python3 tool/build_message_ids.py --pending content/v1   # ids not yet in the table
  python3 tool/build_message_ids.py --add content/v1       # add them to the table
  python3 tool/build_message_ids.py --pin                  # write the inventory after texts came or went
  python3 tool/build_message_ids.py --join                 # in a merge: table and catalogs of both sides, by id
  python3 tool/build_message_ids.py --prune --dry-run      # list the orphan clusters A/B/C/D/D?
  python3 tool/build_message_ids.py --prune --clusters A   # OST-137: remove only the approved clusters
  python3 tool/build_message_ids.py --prune --clusters A --ids-file ids.json   # OST-279: only the listed ids

--prune looks at every git-tracked text file (the table and the generated
catalogs excluded): JSON values and Dart literals (interpolations normalised
to {v0}, {v1}, ...) plus the raw text of other files. A pair is an orphan when
its EN or TR half cannot be looked up at run time; the halves may come from
different sources. Clusters: A nowhere, B nowhere with placeholders, C only in
tests/docs/tooling (never pruned), D one half revised (a current pair exists),
D? one half revised, no proof (never pruned). Default runs only ever add;
--prune writes only what --clusters names, and --dry-run lists without writing.

The inventory (tool/message_id_inventory.txt, O2-JOINFILES) replaces the one
pinned number of texts, which every branch had to change. It has one line per
source file with the number of table texts counted there, and one line per text
no source file carries. A text in several files is counted in the first, so the
lines add up to the size of the table: whatever changes that number changes a
line. --check compares; only --pin writes it, and prints what came and went.

Plural sources are hand-reviewed and kept verbatim. Adding a pair only adds
its id: translations for the 12 other locales are a separate, reviewed step
(--pending lists what each catalog is missing).
"""
from __future__ import annotations

import argparse
import hashlib
import json
import re
import subprocess
import sys
from collections import Counter
from pathlib import Path

APP = Path(__file__).resolve().parents[1]
TABLE = APP / 'lib' / 'app' / 'app_message_ids.dart'
L10N = APP / 'assets' / 'l10n'
INVENTORY = APP / 'tool' / 'message_id_inventory.txt'
SOURCE_ROOTS = ('assets/content', 'content/ui', 'content/v1', 'docs/practice/copy')
APPROVED = APP / 'tools' / 'l10n_promise_approved.v1.json'


def new_course_folders() -> tuple[str, ...]:
    """content/v1 folders of the courses registered in new_courses.dart. Their
    texts live in the lesson files and their own language files, not in the
    table (docs/course-factory.md; test/new_courses_test.dart holds them)."""
    registry = APP / 'lib' / 'app' / 'course' / 'new_courses.dart'
    if not registry.is_file():
        return ()
    codes = re.findall(r"^  '([a-z]{3})': NewCourseLine\.", registry.read_text('utf-8'), re.M)
    return tuple(f'content/v1/{code}/' for code in codes)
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


def source_pairs(root: Path, skip: tuple[str, ...] = ()) -> dict[tuple[str, str], str]:
    """Every {en, tr} object in the JSON file `root`, or in the JSON files under it;
    `skip`: repository folders left out."""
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

    for path in [root] if root.is_file() else sorted(root.rglob('*.json')):
        if skip and path.relative_to(APP).as_posix().startswith(skip):
            continue
        walk(json.loads(path.read_text('utf-8')))
    return found


_ESCAPES = {'n': '\n', 't': '\t', 'r': '\r', 'b': '\b', 'f': '\f', 'v': '\v'}
_QUOTES = '\'"'


def _skip_interpolation(text: str, i: int, nested: list[str]) -> int:
    """`i` is just after `${`; return the index after the matching `}`.
    String literals inside the expression are code too: they go to `nested`."""
    depth = 1
    while i < len(text) and depth:
        c = text[i]
        if c in _QUOTES or (c == 'r' and text[i + 1:i + 2] in tuple(_QUOTES)):
            value, i = _read_literal(text, i, nested)
            nested.append(norm(value))
            continue
        depth += (c == '{') - (c == '}')
        i += 1
    return i


_HOLE = '\x00'  # stands for one `$x` / `${...}` interpolation until norm() numbers it
_PLACEHOLDER = re.compile(r'\x00|\{[A-Za-z]\w*\}')


def norm(text: str) -> str:
    """Number every placeholder (`{name}` or a Dart interpolation) {v0}, {v1}, ...
    in order, so `'$a of ${b.c}'` and `'{v0} of {v1}'` compare equal."""
    count = iter(range(10_000))
    return _PLACEHOLDER.sub(lambda _m: '{v%d}' % next(count), text)


def _read_literal(text: str, i: int, nested: list[str]) -> tuple[str, int]:
    """Read one Dart string literal at `i`: (decoded value with interpolations
    as holes, next index). Literals found inside its interpolations are added
    to `nested`."""
    raw = text[i] == 'r'
    i += raw
    q = text[i]
    triple = text[i:i + 3] == q * 3
    end = q * 3 if triple else q
    i += len(end)
    out: list[str] = []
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
            out.append(_HOLE)
            i = _skip_interpolation(text, i + 2, nested)
        elif re.match(r'[A-Za-z_]', text[i + 1:i + 2]):
            out.append(_HOLE)
            i += 1
            while re.match(r'\w', text[i:i + 1]):  # Dart: $name stops at the first non-identifier char
                i += 1
        else:
            out.append(c)
            i += 1
    return ''.join(out), i + len(end)


def dart_literals(text: str) -> set[str]:
    """Every string a Dart source spells out, placeholders normalised (norm()).

    Adjacent literals concatenate; `$x` / `${...}` interpolations become
    numbered placeholders; comments are skipped."""
    found: set[str] = set()
    run: list[str] = []

    def flush() -> None:
        nonlocal run
        if run:
            found.add(norm(''.join(run)))
        run = []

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
            nested: list[str] = []
            value, i = _read_literal(text, i, nested)
            found.update(nested)
            run.append(value)
        else:
            flush()
            i += 1
    flush()
    return found


def json_strings(text: str) -> set[str]:
    """Every string value in a JSON document, placeholders normalised."""
    found: set[str] = set()
    stack: list[object] = [json.loads(text)]
    while stack:
        value = stack.pop()
        if isinstance(value, str):
            found.add(norm(value))
        elif isinstance(value, dict):
            stack.extend(value.values())
        elif isinstance(value, list):
            stack.extend(value)
    return found


class Corpus:
    """Texts a part of the repository spells out: whole strings (JSON values,
    Dart literals; placeholders normalised) plus the raw text of other files."""

    def __init__(self, strings: set[str] | None = None, blob: str = '') -> None:
        self.strings = strings if strings is not None else set()
        self.blob = blob

    def has(self, text: str) -> bool:
        return norm(text) in self.strings or (bool(text) and text in self.blob)


# Run-time sources: what the app can look a pair up from. Everything else
# tracked in git (tests, docs, tooling, native projects) is the "broad" rest.
_RUNTIME_RE = re.compile(r'^(lib|assets|content|packages/[^/]+/(lib|assets))/')
_CATALOG_RE = re.compile(r'^assets/l10n/')
_MAX_BYTES = 30_000_000


def build_corpora(root: Path, files: list[str], skip: set[str]) -> tuple[Corpus, Corpus]:
    """(run-time corpus, everything-else corpus) over the given repo-relative
    files. The id table, the generated locale catalogs and `skip` are never a
    source: they spell out every pair and would make every pair look used."""
    runtime, broad = Corpus(), Corpus()
    blobs: tuple[list[str], list[str]] = ([], [])
    new_courses = new_course_folders()
    for rel in files:
        path = root / rel
        # A registered new course reads its own catalog: nothing in its folder
        # may change where a text of the shared catalogs lives.
        if new_courses and rel.startswith(new_courses):
            continue
        if rel in skip or _CATALOG_RE.match(rel) or not path.is_file() or path.stat().st_size > _MAX_BYTES:
            continue
        try:
            body = path.read_text('utf-8')
        except UnicodeDecodeError:
            continue  # binary
        side = 0 if _RUNTIME_RE.match(rel) else 1
        target = (runtime, broad)[side]
        if rel.endswith('.dart'):
            target.strings |= dart_literals(body)
        elif rel.endswith('.json'):
            try:
                target.strings |= json_strings(body)
            except ValueError:
                blobs[side].append(body)
        else:
            blobs[side].append(body)
    runtime.blob, broad.blob = '\n'.join(blobs[0]), '\n'.join(blobs[1])
    return runtime, broad


def _has_placeholder(pair: tuple[str, str]) -> bool:
    return any(_PLACEHOLDER.search(half) for half in pair)


def classify(pairs: dict[tuple[str, str], str], runtime: Corpus, broad: Corpus) -> dict[str, dict]:
    """Sort the table pairs nothing at run time can look up.

    The two halves may come from different sources (EN from a JSON catalog, TR
    from a Dart map: the pair is composed at run time), so each half is looked
    up on its own. Pairs whose halves both live at run time are not listed.
      A   neither half appears anywhere in the repository, no placeholder
      B   same, with placeholders (also searched normalised)
      C   both halves appear, but only outside run-time sources (tests, docs, tooling)
      D   one half lives at run time and a current pair (same live half, the
          other half live too) exists: {pair: (id, successor id)}
      D?  one half appears but no current pair proves it was just revised
    Only A (and, once approved, B and D) may be pruned; C and D? never."""
    out: dict[str, dict] = {k: {} for k in ('A', 'B', 'C', 'D', 'D?')}

    def anywhere(text: str) -> bool:
        return runtime.has(text) or broad.has(text)

    by_half = ({}, {})  # live pairs by their EN / TR half
    for pair, mid in pairs.items():
        if runtime.has(pair[0]) and runtime.has(pair[1]):
            by_half[0].setdefault(pair[0], (pair, mid))
            by_half[1].setdefault(pair[1], (pair, mid))
    for pair, mid in pairs.items():
        en, tr = pair
        if runtime.has(en) and runtime.has(tr):
            continue
        if not runtime.has(en) and not runtime.has(tr) and broad.has(en) and broad.has(tr):
            out['C'][pair] = mid
        elif not anywhere(en) and not anywhere(tr):
            out['B' if _has_placeholder(pair) else 'A'][pair] = mid
        else:
            heir = None
            if runtime.has(en):  # EN lives, TR was revised
                heir = by_half[0].get(en)
            elif runtime.has(tr):  # TR lives, EN was revised
                heir = by_half[1].get(tr)
            if heir and heir[0] != pair:
                out['D'][pair] = (mid, heir[1])
            else:
                out['D?'][pair] = mid
    return out


def prune_ids(classes: dict[str, dict], clusters: set[str]) -> set[str]:
    """Ids of the approved clusters (A, B, D). C and D? are never prunable."""
    bad = clusters - {'A', 'B', 'D'}
    if bad:
        raise ValueError(f'clusters that cannot be pruned: {sorted(bad)}')
    drop: set[str] = set()
    for key in clusters:
        for value in classes[key].values():
            drop.add(value[0] if isinstance(value, tuple) else value)
    return drop


ID_RE = re.compile(r'^[0-9a-f]{16}$')


def load_ids_file(path: Path) -> list[str]:
    """--ids-file: a JSON array of message ids (16 lowercase hex digits each).
    Unreadable, not JSON, not an array, empty, a bad entry or a duplicate is an
    error: a slice that cannot be read exactly must not prune anything."""
    try:
        raw = path.read_text('utf-8')
    except (OSError, UnicodeDecodeError) as e:
        raise ValueError(f'ids-file: cannot read {path}: {e}') from e
    try:
        data = json.loads(raw)
    except ValueError as e:
        raise ValueError(f'ids-file is not valid JSON: {e}') from e
    if not isinstance(data, list):
        raise ValueError('ids-file must be a JSON array of ids')
    if not data:
        raise ValueError('ids-file is empty')
    bad = [x for x in data if not (isinstance(x, str) and ID_RE.match(x))]
    if bad:
        raise ValueError(f'ids-file entry {bad[0]!r} is not a 16-digit hex id')
    dup = sorted({x for x in data if data.count(x) > 1})
    if dup:
        raise ValueError(f'ids-file lists a duplicate id: {dup}')
    return data


def select_ids(classes: dict[str, dict], clusters: set[str], wanted: list[str]) -> set[str]:
    """The listed ids, which must ALL belong to the selected clusters (A, B, D).
    An id of C or D? (never pruned), of an unselected cluster, or of no orphan
    cluster at all is an error: nothing is dropped on a partial match."""
    allowed = prune_ids(classes, clusters)  # also refuses C and D? as a cluster
    owner: dict[str, str] = {}
    for key, items in classes.items():
        for value in items.values():
            owner[value[0] if isinstance(value, tuple) else value] = key
    errors = []
    for mid in wanted:
        key = owner.get(mid)
        if key in ('C', 'D?'):
            errors.append(f'id {mid} is in cluster {key} (never pruned)')
        elif key is None:
            errors.append(f'unknown id {mid} (not an orphan listed by --dry-run)')
        elif mid not in allowed:
            errors.append(f'id {mid} is in cluster {key}, not in the selected clusters {sorted(clusters)}')
    if errors:
        raise ValueError('; '.join(errors))
    return set(wanted)


PLURAL_ID_RE = re.compile(r'^  "([0-9a-f]{16})": \{', re.M)


def prune_table(text: str, drop: set[str]) -> str:
    """The table without the dropped ids (placeholders follow the pairs).
    Plural sources are hand-reviewed: an id kept there is never dropped."""
    pairs, plural = parse(text)
    held = drop & set(PLURAL_ID_RE.findall(plural))
    if held:
        raise ValueError(f'plural-source ids cannot be pruned: {sorted(held)}')
    return render({p: m for p, m in pairs.items() if m not in drop}, plural)


def dump_catalog(data: dict) -> str:
    """The one writer for assets/l10n/<tag>.json (OST-272, KARAR H-48): one message
    per line, no indent and no spaces (indent=0, compact separators), a single final
    newline. The 14 catalogs ship inside the app, so every byte counts; whole-file
    single line is NOT used, so line-based diff and blame keep working. Key order
    and non-ASCII text are kept as they are."""
    return json.dumps(data, ensure_ascii=False, indent=0, separators=(',', ':')) + '\n'


def prune_catalog(text: str, drop: set[str]) -> str:
    """A locale catalog without the dropped ids, in the catalog layout (dump_catalog)."""
    data = json.loads(text)
    for mid in drop:
        data['messages'].pop(mid, None)
    return dump_catalog(data)


def prune_approved(text: str, drop: set[str]) -> str:
    """tools/l10n_promise_approved.v1.json without the dropped ids: the promise
    gate fails on an approved hash no catalog carries any more (dead hash)."""
    data = json.loads(text)
    for mid in drop:
        data['approved'].pop(mid, None)
    return json.dumps(data, ensure_ascii=False, indent=2) + '\n'


def dead_approved(text: str, catalog_ids: set[str]) -> set[str]:
    """Approved-list hashes that no locale catalog carries (the promise gate's
    "dead hash" check)."""
    return set(json.loads(text)['approved']) - catalog_ids


def check(text: str) -> list[str]:
    pairs, plural = parse(text)
    errors = [f'{mid}: id does not match sha256 of its pair'
              for (en, tr), mid in pairs.items() if message_id(en, tr) != mid]
    if len(set(pairs.values())) != len(pairs):
        errors.append('duplicate ids')
    if render(pairs, plural) != text:
        errors.append('regenerated table differs from the checked-in file')
    return errors


INVENTORY_HEADER = (
    '# Written by `python3 tool/build_message_ids.py --pin`; compared by --check.\n'
    '# <source file> <texts counted there>, then the ids no source file carries.\n'
    '# The empty lines keep two branches from meeting on neighbouring lines.\n')


def inventory(pairs: dict[tuple[str, str], str]) -> list[str]:
    """One entry per source file, then one per table text without a source file.
    Every table text is counted exactly once."""
    left = set(pairs.values())
    entries = []
    skipped = new_course_folders()
    paths = [p for root in SOURCE_ROOTS for p in (APP / root).rglob('*.json')
             if not p.relative_to(APP).as_posix().startswith(skipped or ('\0',))]
    for path in sorted(paths, key=lambda p: p.relative_to(APP).as_posix()):
        found = set(source_pairs(path).values())
        if found:
            entries.append(f'{path.relative_to(APP).as_posix()} {len(found & left)}')
            left -= found
    return entries + sorted(left)


def render_inventory(entries: list[str]) -> str:
    return INVENTORY_HEADER + ''.join(f'\n{e}\n' for e in entries)


def inventory_changes(entries: list[str], text: str) -> list[str]:
    """What the checked-in inventory `text` has and the sources do not, and the reverse."""
    had = {line for line in text.split('\n') if line and not line.startswith('#')}
    return ([f'- {e}' for e in sorted(had - set(entries))]
            + [f'+ {e}' for e in entries if e not in had])


def check_inventory(pairs: dict[tuple[str, str], str]) -> list[str]:
    text = INVENTORY.read_text('utf-8') if INVENTORY.is_file() else ''
    entries = inventory(pairs)
    if render_inventory(entries) == text:
        return []
    return ['texts came or went (- pinned, + now); if that is meant, run --pin:',
            *(inventory_changes(entries, text) or ['order or layout of the inventory'])]


_ABSENT = object()


def join_maps(bases: list[dict], ours: dict, theirs: dict) -> tuple[dict, list]:
    """Three-way join by key: (joined, keys both sides changed differently).
    Such a key keeps the value of ours, or the one of theirs when only they have it.
    With several merge bases a side counts as unchanged when it equals any one."""
    # Order: ours, and a new key of theirs behind the neighbour it has there,
    # so that a file git joins without a conflict comes out the same.
    behind: dict = {}
    neighbour = None
    for key in theirs:
        if key in ours:
            neighbour = key
        else:
            behind.setdefault(neighbour, []).append(key)
    order = behind.get(None, []) + [k for key in ours for k in (key, *behind.get(key, []))]
    out, clash = {}, []
    for key in order:
        a, b = ours.get(key, _ABSENT), theirs.get(key, _ABSENT)
        old = [base.get(key, _ABSENT) for base in bases]
        a_same, b_same = a in old, b in old
        if a != b and a_same == b_same:
            clash.append(key)
            value = b if a is _ABSENT else a
        else:
            value = b if a_same else a
        if value is not _ABSENT:
            out[key] = value
    return out, clash


def _git(*args: str) -> str:
    return subprocess.run(['git', '-C', str(APP), *args], check=True,
                          capture_output=True, text=True, encoding='utf-8').stdout


def join() -> int:
    """During `git merge`: write the id table and the catalogs with the texts of
    both sides, from the commits (conflict marks in the files do not matter).

    The table decides which texts there are. A translation is joined per
    language, not per file: a text may move between the main file and a course
    file. What the sides changed differently is written as OURS (a text only one
    side still has is kept) and listed; the exit code is 1 until a person decided."""
    ours, theirs = 'HEAD', 'MERGE_HEAD'
    if subprocess.run(['git', '-C', str(APP), 'rev-parse', '-q', '--verify', theirs],
                      capture_output=True).returncode:
        print('--join: no merge is open here', file=sys.stderr)
        return 1
    refs = [*_git('merge-base', '--all', ours, theirs).split(), ours, theirs]
    table = TABLE.relative_to(APP).as_posix()
    tables = {ref: parse(_git('show', f'{ref}:{table}')) for ref in refs}
    files = {ref: {name: json.loads(_git('show', f'{ref}:{name}'))
                   for name in _git('ls-tree', '-r', '--name-only', ref, '--', 'assets/l10n').split()}
             for ref in refs}
    open_points: list[str] = []

    def three_way(label: str, read, where=lambda key: '') -> dict:
        joined, clash = join_maps([read(b) for b in refs[:-2]], read(ours), read(theirs))
        for key in clash:
            a, b = (json.dumps(read(ref).get(key), ensure_ascii=False) for ref in (ours, theirs))
            kept = 'ours' if key in read(ours) else 'theirs'
            open_points.append(f'{label} {key}{where(key)}, written: {kept}\n  ours:   {a}\n  theirs: {b}')
        return joined

    pairs = three_way(table, lambda ref: tables[ref][0])
    plural = three_way(table, lambda ref: {'plural sources': tables[ref][1]})['plural sources']
    ids = set(pairs.values())

    def language(name: str) -> str:
        return Path(name).name.split('.')[0]

    out: dict[str, dict] = {}
    names = sorted({*files[ours], *files[theirs]})
    for tag in sorted({language(n) for n in names}):
        own = [n for n in names if language(n) == tag]
        # Main file first, then the course files, as split_l10n_courses.union() reads them.
        own.sort(key=lambda n: Path(n).name.count('.'))
        texts: dict[str, dict] = {}
        for ref in refs:
            texts[ref] = {}
            for name in own:
                for mid, text in files[ref].get(name, {'messages': {}})['messages'].items():
                    if ref in (ours, theirs) and mid in ids and texts[ref].get(mid, text) != text:
                        open_points.append(f'{tag} {mid} has two texts in {ref}\n  '
                                           f'{json.dumps([texts[ref][mid], text], ensure_ascii=False)}')
                    texts[ref][mid] = text
        # A text the table keeps is there when either side has it: only changes can clash.
        both = {mid for mid in ids if mid in texts[ours] and mid in texts[theirs]}
        value = three_way(tag, lambda ref: {m: t for m, t in texts[ref].items() if m in both},
                          where=lambda mid: ' in ' + ', '.join(
                              Path(n).name for n in own
                              if any(mid in files[ref].get(n, {'messages': {}})['messages'] for ref in (ours, theirs))))
        value.update({m: t for ref in (ours, theirs) for m, t in texts[ref].items()
                      if m in ids and m not in both})
        open_points.extend(f'{tag} {mid} has no text on either side' for mid in sorted(ids - value.keys()))
        placed: set[str] = set()
        for name in own:
            places = {ref: dict.fromkeys(files[ref].get(name, {'messages': {}})['messages'], True) for ref in refs}
            keys, _ = join_maps([places[b] for b in refs[:-2]], places[ours], places[theirs])
            fields = three_way(name, lambda ref: {k: v for k, v in files[ref].get(name, {}).items() if k != 'messages'})
            out[name] = {**fields, 'messages': {m: value[m] for m in keys if m in value}}
            placed |= keys.keys()
        out[own[0]]['messages'].update({m: t for m, t in value.items() if m not in placed})
    TABLE.write_text(render(pairs, plural), 'utf-8')
    for name, data in out.items():
        if data['messages'] or name in files[ours].keys() & files[theirs].keys():
            (APP / name).write_text(dump_catalog(data), 'utf-8')
    print(f'{len(pairs)} texts in the table; next: solve the other files, then '
          'tool/split_l10n_courses.py, --pin, --check')
    gone = {**tables[ours][0], **tables[theirs][0]}.items() - pairs.items()
    if gone:
        # The inventory cannot show these: the side that removed them pinned that already.
        print(f'{len(gone)} texts are out because one side removed them; does the other side use one newly?',
              *(f'  {mid} {json.dumps(pair, ensure_ascii=False)}' for pair, mid in sorted(gone, key=lambda g: g[1])),
              sep='\n')
    if open_points:
        print(f'{len(open_points)} open: decide each one in every file it names, and do not '
              'run --join again after that:', *open_points, sep='\n', file=sys.stderr)
    return 1 if open_points else 0


def pending(pairs: dict[tuple[str, str], str], new: dict[tuple[str, str], str]) -> dict:
    """New ids, and for each locale catalog the ids it still lacks."""
    known = set(pairs.values())
    add = {mid: {'en': en, 'tr': tr} for (en, tr), mid in sorted(new.items(), key=lambda kv: kv[1])
           if mid not in known}
    wanted = {mid for mid in new.values()}
    missing = {}
    for catalog in sorted(L10N.glob('*.json')):
        locale = catalog.stem
        if '.' in locale:  # YENİ-13: <tag>.<course>.json is not a language
            continue
        if locale in ('en', 'tr'):
            continue
        have = dict(json.loads(catalog.read_text('utf-8'))['messages'])
        # YENİ-13: lesson text lives in assets/l10n/<tag>.<course>.json
        for course_file in sorted(L10N.glob(f'{locale}.*.json')):
            have.update(json.loads(course_file.read_text('utf-8'))['messages'])
        missing[locale] = sorted(wanted - have.keys())
    return {'newIds': add, 'missingTranslations': missing}


def _tracked_files() -> list[str]:
    out = subprocess.run(['git', '-C', str(APP), 'ls-files', '-z'], check=True,
                         capture_output=True, text=True).stdout
    return [f for f in out.split('\0') if f]


def prune(text: str, clusters: set[str], dry_run: bool, ids_file: Path | None = None) -> int:
    """List (--dry-run) or remove (--clusters) table pairs nothing can look up.
    With `ids_file` only its ids are removed (OST-279): all must belong to the
    selected clusters, checked before anything is written."""
    wanted = load_ids_file(ids_file) if ids_file is not None else None
    pairs, _ = parse(text)
    runtime, broad = build_corpora(APP, _tracked_files(), skip={TABLE.relative_to(APP).as_posix()})
    classes = classify(pairs, runtime, broad)
    drop = prune_ids(classes, clusters) if wanted is None else select_ids(classes, clusters, wanted)
    catalogs = sorted(L10N.glob('*.json'))
    report: dict = {
        'tableBefore': len(pairs),
        'clusterCounts': {k: len(v) for k, v in classes.items()},
        'selectedClusters': sorted(clusters),
        'wouldRemove': len(drop),
        'tableAfter': len(pairs) - len(drop),
        'dryRun': dry_run,
        'catalogKeysRemoved': {
            c.stem: len(drop & json.loads(c.read_text('utf-8'))['messages'].keys())
            for c in catalogs},
        'clusters': {
            key: [{'id': v[0] if isinstance(v, tuple) else v, 'en': en, 'tr': tr,
                   **({'currentPairId': v[1]} if isinstance(v, tuple) else {})}
                  for (en, tr), v in sorted(items.items(),
                                            key=lambda kv: kv[1][0] if isinstance(kv[1], tuple) else kv[1])]
            for key, items in classes.items()},
    }
    json.dump(report, sys.stdout, ensure_ascii=False, indent=2)
    sys.stdout.write('\n')
    if dry_run:
        return 0
    approved_text = APPROVED.read_text('utf-8')
    kept: set[str] = set()
    for c in catalogs:
        kept |= json.loads(c.read_text('utf-8'))['messages'].keys()
    dead = dead_approved(approved_text, kept - drop)
    if drop:
        new_catalogs = {c: prune_catalog(c.read_text('utf-8'), drop) for c in catalogs}
        TABLE.write_text(prune_table(text, drop), 'utf-8')
        for c, body in new_catalogs.items():
            c.write_text(body, 'utf-8')
    if dead:
        APPROVED.write_text(prune_approved(approved_text, dead), 'utf-8')
        print(f'approved-list entries removed (dead hashes): {len(dead)}', file=sys.stderr)
    return 0


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser()
    mode = ap.add_mutually_exclusive_group(required=True)
    mode.add_argument('--check', action='store_true')
    mode.add_argument('--pin', action='store_true')
    mode.add_argument('--join', action='store_true')
    mode.add_argument('--pending', type=Path)
    mode.add_argument('--add', type=Path)
    mode.add_argument('--prune', action='store_true')
    ap.add_argument('--clusters', default='',
                    help='--prune: comma list of the approved clusters to remove (A,B,D)')
    ap.add_argument('--dry-run', action='store_true',
                    help='--prune: list every cluster, change nothing')
    ap.add_argument('--ids-file', type=Path,
                    help='--prune: JSON array of ids; only those are removed, and all must '
                         'belong to the --clusters named (a slice of an approved cluster)')
    args = ap.parse_args(argv)
    if args.join:
        return join()
    text = TABLE.read_text('utf-8')
    if args.ids_file is not None and not args.prune:
        ap.error('--ids-file only works with --prune')
    if args.prune:
        clusters = {c for c in args.clusters.split(',') if c}
        if args.ids_file is not None and not clusters:
            ap.error('--ids-file needs --clusters: the clusters its ids must belong to')
        if not args.dry_run and not clusters:
            ap.error('--prune removes nothing unless --clusters names what to remove (or use --dry-run)')
        try:
            return prune(text, clusters, args.dry_run, args.ids_file)
        except ValueError as e:
            ap.error(str(e))
    if args.check:
        errors = check(text) + check_inventory(parse(text)[0])
        for e in errors:
            print(e, file=sys.stderr)
        return 1 if errors else 0
    pairs, plural = parse(text)
    if args.pin:
        entries = inventory(pairs)
        old = INVENTORY.read_text('utf-8') if INVENTORY.is_file() else ''
        print(*inventory_changes(entries, old), f'{len(pairs)} texts', sep='\n')
        INVENTORY.write_text(render_inventory(entries), 'utf-8')
        return 0
    new = source_pairs(APP / (args.pending or args.add), skip=new_course_folders())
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
