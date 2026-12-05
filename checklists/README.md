# Checklists on the shelf

Checklists the app offers under Find a Checklist (on the Checklists page's +),
without an App Store release. A checklist taken is the owner's to edit; a
higher version here is offered, never written over theirs.

- A checklist is exactly the `.bmchecklist` file the app's Share as a File
  writes (a checklist's menu in Checklists). Rename it `<its id>.bmchecklist`.
  Its id from the app is `list-<uuid>`; give it a readable one
  (`hurricane-prep`) before its first commit, and never change it after.
- Optional fields the index reads: `kind` (Safety or Maintenance), `source`
  (said on its page), `tags` (words to find it by: hurricane, haul-out, fishing).
- Run `checklists/build-index.sh` after adding, changing or removing one, and
  commit `index.json` with it. Never edit `index.json` by hand.
- A correction: change the file and raise its `version`.

## Preview first (Rick, 5 Dec 2026)

Rick's own devices run debug builds, which read the `preview` branch first and
fall back to `main`; App Store builds read `main` only. So:

1. New or changed content goes to `preview` first: seen on Rick's devices only.
2. When he's happy, it goes to `main`, and users get it.
3. Whatever goes to `main` is merged into `preview` too, so preview is always
   main plus what's coming.
