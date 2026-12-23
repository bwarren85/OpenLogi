#!/usr/bin/python3
"""Make macOS rebuild its menu bar entry for Emmex, so hiding the icon works.

Run from Terminal, with Full Disk Access turned on for Terminal:
  /usr/bin/python3 scripts/reset-menu-bar-entry.py
  /usr/bin/python3 scripts/reset-menu-bar-entry.py --restore <backup>
  /usr/bin/python3 scripts/reset-menu-bar-entry.py --forget <bundle id> [<bundle id> …]

Quits Emmex and Tuck, backs up macOS's list, removes only Emmex's entries,
then reopens both. Why: docs/plans/phase-5.md, "Menu bar icon on macOS 27".

--forget removes other apps' entries by bundle identifier and leaves Emmex's
alone: for an app that's gone but still listed in System Settings > Menu Bar,
such as a test build (com.bwarren85.mxbar.debug).
"""
import json, os, plistlib, subprocess, sys, tempfile, time

TEST = os.environ.get("MXBAR_TEST_PLIST")
PLIST = TEST or os.path.expanduser(
    "~/Library/Group Containers/group.com.apple.controlcenter/Library/Preferences/"
    "group.com.apple.controlcenter.plist")
KEY = "trackedApplications"
OUT = os.path.dirname(TEST) if TEST else os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "target")
REPORT = open(os.path.join(OUT, "menu-bar-report.txt"), "w")


def say(text):
    print(text)
    REPORT.write(text + "\n")
    REPORT.flush()


def stop(why):
    say(f"STOPPED, list not changed: {why}")
    sys.exit(1)


def read():
    r = subprocess.run(["defaults", "export", PLIST, "-"], capture_output=True)
    domain = plistlib.loads(r.stdout) if r.returncode == 0 and r.stdout else {}
    if KEY not in domain:
        stop("Terminal can't read it. Turn on Full Disk Access for Terminal, quit Terminal, and try again.")
    raw = domain[KEY]
    items = plistlib.loads(raw) if isinstance(raw, bytes) else raw
    if not isinstance(items, list) or len(items) % 2:
        stop("it isn't in the format this script knows.")
    return domain, [(items[i], items[i + 1]) for i in range(0, len(items), 2)]


def write(domain):
    with tempfile.NamedTemporaryFile(suffix=".plist") as f:
        plistlib.dump(domain, f, fmt=plistlib.FMT_BINARY)
        f.flush()
        subprocess.run(["defaults", "import", PLIST, f.name], check=True)


FORGET = sys.argv[2:] if sys.argv[1:2] == ["--forget"] else []
if sys.argv[1:2] == ["--forget"] and not FORGET:
    sys.exit("Give at least one bundle identifier after --forget.")
NAME = ", ".join(FORGET) or "Emmex"


def ours(value):
    text = json.dumps(value, default=str)
    if FORGET:
        return any(bundle_id in text for bundle_id in FORGET)
    return "com.bwarren85.mxbar" in text


def show(title, pairs):
    say(title)
    found = [(k, v) for k, v in pairs if ours(k) or ours(v)]
    for k, v in found:
        say(f"  {json.dumps(k, default=str)}\n    {json.dumps(v, default=str, sort_keys=True)}")
    if not found:
        say("  none")


def quit_app(bundle_id):
    script = ("ObjC.import('AppKit'); var a = $.NSRunningApplication.runningApplicationsWithBundleIdentifier('%s');"
              "for (var i = 0; i < a.count; i++) a.objectAtIndex(i).terminate; a.count" % bundle_id)
    for _ in range(20):
        r = subprocess.run(["osascript", "-l", "JavaScript", "-e", script], capture_output=True, text=True)
        if r.stdout.strip() == "0":
            return
        time.sleep(0.5)
    stop(f"{bundle_id} didn't quit.")


def restart_menu_bar():
    subprocess.run(["killall", "MenuBarAgent"], check=False)
    time.sleep(3)


def reopen():
    if not FORGET:
        subprocess.run(["open", "-g", "/Applications/Emmex.app"], check=False)
        time.sleep(5)
        show("Rebuilt entry:", read()[1])
    subprocess.run(["open", "-g", "/Applications/Tuck.app"], check=False)


read()  # Stop before quitting anything if the list can't be read.
if not TEST:
    if not FORGET:
        quit_app("com.bwarren85.mxbar")
    quit_app("local.brad.Tuck")
    time.sleep(1)

if sys.argv[1:2] == ["--restore"]:
    with open(sys.argv[2], "rb") as f:
        write(plistlib.load(f))
    say("Restored.")
else:
    domain, pairs = read()
    show(f"Entries that mention {NAME}:", pairs)
    kept = []
    for key, entry in pairs:
        if ours(key):
            continue
        if ours(entry):
            left = [m for m in entry.get("menuItemLocations", []) if not ours(m)]
            entry = {**entry, "menuItemLocations": left}
            if not left or ours(entry):
                stop(f"another app's entry is tied to {NAME} in a way this script doesn't handle.")
        kept.append((key, entry))
    if kept == pairs:
        stop(f"nothing in it mentions {NAME}.")
    backup = os.path.join(OUT, time.strftime("menu-bar-backup-%Y%m%d-%H%M%S.plist"))
    with open(backup, "wb") as f:
        plistlib.dump(domain, f)
    flat = [x for pair in kept for x in pair]
    domain[KEY] = plistlib.dumps(flat, fmt=plistlib.FMT_BINARY) if isinstance(domain[KEY], bytes) else flat
    write(domain)
    show(f"Removed; {len(pairs)} entries -> {len(kept)}. Left that mention {NAME}:", read()[1])
    say(f"Backup: {os.path.abspath(backup)}")

if not TEST:
    restart_menu_bar()
    reopen()
say("Done.")
