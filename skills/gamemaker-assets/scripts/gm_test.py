"""Automated in-game tests for gm.py.

  test <project> [--scenario smoke,shop] [--build-only | --run-only] [--rev HEAD] [--yyc]
                 [--timeout 300] [--stall 60] [--out DIR] [--work DIR] [--runtime DIR]

Scenarios are plain .gml files in <project>/tests/. GameMaker ignores that folder, so test code never ships.
The command copies the project, adds the test module and the scenarios to the COPY, builds it with GameMaker's
own command-line builder (Igor), plays it in an isolated save area and collects screenshots and a log.
"""
import glob
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tarfile
import time

import gm
from gm import Refused

HERE = os.path.dirname(os.path.abspath(__file__))
MODULE = os.path.join(HERE, "autotest", "scr_gmtest.gml")
MAC, WIN = sys.platform == "darwin", os.name == "nt"
MAC_SAVE = os.path.join("Library", "Application Support", "com.yoyogames.macyoyorunner")
SAFE_NAME = re.compile(r"^[A-Za-z0-9_]+$")


# ---------------------------------------------------------------- finding GameMaker


def _version(path):
    return tuple(int(n) for n in re.findall(r"\d+", os.path.basename(path)))


def find_gamemaker(ide_version, requested=None):
    """Return (runtime folder, Igor, user folder). Prefers a runtime of the project's own major version."""
    shared = "/Users/Shared" if MAC else os.environ.get("ProgramData", r"C:\ProgramData")
    users = (os.path.expanduser("~/Library/Application Support") if MAC else os.environ.get("APPDATA", ""))
    if requested:
        runtimes = [os.path.abspath(requested)]
    else:
        runtimes = glob.glob(os.path.join(shared, "GameMakerStudio2*", "Cache", "runtimes", "runtime-*"))
        major = str(ide_version or "").split(".")[0]
        runtimes.sort(key=lambda r: (str(_version(r)[0]) == major, _version(r)), reverse=True)
    for rt in runtimes:
        if MAC:
            arch = "arm64" if os.uname().machine == "arm64" else "x64"
            igor = os.path.join(rt, "bin", "igor", "osx", arch, "Igor")
        else:
            igor = os.path.join(rt, "bin", "igor", "windows", "x64", "Igor.exe")
        if not os.path.isfile(igor):
            continue
        product = os.path.basename(os.path.dirname(os.path.dirname(os.path.dirname(rt))))
        folders = [d for d in glob.glob(os.path.join(users, product, "*_*")) if os.path.isdir(d)]
        folders.sort(key=lambda d: os.path.isfile(os.path.join(d, "licence.plist")), reverse=True)
        if folders:
            return rt, igor, folders[0]
    raise Refused("no GameMaker runtime with a signed-in user folder was found. Open the IDE once, sign in and "
                  "let it download a runtime, or pass --runtime <folder>.")


# ---------------------------------------------------------------- the test copy


def _tests(root):
    return sorted(glob.glob(os.path.join(root, "tests", "*.gml")))


def make_copy(p, dst, name, rev=None):
    if os.path.isdir(dst):
        if not os.path.isfile(os.path.join(dst, name + ".yyp")):
            raise Refused("%s exists but is not a test copy; delete it yourself or pass --work" % dst)
        shutil.rmtree(dst)
    if rev:
        tar = dst + ".tar"
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        r = subprocess.run(["git", "-C", p.root, "archive", "-o", tar, rev], capture_output=True, text=True)
        if r.returncode:
            raise Refused("git archive %s failed: %s" % (rev, r.stderr.strip()))
        os.makedirs(dst)
        with tarfile.open(tar) as t:
            t.extractall(dst)
        os.remove(tar)
    else:
        shutil.copytree(p.root, dst, ignore=lambda d, names: [n for n in names if n.startswith(".")])
    tests = _tests(dst)
    if not tests:
        raise Refused("no scenarios found: create tests/<name>.gml in the project (see the gm-autotest skill)")

    # Give the copy its own name: on Windows the save folder is named after the project.
    old = os.path.basename(p.yyp_path)
    old_stem = old[:-len(".yyp")]
    for path in glob.glob(os.path.join(dst, "**", "*.yy"), recursive=True) + [os.path.join(dst, old)]:
        with open(path, "r", encoding="utf-8", newline="") as f:
            text = f.read()
        new = text.replace('"path":%s' % json.dumps(old, ensure_ascii=False), '"path":"%s.yyp"' % name)
        if path.endswith(".yyp"):
            new = re.sub(r'("(?:%%Name|name)"\s*:\s*)%s' % re.escape(json.dumps(old_stem, ensure_ascii=False)),
                         lambda m: m.group(1) + '"%s"' % name, new)
        if new != text:
            with open(path, "w", encoding="utf-8", newline="") as f:
                f.write(new)
    os.rename(os.path.join(dst, old), os.path.join(dst, name + ".yyp"))
    order = os.path.join(dst, old_stem + ".resource_order")
    if os.path.isfile(order):
        os.rename(order, os.path.join(dst, name + ".resource_order"))

    q = gm.Project(dst)
    with open(MODULE, "r", encoding="utf-8") as f:
        gm.create_script(q, "scr_gmtest", f.read())
    for t in tests:
        with open(t, "r", encoding="utf-8-sig") as f:
            stem = re.sub(r"\W", "_", os.path.basename(t)[:-4])
            gm.create_script(q, "scr_gmtest_" + stem, f.read())
    out, sys.stdout = sys.stdout, open(os.devnull, "w")     # the file list of the copy is noise
    try:
        q.commit(False)
    finally:
        sys.stdout.close()
        sys.stdout = out


# ---------------------------------------------------------------- build


def build(work, name, tools, yyc):
    rt, igor, user = tools
    out = os.path.join(work, "out")
    shutil.rmtree(out, ignore_errors=True)
    for d in ("cache", "temp", "out"):
        os.makedirs(os.path.join(work, d), exist_ok=True)
    zip_path = os.path.join(work, "game.zip")
    if os.path.exists(zip_path):
        os.remove(zip_path)
    cmd = [igor, "--project=" + os.path.join(work, "src", name + ".yyp"), "--rp=" + rt, "--uf=" + user,
           "--runtime=" + ("YYC" if yyc else "VM"), "--cache=" + os.path.join(work, "cache"),
           "--temp=" + os.path.join(work, "temp"), "--of=" + os.path.join(out, name + (".win" if WIN else ""))]
    env = dict(os.environ)
    if MAC:
        cmd += ["--", "Mac", "Compile"]
        env["DOTNET_ReadyToRun"] = "0"     # Igor crashes at random on Apple silicon without this
    else:
        cmd += ["--tf=" + zip_path, "--", "Windows", "PackageZip"]
    log = os.path.join(work, "build.log")
    t0 = time.time()
    with open(log, "wb") as f:
        code = subprocess.run(cmd, stdout=f, stderr=subprocess.STDOUT, env=env, cwd=work).returncode
    if WIN and os.path.isfile(zip_path):
        shutil.unpack_archive(zip_path, out)
    with open(log, "r", encoding="utf-8", errors="replace") as f:
        lines = f.read().splitlines()
    # GML errors still leave a (broken) game file and exit code 0, so read the log as well
    errors = [l for l in lines if re.search(r"Error : |error :|Fatal|Permission Error", l)]
    if errors or code or not game_file(work):
        print("\n".join((errors or lines)[:25]))
        raise Refused("the build failed. Full log: %s" % log)
    if MAC:      # the runner crashes at start when options.ini is not next to the game file
        ini = os.path.join(out, "options.ini")
        if os.path.isfile(ini):
            shutil.copy2(ini, os.path.dirname(game_file(work)))
    print("built in %d s with %s" % (time.time() - t0, os.path.basename(rt)))


def game_file(work):
    pattern = "*.exe" if WIN else "game.ios"
    hits = glob.glob(os.path.join(work, "out", "**", pattern), recursive=True)
    return min(hits, key=lambda h: h.count(os.sep)) if hits else None


# ---------------------------------------------------------------- run


def fingerprint(folder):
    """md5 and time of every file, to prove that a run left the real save files alone."""
    marks = {}
    for root, _, files in os.walk(folder):
        for fn in files:
            path = os.path.join(root, fn)
            try:
                with open(path, "rb") as f:
                    marks[path] = (hashlib.md5(f.read()).hexdigest(), os.stat(path).st_mtime_ns)
            except OSError:
                pass
    return marks


def run_scenario(work, name, original, tools, scenario, timeout, stall, out_root):
    if MAC:
        home = os.path.join(work, "home")
        save, real = os.path.join(home, MAC_SAVE), os.path.join(os.path.expanduser("~"), MAC_SAVE)
        runner = os.path.join(tools[0], "mac", "YoYo Runner.app", "Contents", "MacOS", "Mac_Runner")
        cmd, env = [runner, "-game", game_file(work)], dict(os.environ, CFFIXED_USER_HOME=home)
    else:
        local = os.environ["LOCALAPPDATA"]
        save, real = os.path.join(local, name), os.path.join(local, original)
        cmd, env = [game_file(work)], dict(os.environ)
    if "gmtest" not in save:
        raise Refused("refusing to clear %s: not a test save area" % save)
    shutil.rmtree(save, ignore_errors=True)       # every scenario starts like a fresh install
    os.makedirs(save)
    with open(os.path.join(save, "gmtest_run.txt"), "w", encoding="ascii") as f:
        f.write(scenario)

    before = fingerprint(real)
    done, alive = os.path.join(save, "gmtest_done.txt"), os.path.join(save, "gmtest_alive.txt")
    t0 = time.time()
    with open(os.path.join(work, "game.log"), "wb") as log:
        proc = subprocess.Popen(cmd, stdout=log, stderr=subprocess.STDOUT, env=env,
                                cwd=os.path.dirname(game_file(work)))
        why = None
        try:
            while why is None:
                time.sleep(0.5)
                last = max([t0] + [os.path.getmtime(f) for f in (alive, os.path.join(save, "gmtest_log.txt"))
                                   if os.path.exists(f)])
                if os.path.exists(done):
                    why = "done"
                elif proc.poll() is not None:
                    why = "the game closed before the scenario ended (exit %s)" % proc.returncode
                elif time.time() - last > stall:
                    why = "no sign of life for %d s (frozen, or a dialog is open)" % stall
                elif time.time() - t0 > timeout:
                    why = "timeout after %d s" % timeout
            if why == "done":
                try:
                    proc.wait(5)
                except subprocess.TimeoutExpired:
                    pass
        finally:
            if proc.poll() is None:               # only ever our own process
                proc.kill()
                proc.wait()

    result = {"passed": False, "reason": why}
    if os.path.exists(done):
        with open(done, "r", encoding="utf-8") as f:
            result = json.loads(f.read().rstrip("\0"))
    dest = os.path.join(out_root, scenario)
    shutil.rmtree(dest, ignore_errors=True)
    os.makedirs(dest)
    for fn in sorted(os.listdir(save)):
        if fn.startswith("gmtest_") and fn.endswith((".png", ".txt")) and fn not in ("gmtest_run.txt",
                                                                                      "gmtest_alive.txt"):
            shutil.copy2(os.path.join(save, fn), os.path.join(dest, fn[len("gmtest_"):]))
    shutil.copy2(os.path.join(work, "game.log"), os.path.join(dest, "game.log"))

    print("%s %s: %s, %d s" % ("PASS" if result.get("passed") else "FAIL", scenario, result.get("reason"),
                               time.time() - t0))
    log_path = os.path.join(dest, "log.txt")
    if os.path.exists(log_path):
        with open(log_path, "r", encoding="utf-8", errors="replace") as f:
            for line in f:
                if re.match(r"\d+ (FAIL|fps) ", line):
                    print("  " + line.rstrip())
    print("  output: %s (%d screenshots)" % (dest, len(glob.glob(os.path.join(dest, "*.png")))))
    after = fingerprint(real)
    changed = sorted(k for k in set(before) | set(after) if before.get(k) != after.get(k))
    if changed:
        print("  WARNING: real save files changed during the run: %s" % ", ".join(changed))
    return bool(result.get("passed")) and not changed


# ---------------------------------------------------------------- CLI


def cmd_test(p, args):
    if not (MAC or WIN):
        raise Refused("gm.py test runs on Windows and macOS only")
    original = os.path.basename(p.yyp_path)[:-len(".yyp")]
    name = re.sub(r"\W", "_", original, flags=re.ASCII) + "_gmtest"
    tag = hashlib.md5(os.path.realpath(p.root).encode("utf-8")).hexdigest()[:6]
    work = os.path.abspath(args.work or os.path.join(os.path.expanduser("~"), ".gmtest", "%s_%s" % (name, tag)))
    if "gmtest" not in work:
        raise Refused("--work must contain 'gmtest' in its path (the game checks this before it plays)")
    scenarios = [s.strip() for s in args.scenario.split(",") if s.strip()]
    if not all(SAFE_NAME.match(s) for s in scenarios):
        raise Refused("scenario names may only contain letters, digits and _")
    if args.dry_run:
        print("would build a copy in %s and run: %s" % (work, ", ".join(scenarios)))
        return
    tools = find_gamemaker(p.ide_version, args.runtime)
    os.makedirs(work, exist_ok=True)
    if not args.run_only:
        make_copy(p, os.path.join(work, "src"), name, args.rev)
        build(work, name, tools, args.yyc)
    if args.build_only:
        return
    if not game_file(work):
        raise Refused("nothing is built yet; run without --run-only first")
    out_root = os.path.abspath(args.out) if args.out else os.path.join(work, "results")
    ok = [run_scenario(work, name, original, tools, s, args.timeout, args.stall, out_root) for s in scenarios]
    if not all(ok):
        sys.exit(1)


def register_cli(common):
    sp = common("test", help="build a copy, play scenarios from tests/ and collect screenshots")
    sp.add_argument("--scenario", default="smoke", help="comma-separated names (default: smoke)")
    g = sp.add_mutually_exclusive_group()
    g.add_argument("--build-only", action="store_true", help="only check that the project compiles")
    g.add_argument("--run-only", action="store_true", help="reuse the last build")
    sp.add_argument("--rev", help="test a git revision instead of the files on disk")
    sp.add_argument("--yyc", action="store_true")
    sp.add_argument("--timeout", type=int, default=300)
    sp.add_argument("--stall", type=int, default=60)
    sp.add_argument("--out")
    sp.add_argument("--work")
    sp.add_argument("--runtime")
    return {"test": cmd_test}
