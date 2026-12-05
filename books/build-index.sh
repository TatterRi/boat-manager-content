#!/bin/bash
# Writes books/index.json from the .bmschedule files beside it, after checking
# each one. The app reads only the index to show the shelf and match
# equipment, then downloads a book's file when it is tapped, so the index must
# never be edited by hand: run this after adding, changing or removing a book.
#
#   books/build-index.sh          check every book and write index.json
#   books/build-index.sh --check  check, and fail if index.json is out of date
#
# Refuses (writes nothing) when a book:
#   - doesn't read as a book (JSON object with id, title and a list of jobs)
#   - is from a newer format than the app reads (format above 1)
#   - is over the app's caps (2,000,000 bytes, 300 jobs) or has no jobs
#   - has an id that isn't letters, digits and -_. or starts "book-"
#   - isn't named <id>.bmschedule, or shares its id with another book
#   - names no make, no model or no equipment type: the app offers a book on
#     equipment by make and model, so one without them is offered nowhere
#   - has changed jobs since the last commit without a higher version, or a
#     lower version than the last commit's
# And when the index would be over the app's caps (500,000 bytes, 1,000 books).
#
# Output: sorted keys, two-space indent, "key" : value, as help.json is.

set -euo pipefail
cd "$(dirname "$0")"
exec python3 -I - "$@" <<'PY'
import datetime, json, os, re, subprocess, sys

FORMAT = 1                     # UpkeepBookFile.format in the app
MAX_BYTES = 2_000_000          # UpkeepBookFile.maxBytes
MAX_JOBS = 300                 # UpkeepBookFile.maxJobs
MAX_INDEX_BYTES = 500_000      # BookShelf.maxIndexBytes
MAX_BOOKS = 1_000              # BookShelf.maxBooks
ID = re.compile(r'^[A-Za-z0-9._-]{1,80}$')

check_only = "--check" in sys.argv[1:]
errors = []

def fail(name, why):
    errors.append(f"{name}: {why}")

def committed(name):
    """The file as the last commit has it, or None"""
    try:
        out = subprocess.run(["git", "show", f"HEAD:books/{name}"], capture_output=True, check=True)
        return json.loads(out.stdout)
    except Exception:
        return None

old_index = {}
if os.path.exists("index.json"):
    try:
        old_index = {b["id"]: b for b in json.load(open("index.json"))["books"]}
    except Exception:
        old_index = {}

today = datetime.date.today().isoformat()
books, seen = [], {}
for name in sorted(os.listdir(".")):
    if not name.endswith(".bmschedule"):
        continue
    size = os.path.getsize(name)
    if size > MAX_BYTES:
        fail(name, f"{size:,} bytes, over the app's {MAX_BYTES:,}"); continue
    try:
        book = json.load(open(name, encoding="utf-8"))
    except Exception as e:
        fail(name, f"not JSON ({e})"); continue
    if not isinstance(book, dict) or not isinstance(book.get("id"), str) \
            or not isinstance(book.get("title"), str) or not isinstance(book.get("jobs"), list):
        fail(name, "not a book: needs an id, a title and a list of jobs"); continue
    fmt = book.get("format", 1)
    if not isinstance(fmt, int) or fmt < 1:
        fail(name, f"format {fmt!r} isn't a number from 1"); continue
    if fmt > FORMAT:
        fail(name, f"format {fmt}: the app reads up to {FORMAT}"); continue
    jobs = book["jobs"]
    if not jobs:
        fail(name, "no jobs"); continue
    if len(jobs) > MAX_JOBS:
        fail(name, f"{len(jobs)} jobs, over the app's {MAX_JOBS}"); continue
    if not all(isinstance(j, dict) and isinstance(j.get("key"), str) and isinstance(j.get("title"), str) for j in jobs):
        fail(name, "a job without a key or a title"); continue
    bid = book["id"]
    if not ID.match(bid) or bid.startswith("book-"):
        fail(name, f"id {bid!r} must be letters, digits and -_. (not starting book-)"); continue
    if name != bid + ".bmschedule":
        fail(name, f"must be named {bid}.bmschedule, after its id"); continue
    if bid.lower() in seen:
        fail(name, f"same id as {seen[bid.lower()]}"); continue
    seen[bid.lower()] = name
    version = book.get("version")
    if not isinstance(version, int) or version < 1:
        fail(name, f"version {version!r} isn't a number from 1"); continue
    make = (book.get("make") or "").strip()
    models = [m.strip() for m in book.get("models") or [] if isinstance(m, str) and m.strip()]
    equip_type = (book.get("equipType") or "").strip()
    if not make or not models or not equip_type:
        fail(name, "needs a make, at least one model and an equipment type, or the app offers it on no equipment"); continue
    before = committed(name)
    if before is not None:
        old_version = before.get("version", 0)
        if version < old_version:
            fail(name, f"version {version} is below the last commit's {old_version}"); continue
        if before.get("jobs") != jobs and version <= old_version:
            fail(name, f"jobs changed since the last commit: raise the version above {old_version}"); continue
    aliases = [a.strip() for a in book.get("makeAliases") or [] if isinstance(a, str) and a.strip()]
    books.append({
        "id": bid,
        "version": version,
        "format": fmt,
        "file": name,
        "bytes": size,
        "title": book["title"].strip(),
        "make": make,
        "makeAliases": aliases,
        "models": models,
        "equipType": equip_type,
        "source": (book.get("source") or "").strip(),
        "jobs": len(jobs),
        "added": old_index.get(bid, {}).get("added", today),
    })

if len(books) > MAX_BOOKS:
    errors.append(f"index: {len(books)} books, over the app's {MAX_BOOKS:,}")
text = json.dumps({"format": 1, "books": sorted(books, key=lambda b: b["id"])},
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
        print("index.json is out of date: run books/build-index.sh", file=sys.stderr); sys.exit(1)
    print(f"index.json is up to date: {len(books)} book(s)")
else:
    if current != text:
        open("index.json", "w", encoding="utf-8").write(text)
    print(f"index.json: {len(books)} book(s)")
PY
