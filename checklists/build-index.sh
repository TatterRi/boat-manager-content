#!/bin/bash
# Writes checklists/index.json from the .bmchecklist files beside it, after
# checking each one. The app reads only the index to show Find a Checklist,
# then downloads a checklist's file when it is tapped, so the index must never
# be edited by hand: run this after adding, changing or removing a checklist.
#
#   checklists/build-index.sh          check every checklist and write index.json
#   checklists/build-index.sh --check  check, and fail if index.json is out of date
#
# Refuses (writes nothing) when a checklist:
#   - doesn't read as one (JSON object with id, version, title and a list of steps)
#   - is from a newer format than the app reads (format above 1)
#   - is over the app's caps (500,000 bytes, 400 steps) or has no steps
#   - has an id that isn't letters, digits and -_. with a letter or digit
#   - isn't named <id>.bmchecklist, or shares its id with another
#   - has a kind other than Safety or Maintenance
#   - has changed steps since the last commit without a higher version, or a
#     lower version than the last commit's
# And when the index would be over the app's caps (500,000 bytes, 1,000 lists).
#
# Tags (words to find a list by: "hurricane", "fishing") come from the file's
# own "tags", if any, which the app ignores in the file and reads from here.
#
# Output: sorted keys, two-space indent, "key" : value, as help.json is.

set -euo pipefail
cd "$(dirname "$0")"
exec python3 -I - "$@" <<'PY'
import datetime, json, os, re, subprocess, sys

FORMAT = 1                     # ChecklistFile.format in the app
MAX_BYTES = 500_000            # ChecklistFile.maxBytes
MAX_STEPS = 400                # ChecklistFile.maxSteps
MAX_INDEX_BYTES = 500_000      # ChecklistShelfIndex.maxBytes
MAX_LISTS = 1_000              # ChecklistShelfIndex.maxLists
ID = re.compile(r'^[A-Za-z0-9._-]{1,80}$')

check_only = "--check" in sys.argv[1:]
errors = []

def fail(name, why):
    errors.append(f"{name}: {why}")

def committed(name):
    try:
        out = subprocess.run(["git", "show", f"HEAD:checklists/{name}"], capture_output=True, check=True)
        return json.loads(out.stdout)
    except Exception:
        return None

old_index = {}
if os.path.exists("index.json"):
    try:
        old_index = {b["id"]: b for b in json.load(open("index.json"))["checklists"]}
    except Exception:
        old_index = {}

today = datetime.date.today().isoformat()
lists, seen = [], {}
for name in sorted(os.listdir(".")):
    if not name.endswith(".bmchecklist"):
        continue
    size = os.path.getsize(name)
    if size > MAX_BYTES:
        fail(name, f"{size:,} bytes, over the app's {MAX_BYTES:,}"); continue
    try:
        lst = json.load(open(name, encoding="utf-8"))
    except Exception as e:
        fail(name, f"not JSON ({e})"); continue
    if not isinstance(lst, dict) or not isinstance(lst.get("id"), str) or not isinstance(lst.get("title"), str) \
            or not isinstance(lst.get("steps"), list) or not isinstance(lst.get("version"), int):
        fail(name, "not a checklist: needs an id, a version, a title and a list of steps"); continue
    fmt = lst.get("format", 1)
    if not isinstance(fmt, int) or fmt < 1 or fmt > FORMAT:
        fail(name, f"format {fmt!r}: the app reads 1 to {FORMAT}"); continue
    steps = [s for s in lst["steps"] if isinstance(s, dict) and isinstance(s.get("name"), str) and s["name"].strip()]
    if len(steps) != len(lst["steps"]):
        fail(name, "a step without a name"); continue
    if not steps:
        fail(name, "no steps"); continue
    if len(steps) > MAX_STEPS:
        fail(name, f"{len(steps)} steps, over the app's {MAX_STEPS}"); continue
    lid = lst["id"]
    if not ID.match(lid) or not re.search(r'[A-Za-z0-9]', lid):
        fail(name, f"id {lid!r} must be letters, digits and -_."); continue
    if name != lid + ".bmchecklist":
        fail(name, f"must be named {lid}.bmchecklist, after its id"); continue
    if lid.lower() in seen:
        fail(name, f"same id as {seen[lid.lower()]}"); continue
    seen[lid.lower()] = name
    kind = lst.get("kind")
    if kind not in (None, "Safety", "Maintenance"):
        fail(name, f"kind {kind!r}: Safety or Maintenance"); continue
    version = lst["version"]
    if version < 1:
        fail(name, "version must be 1 or more"); continue
    before = committed(name)
    if before is not None:
        old_version = before.get("version", 0)
        if version < old_version:
            fail(name, f"version {version} is below the last commit's {old_version}"); continue
        if before.get("steps") != lst["steps"] and version <= old_version:
            fail(name, f"steps changed since the last commit: raise the version above {old_version}"); continue
    tags = [t.strip().lower() for t in lst.get("tags") or [] if isinstance(t, str) and t.strip()][:10]
    row = {"id": lid, "version": version, "format": fmt, "file": name, "title": lst["title"].strip(),
           "steps": len(steps), "added": old_index.get(lid, {}).get("added", today)}
    if kind: row["kind"] = kind
    if (lst.get("source") or "").strip(): row["source"] = lst["source"].strip()
    if tags: row["tags"] = tags
    lists.append(row)

if len(lists) > MAX_LISTS:
    errors.append(f"index: {len(lists)} lists, over the app's {MAX_LISTS:,}")
text = json.dumps({"format": 1, "checklists": sorted(lists, key=lambda b: b["id"])},
                  indent=2, sort_keys=True, ensure_ascii=False, separators=(",", " : ")) + "\n"
if len(text.encode()) > MAX_INDEX_BYTES:
    errors.append(f"index: {len(text.encode()):,} bytes, over the app's {MAX_INDEX_BYTES:,}")

if errors:
    print("index.json not written:", file=sys.stderr)
    for e in errors:
        print("  " + e, file=sys.stderr)
    sys.exit(1)
current = open("index.json", encoding="utf-8").read() if os.path.exists("index.json") else ""
if check_only:
    if current != text:
        print("index.json is out of date: run checklists/build-index.sh", file=sys.stderr); sys.exit(1)
    print(f"index.json is up to date: {len(lists)} checklist(s)")
else:
    if current != text:
        open("index.json", "w", encoding="utf-8").write(text)
    print(f"index.json: {len(lists)} checklist(s)")
PY
