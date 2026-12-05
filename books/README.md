# Books on the shelf

Maintenance schedule books the app offers under Find a Book (working name) and
on a piece of equipment's Add Jobs, without an App Store release. Every user's
app reads `index.json` from `main`, so **a book merged to main is published**.

- A book is exactly the `.bmschedule` file the app's Share as a File writes.
  Rename it `<its id>.bmschedule`, and fill in `make`, `models` and
  `equipType` if it has none (Read My Manual leaves them empty): the app
  matches a book to equipment by make and model.
- Run `books/build-index.sh` after adding, changing or removing a book, and
  commit `index.json` with it. Never edit `index.json` by hand.
- A correction: change the book and raise its `version`. Owners who took the
  book are offered Update the Book; jobs they edited keep theirs.
- A book can't be recalled from libraries that took it; put a wrong one right
  with a higher version.
- Our words, the source named, no maker's figures or pictures, and only books
  someone has set up on a real machine (see claude/content-shelf-spec.md in
  the app repo).

`test-madeup-mu42.bmschedule` is a made-up TEST book for the first build.
**Remove it (and rebuild the index) before this folder reaches main.**
