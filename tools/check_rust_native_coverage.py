#!/usr/bin/env python3
"""Line coverage floor for the production Rust crate `ostinato_native` (YENİ-45).

    cd rust
    cargo llvm-cov clean --locked --workspace   # `--no-report` keeps old profiles; they would add hits
    cargo llvm-cov --locked --workspace --no-report
    cargo llvm-cov report --no-default-ignore-filename-regex --lcov --output-path target/native.lcov
    python3 ../tools/check_rust_native_coverage.py target/native.lcov
    python3 tools/check_rust_native_coverage.py --selftest

The parity tests compile `rust/src/**` through `#[path]`. cargo-llvm-cov reports that copy as
`parity/tests/../../src/x.rs` and hides it by default because the path contains `tests/`, so its own
table shows the DSP files at 0 %. This script folds both copies onto the real file and adds the hits.
Not counted: `frb_generated.rs` (generated) and the inline test module that ends a file. `api` and `srs`,
the modules the app uses, have their own higher floor. The self-test also reads `checks.yml`: the CI job must
run these commands in this order, and nothing may skip or soften them.
Fail-closed (exit 2): no lcov, no counted line in `api` or in `srs`, a source file with functions but no counted
line, or test code in another form. Known limit: a file that holds only `fn` signatures (a trait without bodies)
has no counted line either and is refused; put the trait next to code.
Exit: 0 ok, 1 below the floor, 2 not measurable.
"""
import os
import re
import sys
import tempfile
from pathlib import Path

FLOOR = 95.0
BRIDGE_FLOOR = 98.0
BRIDGE = ("api", "srs")
TEST_CFG = re.compile(r"\bcfg(_attr)?\(.*\btest\b")
OTHER_TEST_FORM = re.compile(r"^\s*#!?\[\s*(cfg(_attr)?\s*\(\s*$|cfg(_attr)?\s*$|(\w+\s*::\s*)*test\b|$)")
GENERATED = "src/frb_generated.rs"
ROOT = Path(__file__).resolve().parent.parent
RUST = ROOT / "rust"
WORKFLOW = ".github/workflows/checks.yml"
CI_COMMANDS = [
    "cargo llvm-cov clean --locked --workspace",
    "cargo llvm-cov --locked --workspace --no-report",
    "cargo llvm-cov report -p ostinato_parity --summary-only --fail-under-lines 90",
    "cargo llvm-cov report --no-default-ignore-filename-regex --lcov --output-path target/native.lcov",
    "python3 ../tools/check_rust_native_coverage.py target/native.lcov",
]


def read_lcov(text, rust):
    hits, name = {}, None
    for row in text.splitlines():
        if row.startswith("SF:"):
            name = Path(os.path.relpath(os.path.normpath(row[3:]), rust)).as_posix()
        elif row.startswith("DA:") and name and name.startswith("src/") and name != GENERATED:
            line, count = row[3:].split(",")[:2]
            per = hits.setdefault(name, {})
            per[int(line)] = per.get(int(line), 0) + int(count)
    return hits


def test_module_start(source):
    """1-based first line of the inline test module, past the end if there is none, None if the form is unknown.

    The only accepted form: `#[cfg(test)]`, attributes (rustfmt may wrap them) and comments, `mod x {`, and the
    closing brace as the last code line. Anything else that names `test` in a `cfg`, a `cfg` wrapped over several
    lines or a `#[test]` outside that module could hide or add lines, so it is not measured.
    """
    for i, row in enumerate(source):
        if OTHER_TEST_FORM.match(row):
            return None
        if not TEST_CFG.search(row) or row.lstrip().startswith("//"):
            continue
        j = i + 1
        while j < len(source) and source[j].startswith(("#[", "//")):
            if source[j].startswith("#[") and not re.search(r"\]\s*(//.*)?$", source[j]):
                while j < len(source) and not re.fullmatch(r"\)\]\s*(//.*)?", source[j]):
                    j += 1
            j += 1
        if row != "#[cfg(test)]" or j >= len(source) or not re.fullmatch(r"mod \w+ \{", source[j]):
            return None
        end = next((k for k in range(j, len(source)) if source[k] == "}"), None)
        if end is None or any(s.strip() for s in source[end + 1:]):
            return None
        return i + 1
    return len(source) + 1


def evaluate(text, rust):
    rust = Path(os.path.realpath(rust))
    hits = read_lcov(text, rust)
    counts = {"all": [0, 0], "bridge": [0, 0]}
    bridge_seen = set()
    for path in sorted((rust / "src").rglob("*.rs")):
        name = path.relative_to(rust).as_posix()
        source = path.read_text("utf-8").split("\n")
        if name == GENERATED:
            continue
        cut = test_module_start(source)
        if cut is None:
            return 2, [f"{name}: test code must be one inline module at the end of the file"]
        keep = {n: c for n, c in hits.get(name, {}).items() if n < cut}
        if not keep:
            if any("fn " in s and not s.lstrip().startswith("//") for s in source):
                return 2, [f"{name}: has functions but no counted line, not measurable"]
            continue
        module = name.removeprefix("src/").removesuffix(".rs").split("/")[0]
        if module in BRIDGE:
            bridge_seen.add(module)
        for key in ("all", "bridge") if module in BRIDGE else ("all",):
            counts[key][0] += sum(c > 0 for c in keep.values())
            counts[key][1] += len(keep)
    missing = [m for m in BRIDGE if m not in bridge_seen]
    if missing:
        return 2, [f"no counted line in {', '.join(missing)}: moved modules must be named in BRIDGE"]
    code, out = 0, []
    for key, floor in (("all", FLOOR), ("bridge", BRIDGE_FLOOR)):
        covered, total = counts[key]
        rate = 100 * covered / total
        if rate < floor:
            code = 1
        word = "ok" if rate >= floor else "BELOW THE FLOOR"
        out.append(f"ostinato_native ({key}) lines {covered}/{total} = {rate:.2f}% (floor {floor}) {word}")
    return code, out


def workflow_problems(text):
    """The job `rust-r0-cov` runs exactly CI_COMMANDS, in order, and no key or shell trick skips or softens them."""
    job = re.search(r"^  rust-r0-cov:\n(.*?)(?=^  [A-Za-z0-9_-]+:\n|\Z)", text, re.M | re.S)
    if not job:
        return ["no job rust-r0-cov"]
    code = "\n".join(s for s in job.group(1).split("\n") if not s.lstrip().startswith("#"))
    head, *steps = re.split(r"(?m)^(?=      - )", code)
    measuring = [s for s in steps if re.search(r"cargo llvm-cov|check_rust_native_coverage", s)]
    out = []
    if re.search(r"""(?m)^["']?defaults["']?\s*:""", text):
        out.append("workflow-wide `defaults` (could drop `bash -e`)")
    if re.search(r"LLVM_COV|LLVM_PROFDATA|CARGO_LLVM", text) or "GITHUB_ENV" in code:
        out.append("an environment variable that cargo-llvm-cov reads, or GITHUB_ENV in the job")
    for block in (head, *measuring):
        if re.search(r"""(?m)^\s*(- )?["']?(if|continue-on-error|shell|defaults|env)["']?\s*:""", block):
            out.append("`if`, `continue-on-error`, `shell`, `defaults` or `env` on the job or on a measuring step")
    commands = []
    for block in measuring:
        _, _, body = block.partition("run: |\n")
        commands += [s.strip() for s in body.split("\n") if s.strip()]
    if [s for s in commands if s != "rustup component add llvm-tools-preview"] != CI_COMMANDS:
        out.append("the commands of the measuring steps differ from CI_COMMANDS")
    return out


def workflow_selftest():
    text = (ROOT / WORKFLOW).read_text("utf-8")
    problems = workflow_problems(text)
    if problems:
        return [f"{WORKFLOW} rust-r0-cov: {p}" for p in problems]
    last, name = "          " + CI_COMMANDS[-1], "      - name: Rust kapsaması (üretim"
    for label, old, new in (
        ("commented command", last, last.replace("python3", "# python3")),
        ("swallowed exit code", last, last + " || echo x"),
        ("early exit", last, "          exit 0\n" + last),
        ("skipped step", name, name.replace("- name", "- if: github.event_name == 'push'\n        name")),
        ("skipped job", "  rust-r0-cov:\n", "  rust-r0-cov:\n    if: github.event_name == 'push'\n"),
        ("lower parity floor", "--fail-under-lines 90", "--fail-under-lines 9"),
        ("step environment", name, name.replace("- name", "- env:\n          A: b\n        name")),
        ("job environment file", last, '          echo "A=b" >> "$GITHUB_ENV"\n' + last),
        ("workflow-wide shell", "\njobs:\n", "\ndefaults:\n  run:\n    shell: bash {0}\njobs:\n"),
        ("coverage flags", "\njobs:\n", "\nenv:\n  LLVM_COV_FLAGS: x\njobs:\n"),
        ("old profiles kept", "          " + CI_COMMANDS[0] + "\n", ""),
    ):
        if text.count(old) != 1 or not workflow_problems(text.replace(old, new)):
            return [f"workflow change not refused: {label}"]
    return []


def selftest():
    problems = workflow_selftest()
    if problems:
        print("selftest FAILED: " + "; ".join(problems))
        return 1
    if (FLOOR, BRIDGE_FLOOR, BRIDGE) != (95.0, 98.0, ("api", "srs")):
        print("selftest FAILED: the floors or their modules changed; a floor never goes down, raise it here too")
        return 1
    code = "".join(f"{n}\n" for n in range(100))  # 100 countable lines
    tests = "#[cfg(test)]\nmod t {\n}\n"
    with tempfile.TemporaryDirectory() as tmp:
        rust = Path(os.path.realpath(tmp))
        files = {"src/api/a.rs": code + tests, "src/srs.rs": code, "src/dsp/d.rs": code * 8,
                 "src/frb_generated.rs": "fn g() {}\n", "src/mod.rs": "// fn only in a comment\npub mod x;\n"}
        for name, source in files.items():
            (rust / name).parent.mkdir(parents=True, exist_ok=True)
            (rust / name).write_text(source, "utf-8")

        def lcov(api=0, srs=0, dsp=0, copied=True):
            """An lcov with this many missed lines per file; the hits of dsp come from the parity copy."""
            rows = []
            for name, total, missed in (("src/api/a.rs", 100, api), ("src/srs.rs", 100, srs), ("src/dsp/d.rs", 800, dsp)):
                direct = name != "src/dsp/d.rs"
                for path, hit in ((name, direct), (f"parity/tests/../../{name}", copied and not direct)):
                    rows.append(f"SF:{rust}/{path}")
                    rows += [f"DA:{n},{int(hit and n > missed)}" for n in range(1, total + 1)]
            rows += [f"SF:{rust}/src/api/a.rs", "DA:101,0", "DA:102,0"]  # inside the test module
            rows += [f"SF:{rust}/src/frb_generated.rs"] + [f"DA:{n},0" for n in range(1, 900)]
            return "\n".join(rows) + "\n"

        for label, text, want in (
            ("everything covered; test module and generated file not counted", lcov(), 0),
            ("exactly on the floor of all code (950/1000)", lcov(dsp=50), 0),
            ("one line below the floor of all code", lcov(dsp=51), 1),
            ("exactly on the bridge floor (196/200)", lcov(api=2, srs=2), 0),
            ("one line below the bridge floor, api", lcov(api=5), 1),
            ("one line below the bridge floor, srs", lcov(srs=5), 1),
            ("without the parity copy", lcov(copied=False), 1),
            ("empty lcov", "", 2),
        ):
            got = evaluate(text, rust)[0]
            if got != want:
                print(f"selftest FAILED: {label}: exit {got}, expected {want}")
                return 1

        extra = rust / "src/b.rs"
        extra.write_text("fn b() {}\n", "utf-8")
        if evaluate(lcov(), rust)[0] != 2:
            print("selftest FAILED: a source file missing from the lcov must be exit 2")
            return 1
        extra.unlink()
        (rust / "src/srs.rs").rename(rust / "src/review.rs")
        if evaluate(lcov().replace("src/srs.rs", "src/review.rs"), rust)[0] != 2:
            print("selftest FAILED: a moved bridge module must be exit 2")
            return 1
        (rust / "src/review.rs").rename(rust / "src/srs.rs")

        api = rust / "src/api/a.rs"
        for label, test_code, want in (
            ("wrapped attribute and comment", "#[cfg(test)]\n/// Why.\n#[allow(\n    clippy::panic,\n    clippy::x\n)]\nmod t {\n}\n", 0),
            ("comments after attributes", "#[cfg(test)]\n#[allow(x)] // a\n#[allow(\n    y\n)] // b\nmod t {\n}\n", 0),
            ("test cfg on something else", "#[cfg(test)]\nuse x;\nfn a() {\n}\n", 2),
            ("module in its own file", "fn a() {\n}\n#[cfg(test)]\nmod t;\n", 2),
            ("code after the module", "#[cfg(test)]\nmod t {\n}\nfn a() {\n}\n", 2),
            ("one-line module", "fn a() {\n}\n#[cfg(test)] mod t {}\n", 2),
            ("other cfg", "fn a() {\n}\n#[cfg(all(test, unix))]\nmod t {\n}\n", 2),
            ("wrapped cfg", "#[cfg(\n    test\n)]\nmod t {\n}\n", 2),
            ("test outside a module", "#[test]\nfn a() {\n}\n", 2),
            ("attribute that never closes", "#[cfg(test)]\n#[allow(\nmod t {\n}\n", 2),
        ):
            api.write_text(code + test_code, "utf-8")
            if evaluate(lcov(), rust)[0] != want:
                print(f"selftest FAILED: test code form: {label}: expected exit {want}")
                return 1
    print("selftest ok")
    return 0


def main(argv):
    if argv[1:] == ["--selftest"]:
        return selftest()
    if len(argv) != 2 or not Path(argv[1]).is_file():
        print("usage: check_rust_native_coverage.py <lcov> | --selftest")
        return 2
    code, out = evaluate(Path(argv[1]).read_text("utf-8"), RUST)
    print("\n".join(out))
    return code


if __name__ == "__main__":
    sys.exit(main(sys.argv))
