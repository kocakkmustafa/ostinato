"""O2-090: two accounts and two phones against a real Motion server.

run.py local --core <motion-core checkout> [--core-ref origin/main]
    Core at that ref on the disposable local stack (core docs/80): starts it,
    makes up the accounts, runs the test once with each fault that it must
    notice, then as it is, looks for the deleted accounts in every table, and
    stops the stack.
run.py trial --core <motion-core checkout> [--core-ref ...]
    The same against the trial project (core docs/93), one test at a time.
    Needs the MOTION_TRIAL_* variables of that guide, and
    MOTION_TRIAL_PUBLISHABLE_KEY. The kit refuses every other project.
    It switches the service of the progress on and at the end off, and removes
    ALL made-up accounts of the kit: not while another row uses them.

No key is printed. Exit code 0: everything passed.
"""
from __future__ import annotations

import argparse
import fcntl
import io
import json
import os
import re
import shutil
import signal
import subprocess
import sys
import tarfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
APP = HERE.parents[1]
WORK = APP / "build" / "two_phones"
TEST = "tools/two_phones/two_phones_test.dart"
SWITCH = "MOTION_OSTINATO_PROGRESS_MODE"
PASSWORD = "made-up-for-the-local-run"
COPY = "the copy is equal on both phones and names all that is stored"
RESET = "after a reset nothing comes back"
DELETED = "after the account is deleted nothing comes back"
MAIN = [COPY, RESET, "a push that arrives after a reset does not undo it",
        DELETED, "one account never sees the records of the other"]
# fault -> (the test that must notice it, what it must say)
FAULTS = {
    "reset-not-sent": (RESET, "the account still holds"),
    "account-deletion-not-sent": (DELETED, "the deleted account still takes progress"),
}
TESTS = len(MAIN) + 1 + 2 * (8 + 4)  # the cut story as it is, and with each cut
LOAD = 2 * TESTS


class Red(Exception):
    pass


def unpack(core: Path, ref: str) -> None:
    """Core's tree at [ref]. Below the home folder: the stack's functions are
    mounted from here, and colima only shows that folder."""
    target = WORK / "core"
    shutil.rmtree(target, ignore_errors=True)
    target.mkdir(parents=True)
    data = subprocess.run(["git", "-C", str(core), "archive", ref, "supabase", "tools"],
                          check=True, capture_output=True).stdout
    with tarfile.open(fileobj=io.BytesIO(data)) as tar:
        tar.extractall(target, filter="data")


def flutter(server: dict, name: str | None) -> subprocess.CompletedProcess:
    config = WORK / "server.json"
    env = {k: v for k, v in os.environ.items() if not k.startswith("MOTION_")}
    env["TWO_PHONES_SERVER"] = str(config)
    try:
        with open(os.open(config, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600), "w", encoding="utf-8") as out:
            json.dump(server, out)
        return subprocess.run(
            ["flutter", "test", "--no-pub", "-j", "1", "--timeout", "180s", "-r", "expanded",
             *(["--plain-name", name] if name else []), TEST],
            cwd=APP, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    finally:
        config.unlink(missing_ok=True)


def expect_green(server: dict, name: str | None, title: str, log) -> None:
    done = flutter(server, name)
    log.write(f"== {title}\n{done.stdout}\n")
    count = re.findall(r"\+(\d+): All tests passed!", done.stdout)
    good = done.returncode == 0 and count[-1:] == [str(1 if name else TESTS)]
    print(f"{'PASS' if good else 'FAIL'}  {title}: {count[-1] if count else 'not all'} passed", flush=True)
    if not good:
        raise Red(done.stdout[-6000:])


def expect_red(server: dict, fault: str, log) -> None:
    name, says = FAULTS[fault]
    done = flutter({**server, "fault": fault}, name)
    log.write(f"== fault {fault}\n{done.stdout}\n")
    noticed = done.returncode != 0 and "Some tests failed" in done.stdout and says in done.stdout
    print(f"{'PASS' if noticed else 'FAIL'}  the fault '{fault}' is noticed by: {name}", flush=True)
    if not noticed:
        raise Red(done.stdout[-6000:])


# In every table of ours and of the sign-in, one SELECT.
LEFT = """select n.nspname || '.' || c.relname as place
from pg_class c join pg_namespace n on n.oid = c.relnamespace
where c.relkind = 'r' and n.nspname in ('public', 'auth')
  and (xpath('/row/n/text()', query_to_xml(format(
    'select count(*) as n from %I.%I t where t::text ~ {ids}', n.nspname, c.relname),
    false, true, '')))[1]::text <> '0' order by 1"""


def left_query(ids: list[str]) -> str:
    if not ids or not all(re.fullmatch(r"[0-9a-f-]{36}", x) for x in ids):
        raise Red("no deleted account was named")
    return LEFT.format(ids="''" + "|".join(ids) + "''")


def expect_found(places: list[str]) -> None:
    """The search itself finds an account that is there."""
    if "auth.users" not in places:
        raise Red("the search finds nothing at all")


def expect_gone(places: list[str]) -> None:
    # The provider's sign-in log is not ours; it holds events, no progress.
    places = [p for p in places if p != "auth.audit_log_entries"]
    print(f"{'FAIL' if places else 'PASS'}  a deleted account is in no table {places or ''}", flush=True)
    if places:
        raise Red(f"left behind in {places}")


def local(core: Path, log) -> None:
    config = core / "supabase/config.toml"
    text = config.read_text(encoding="utf-8")
    # This run signs in more often than a person may.
    text, n = re.subn(r"(?m)^(sign_in_sign_ups|token_refresh|token_verifications) = \d+", r"\1 = 3000", text)
    if n != 3:
        raise Red("the sign-in limits were not found in config.toml")
    config.write_text(text, encoding="utf-8")
    (core / "supabase/functions/.env").write_text(f"{SWITCH}=on\n", encoding="utf-8")
    sys.path.insert(0, str(core / "tools/trial_project"))
    import local_run
    import people

    local_run.LOCK.mkdir()  # one stack at a time; an error when it is taken
    pid = local_run.LOCK / "pid"
    started = False
    try:
        pid.write_text(str(os.getpid()))
        env = {**local_run.CLEAN, "DOCKER_HOST": local_run.DOCKER}
        if subprocess.run(["supabase", "status"], cwd=core, env=env, capture_output=True).returncode == 0:
            raise Red("a local stack is already running")
        started = True
        local_run.suite("up")
        local_run.suite("reset")
        db = local_run.Local()
        accounts = [{"id": people.account_id("O2-102", n), "email": f"o2-102-load-{n:04d}@{people.DOMAIN}"}
                    for n in range(1, LOAD + 1)]
        deleted = WORK / "deleted.txt"

        def fresh() -> dict:
            db.psql("delete from auth.users; delete from public.motion_deleted_account_receipts;")
            db.psql(f"begin;{people.seed(['O2-102'], PASSWORD, LOAD)};commit;")
            deleted.write_text("")
            return {"url": local_run.API, "publishableKey": db.anon, "password": PASSWORD,
                    "people": accounts, "deletedFile": str(deleted)}

        def search(ids: list[str]) -> list[str]:
            return db.psql(left_query(ids) + ";").split()

        # One red step does not hide the next one; the run is red at its end.
        red = []

        def step(check) -> None:
            try:
                check()
            except Red as error:
                red.append(str(error))

        for fault in FAULTS:
            step(lambda: expect_red(fresh(), fault, log))
        step(lambda: expect_green(fresh(), None, "two accounts, two phones", log))
        step(lambda: expect_found(search([accounts[0]["id"]])))
        step(lambda: expect_gone(search(deleted.read_text().split())))
        if red:
            raise Red("\n----\n".join(red))
    finally:
        try:
            if started:
                local_run.suite("down")
        finally:
            pid.unlink(missing_ok=True)
            local_run.LOCK.rmdir()


def trial(core: Path, log) -> None:
    sys.path.insert(0, str(core / "tools/trial_project"))
    import people
    import target

    env = dict(os.environ)
    api = target.Api.from_environment(env)  # refuses the live project
    api.prove_target()
    key, password = env.get("MOTION_TRIAL_PUBLISHABLE_KEY", ""), env.get(people.PASSWORD_ENV, "")
    if not key.startswith("sb_publishable_"):
        raise Red("MOTION_TRIAL_PUBLISHABLE_KEY is missing or not a publishable key")
    accounts = [{"id": people.account_id("O2-090", n), "email": f"o2-090-{name}@{people.DOMAIN}"}
                for n, (name, _) in enumerate(people.GROUPS["O2-090"], 1)]
    deleted = WORK / "deleted.txt"

    def kit(*args: str) -> None:
        subprocess.run([sys.executable, "-B", str(core / "tools/trial_project/trial_project.py"), *args],
                       env=env, check=True)

    def search(ids: list[str]) -> list[str]:
        return [row["place"] for row in api.rows(left_query(ids))]

    try:
        kit("setting", SWITCH, "on")
        for name in MAIN:
            kit("unseed")
            kit("seed", "O2-090")
            deleted.write_text("")
            if name == DELETED:
                expect_found(search([accounts[0]["id"]]))
            expect_green({"url": f"https://{api.ref}.supabase.co", "publishableKey": key, "password": password,
                          "people": accounts, "deletedFile": str(deleted)}, name, name, log)
            if name == DELETED:
                expect_gone(search(deleted.read_text().split()))
    finally:
        try:
            kit("unseed")
        finally:
            kit("setting", SWITCH, "off")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("where", choices=["local", "trial"])
    parser.add_argument("--core", required=True, type=Path)
    parser.add_argument("--core-ref", default="origin/main")
    args = parser.parse_args()
    for name in (signal.SIGTERM, signal.SIGHUP):  # so that the stack is stopped then too
        signal.signal(name, lambda number, _: sys.exit(128 + number))
    WORK.mkdir(parents=True, exist_ok=True)
    alone = open(WORK / "lock", "w")  # held until this process ends
    try:
        fcntl.flock(alone, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError:
        print("REFUSED: another run uses this checkout", file=sys.stderr)
        return 2
    core = WORK / "core"
    try:
        unpack(args.core, args.core_ref)
        with open(WORK / "run.log", "w", encoding="utf-8") as log:
            (local if args.where == "local" else trial)(core, log)
        print("OK: the whole run passed")
        return 0
    except Exception as error:  # every end but the last line above is red
        print(f"RED: {type(error).__name__}: {error}", file=sys.stderr)
        return 1
    finally:
        shutil.rmtree(core, ignore_errors=True)


if __name__ == "__main__":
    sys.exit(main())
