# Migrating a knowledge tree across a release

This is a run-sheet for bringing an instance across a release that moves things. It is written for a coding agent working on a user's machine, and it reads just as well for a person at a terminal. Every step has a **Run** line and a **Check** line: run the command, then confirm the check against what is now on disk before moving to the next step. Nothing here asks you to read another file and work out what to do; when a step refuses, stop and tell the user what it said.

The migration never switches the user's checkout and never writes to it. The work happens in a second checkout beside it, a git worktree on a branch of its own, and the user goes on working in the first. Only a person brings the result into their own branch, by merging. Every report the sheet writes stays in the scratch directory or in that worktree's staging directory, `common/staging/`, which ignores its own contents, so nothing of the private tree reaches the communal one.

The pinned release is `v0.6.0`. Replace it everywhere below if the user names another (`AgentContext-0.6.0` drops the `v`).

Every command runs from a scratch directory the user is happy to delete afterwards. Two names stand for directories, each written as an absolute path:

- `<path>` is the instance, the user's own checkout: the directory holding `common/` and `public/` (or, in an instance older than the common directory, `public/` and `scripts/`).
- `<work>` is where the migration is made: a directory beside the instance that does not exist yet, for example `<path>-migration`. Beside it, so that a sibling repository the tree names as `../<repository>` is found from there too.

## 1. Assess

**Run** (first: the instance is the root of a git repository, its private tree is one too, and both are clean)

```
git -C <path> rev-parse --show-prefix
git -C <path> status --short
if [ -e <path>/private/.git ]; then git -C <path>/private status --short; elif [ -d <path>/private ]; then echo "private/ is not a repository"; fi
```

**Check**: the first command prints an empty line and the others print nothing. Otherwise stop and tell the user which it is:

- `fatal: not a git repository`, or `private/ is not a repository`: the update refuses a tree no repository holds, and there is nothing to make a worktree of. The user makes it one and commits it (`git init -b main`, `git add -A`, `git commit`), then this step runs again.
- a directory in place of the empty line: the tree is kept inside a larger repository, and this sheet does not cover that; its worktrees hold a tree at their root.
- anything the status lists: the user's work in progress, theirs to commit or set aside.

**Run** (the linter on the instance as the user has it, saved in the scratch directory: the baseline step 8 holds the migrated tree to)

```
(cd <path> && if [ -f common/scripts/cure.sh ]; then bash common/scripts/cure.sh; else bash scripts/cure.sh; fi) > cure-before.txt; tail -n 1 cure-before.txt
```

**Check**: it prints the linter's verdict, `== VERDICT: N fail(s), N warning(s) ==` (an instance older than the common directory has its linter at `scripts/cure.sh`, and the command runs that one). Its fails are the user's own, not this sheet's to cure: tell the user the count.

**Run** (fetch the release from the instance's own upstream; it unpacks into `AgentContext-0.6.0/`, the directory every command below spells, and names its release from its own `RELEASE` stamp, whatever the directory is called)

```
curl -fsSL "$(cat <path>/common/.agentcontext <path>/.agentcontext 2>/dev/null | sed -n 's/^upstream=//p' | head -n 1)/archive/refs/tags/v0.6.0.tar.gz" | tar xz
```

**Check**: a directory `AgentContext-0.6.0/` exists and holds `init.sh`, `MOVES` and `scripts/find.sh`.

**Run** (what the release moves, what the user edited, and how much must be read)

```
grep -vE '^[[:space:]]*(#|$)' AgentContext-0.6.0/MOVES
bash AgentContext-0.6.0/init.sh --update --dry-run --target <path> --from AgentContext-0.6.0 > assess.txt; cat assess.txt
{ sed -n 's/^kept \([^ ]*\) (.*/\1/p' assess.txt | while IFS= read -r f; do [ -f "<path>/$f" ] && wc -c < "<path>/$f" | awk '{ print $1 * 2 }'; done; sed -n 's/^guide: //p' assess.txt | while IFS= read -r g; do wc -c < "AgentContext-0.6.0/$g"; done; } | awk '{ s += $1 } END { printf "%d bytes, about %d tokens to read\n", s, s / 4 }'
```

**Check**: the first command prints the release's `<old> <new>` pairs (they are cumulative: a pair the instance crossed in an earlier release is still listed); `assess.txt` holds the summary line `update: N moved, N replaced, N kept, N added, N removed-upstream`, then one `guide: migrations/<version>.md` line per guide when a file is kept, then `registry: none here; …` when the tree has no registry yet, and last `dry-run: nothing written to <path>`; the third prints one line of bytes and tokens. Each `kept` line of `assess.txt` is a file the user edited, which the release will not overwrite: reading it means reading it beside the release's copy, so the estimate counts it twice, and each `guide:` line once. Tell the user the pairs, the kept files and the estimate before going on.

## 2. Worktrees

**Run** (a second checkout of the instance on a branch named for the release; one of the private repository inside it, when there is one; the user's `.conf`; and each repository's starting point recorded)

```
git -C <path> worktree add -b migrate/v0.6.0 <work>
[ -e <path>/private/.git ] && git -C <path>/private worktree add -b migrate/v0.6.0 <work>/private
cp <path>/.conf <work>/.conf
mkdir -p <work>/common/staging
printf '%s %s\n' "$(git -C <path> rev-parse HEAD)" "$(git -C <path> branch --show-current)" > <work>/common/staging/base.txt
[ -e <path>/private/.git ] && printf '%s %s\n' "$(git -C <path>/private rev-parse HEAD)" "$(git -C <path>/private branch --show-current)" > <work>/common/staging/base-private.txt
```

**Check**: `git -C <work> branch --show-current` prints `migrate/v0.6.0`, and so does `git -C <work>/private branch --show-current` when there is a private repository; `base.txt` (and `base-private.txt`) hold a commit and the branch the user is on; and

```
cmp <path>/.conf <work>/.conf
```

prints nothing. The copy is not optional: git ignores `.conf`, so the worktree comes without it, and with no `.conf` the linter takes the worktree for the template's empty skeleton and passes a tree it has not judged. `private/` is ignored in the same way, so the private worktree inside this one is seen by every script and by no commit of the instance. If git says the branch or the directory exists, an earlier migration was not finished: stop and ask the user.

## 3. Stage

**Run**

```
bash AgentContext-0.6.0/init.sh --update --stage --target <work> --from AgentContext-0.6.0 | tee <work>/common/staging/report.txt
```

**Check**: the last line of `<work>/common/staging/report.txt` is `staged: common/staging/v0.6.0/, N file(s); nothing written outside common/staging/`, and the lines above it are the ones `assess.txt` holds, without its `dry-run:` line (an instance older than the staging directory gains one more line, `laid common/staging/.gitignore: …`). `<work>/common/staging/v0.6.0/` holds the release's tree: every core and module file as the update would place it. `git -C <work> status --short --untracked-files=all` prints nothing, or only `?? common/staging/.gitignore`.

## 4. Verify

**Run** (every mention of an old name of `MOVES`, across the trees and the root documents)

```
grep -vE '^[[:space:]]*(#|$)' AgentContext-0.6.0/MOVES | awk '{ print $1 }' | LC_ALL=C sort -u | while IFS= read -r old; do bash AgentContext-0.6.0/scripts/find.sh --root <work> --refs "$old" --moves AgentContext-0.6.0/MOVES; done | LC_ALL=C sort -u > <work>/common/staging/refs.md
cut -f2 <work>/common/staging/refs.md | LC_ALL=C sort | uniq -c
```

**Check**: `<work>/common/staging/refs.md` exists (it may be empty: then nothing needs respelling), one hit per line: `<file>:<line>`, a tab, the kind (`link` or `mention`, written `link (verbatim)` or `mention (verbatim)` for a hit inside a record), a tab, the spelling found, a tab, the spelling the release gives it. The count lists how many of each kind. A hit whose kind ends `(verbatim)` is inside a record kept as it was written (a provenance tier, or a leaf a landed manifest lists): it is listed and left, and this sheet never respells it. A hit in a root document (`AGENTS.md`, `README.md`, any file at the instance root) is the update's to replace or the user's to merge, never respelled here. Every other hit under `public/` or `private/` is respelled in step 6.

The report settles everything but the kept files. When `report.txt` has `kept` lines and you can delegate, hand each kept file to its own delegated agent with the two paths, `<work>/<file>` and `<work>/common/staging/v0.6.0/<file>` (for `kept <old> (changed locally; moved to <new>)`, `<work>/<old>` and `<work>/common/staging/v0.6.0/<new>`), and ask for a summary of under twenty lines: what the release changed in the file and what the user changed, and whether the two touch the same lines. Keep the summaries for step 9 and read no tree yourself. Without delegation, run `diff <work>/<file> <work>/common/staging/v0.6.0/<file>` for each pair and summarise it the same way.

**Check**: one summary per `kept` line of `report.txt`.

## 5. Update

**Run** (the staged files moved across by the update itself, so the manifest, the moves and the ledger are right)

```
bash AgentContext-0.6.0/init.sh --update --target <work> --from AgentContext-0.6.0 > <work>/common/staging/update.txt
(cd <work>/common/staging/v0.6.0 && find . -type f | sed 's|^\./||') | while IFS= read -r p; do cmp -s "<work>/common/staging/v0.6.0/$p" "<work>/$p" || awk -v p="$p" '$1 == "kept" { s = $2; if (match($0, /moved to [^,)]*/)) s = substr($0, RSTART + 9, RLENGTH - 9); if (s == p) f = 1 } END { exit !f }' <work>/common/staging/report.txt || echo "DIFFERS $p"; done
```

**Check**: `grep '^update: ' <work>/common/staging/update.txt` is the same line as `grep '^update: ' <work>/common/staging/report.txt`; the loop prints nothing: every staged file the report did not keep is now byte for byte in the worktree (a `kept` line excuses the one staged path it names exactly: `kept <file> (…)` the file, `kept <old> (…; moved to <new>)` the file at `<new>`); `grep '^ref=' <work>/common/.agentcontext` prints `ref=v0.6.0`. The first line of `<work>/README.md` names the tree. The update takes that name from the tree's `.code-workspace` file; in a tree that has none it takes the directory's, here the worktree's, and the line is then corrected by hand to the name of `<path>`.

**Run** (one commit. Every commit message in this sheet is written as given, with nothing added to it)

```
git -C <work> add -A && git -C <work> update-index --chmod=+x common/scripts/ac³ && git -C <work> commit -m "chore: core files updated to v0.6.0"
```

The middle command records that `common/scripts/ac³` is executable, which git on Windows does not record by itself: a clone on macOS or Linux runs the command by its name.

**Check**: beside the files `update.txt` reports line by line, the commit holds the rewritten manifest `common/.agentcontext` (the report's line `manifest: ref=v0.6.0, …`) and two things the update keeps for itself and never reports as `added`: `common/reference/updates.md`, with its one new ledger line, and each guide a `guide:` line names, copied to `common/reference/migrations/`; the line `git -C <work> ls-files -s common/scripts/ac³` prints begins `100755`; `git -C <work> status --short` prints nothing.

## 6. Respell

**Run** (every hit of `refs.md` that is no verbatim record and lies under `public/` or `private/`, respelled in place; then one commit per repository that changed)

```
grep -vE '^[[:space:]]*(#|$)' AgentContext-0.6.0/MOVES | awk '{ print $1 }' | LC_ALL=C sort -u | while IFS= read -r old; do bash AgentContext-0.6.0/scripts/find.sh --root <work> --refs "$old" --moves AgentContext-0.6.0/MOVES --respell; done | LC_ALL=C sort -u > <work>/common/staging/respelled.md
git -C <work> add public && { git -C <work> diff --cached --quiet || git -C <work> commit -m "docs: paths respelled to the v0.6.0 layout"; }
[ -e <work>/private/.git ] && git -C <work>/private add -A && { git -C <work>/private diff --cached --quiet || git -C <work>/private commit -m "docs: paths respelled to the v0.6.0 layout"; }
```

**Check** (the trees changed only where `refs.md` says they were respelled)

```
grep -vxFf <work>/common/staging/refs.md <work>/common/staging/respelled.md
{ git -C <work> diff --name-only "$(cut -d' ' -f1 <work>/common/staging/base.txt)" HEAD -- public private; [ -f <work>/common/staging/base-private.txt ] && git -C <work>/private diff --name-only "$(cut -d' ' -f1 <work>/common/staging/base-private.txt)" HEAD | sed 's|^|private/|'; } | LC_ALL=C sort -u | diff - <(cut -f1 <work>/common/staging/respelled.md | sed 's/:[0-9]*$//' | LC_ALL=C sort -u)
```

Both print nothing: every respelled hit is a line of `refs.md`, and the files changed under `public/` and `private/` since the starting point are exactly the files `respelled.md` names. `git -C <work> status --short` prints nothing, and so does `git -C <work>/private status --short`.

## 7. The registry

`common/registry.xml` names the workspace, the modules the tree is built on and the projects it holds, each project with an id of three capitals. The tree's own command is the only thing that writes it: never edit the file by hand. A tree whose `update.txt` has no line `registry: none here; …` has its registry already: skip this step.

**Ask the user** two questions:

1. **What is the workspace called?** The one name for everything the tree describes, often the organisation's own, for example `Quillfeather`.
2. **Which three capitals stand for it?** Its designation, for example `QLF`: three letters, A to Z. It is given once, and no project in the tree may ever take it.

**Run** (the registry made; every module the manifest lists recorded in it, but `local`, which lives in the private tree where the registry is communal; then the products the tree has, one line each)

```
(cd <work> && common/scripts/ac³ registry init --designation <ABC> --name "<name>")
sed -n 's/^module=//p' <work>/common/.agentcontext | grep -v '^local$' | while IFS= read -r m; do (cd <work> && common/scripts/ac³ registry add-module "$m" < /dev/null); done
(ROOT=<work>; . <work>/common/scripts/lib-scopes.sh; cd <work>/public && catalogs | while IFS= read -r c; do find "$c" -mindepth 1 -maxdepth 1 -type d | sed 's|$|/|'; done | LC_ALL=C sort)
```

**Check**: the first command prints `common/registry.xml: made for workspace <ABC>, <name>`; the second one line per module, `common/registry.xml: module <module> recorded`; the third one line per product, `<catalog>/<Product>/`, each of them a branch. A line that is a group of products rather than one is replaced by the products inside it; ask the user when you cannot tell.

**Run** (once per product, with its name and the branch that line gives; a product with more than one branch takes one `--branch` for each)

```
(cd <work> && common/scripts/ac³ registry add-project --id <ABC> --name "<Product>" --branch <catalog>/<Product>/)
```

The id is derived as `<work>/common/reference/registry.md` says under "Deriving a project's id": three capitals taken from how the name is cased and which letters carry it, unlike every id recorded before it and unlike the designation. An agent that chose the id adds `--agent "<its name>"`. Where the tree has adopted the constitution module (`module=constitution` in `<work>/common/.agentcontext`), propose the ids to the user and record the ones they give, with no `--agent`.

**Check**: each run prints `common/registry.xml: project <ABC>, <Product>, recorded`.

**Run** (read back, checked, then one commit)

```
(cd <work> && common/scripts/ac³ registry show && common/scripts/ac³ registry check)
git -C <work> add common/registry.xml && git -C <work> commit -m "chore: the registry of the workspace, its modules and its projects"
```

**Check**: `registry show` prints `workspace  <ABC>  <name>`, each module, and each project with who assigned its id and its `branch public/<catalog>/<Product>/`; `registry check` prints nothing after it; `git -C <work> status --short` prints nothing. Show the user the output: a designation and an id stay as first written once records are filed under them.

## 8. Lint

**Run**

```
(cd <work> && bash common/scripts/cure.sh) > cure-after.txt; awk '/^== VERDICT: / { n[++k] = $3 } END { if (k != 2) print "UNREADABLE"; else print (n[2] > n[1] ? "HIGHER" : n[2] < n[1] ? "LOWER" : "SAME") ": " n[1] " fail(s) before, " n[2] " now" }' cure-before.txt cure-after.txt
grep '^\[FAIL\]' cure-after.txt | grep -vxFf <(grep '^\[FAIL\]' cure-before.txt)
```

**Check**: the first command prints `SAME` or `LOWER` and the two fail counts: the migrated tree fails no more than the user's did. `LOWER` is the respelling at work: links that were dead because they named a moved path now reach it. `HIGHER`, or `UNREADABLE` when a run did not end with its verdict, means stop: show the user the second command's lines, every `[FAIL]` line the baseline did not have (a check the release's linter adds is among them too), and go on only when they say so.

## 9. Hand over

**Run** (what the user walks)

```
git -C <work> log --oneline "$(cut -d' ' -f1 <work>/common/staging/base.txt)"..migrate/v0.6.0
[ -f <work>/common/staging/base-private.txt ] && git -C <work>/private log --oneline "$(cut -d' ' -f1 <work>/common/staging/base-private.txt)"..migrate/v0.6.0
grep -E '^kept |^guide: ' <work>/common/staging/report.txt; grep -F '(verbatim)' <work>/common/staging/refs.md
grep -vE '^[[:space:]]*(#|$)' AgentContext-0.6.0/MOVES | awk '{ print $1 }' | LC_ALL=C sort -u | while IFS= read -r old; do bash AgentContext-0.6.0/scripts/find.sh --root <work> --refs "$old" --moves AgentContext-0.6.0/MOVES; done | LC_ALL=C sort -u | grep -vE '^(public|private)/'
(cd <work> && bash common/scripts/smell.sh | grep -E '^== SUMMARY|^\[SMELL S22\]')
```

Tell the user, in this order: that their own checkout is as they left it, and the migration is the branch `migrate/v0.6.0`, checked out at `<work>`, in the instance and, when there is one, in the private repository, with its commits; that the reports beside it are in `<work>/common/staging/` (`report.txt` the deployer's, `refs.md` every mention found, `respelled.md` what was changed), local to this machine and never committed; each kept file with its summary from step 4, the release's copy at `<work>/common/staging/v0.6.0/<file>`, to merge by hand in `<work>` and commit there if they want the release's change; each guide named, now in `common/reference/migrations/`; the verbatim hits, left as written; the hits the fourth command still finds in root documents, searched again now that the update has replaced the ones it owns; and the smells: the summary line, and each `[SMELL S22]` line printed above it, a `public/` leaf reported for spelling a `common/` path (a respelled leaf now does), which is the user's to reword as the tool's name. The user walks `git -C <path> diff <the commit in base.txt> migrate/v0.6.0`, and the same in the private repository.

**Check**: the user has the branch names and the list above.

**Run** (the user's to run, in each repository, with their own branch checked out at `<path>`. Do not merge unasked: run these only when the user has told you, in so many words, to run the merge)

```
git -C <path> merge --no-edit migrate/v0.6.0
[ -e <path>/private/.git ] && git -C <path>/private merge --no-edit migrate/v0.6.0
```

**Check**: `git -C <path> branch --no-merged HEAD --list migrate/v0.6.0` prints nothing, and so does the same in the private repository; `(cd <path> && common/scripts/ac³ registry show)` prints what step 7 showed; `(cd <path> && bash common/scripts/cure.sh)` ends with the fail count step 8 gave.

**Run** (only once both have merged and the kept files are dealt with, since the release's copies of them go with the worktree: the worktrees removed, the private one first, then the branches)

```
[ -e <path>/private/.git ] && git -C <path>/private worktree remove <work>/private && git -C <path>/private branch -d migrate/v0.6.0
git -C <path> worktree remove <work> && git -C <path> branch -d migrate/v0.6.0
```

**Check**: `<work>` no longer exists; `git -C <path> branch --list migrate/v0.6.0` prints nothing, and so does the same in the private repository. Git refuses to remove a worktree holding uncommitted work, and to delete a branch that has not been merged: either refusal is the user's to settle, never forced here. The scratch directory is the user's to delete.

## If the user does not go ahead

The migration can be abandoned after any step, up to the merge: both worktrees are removed and both branches deleted. The user's checkout has nothing to go back from, since no step wrote to it.

**Run** (the starting points kept in the scratch directory for the check; then the private worktree and the instance's, with whatever is half-made in them, and the branches, with `-D` because they were never merged. Before step 2 there is nothing to remove, and these lines do nothing)

```
rm -f base.txt base-private.txt; for f in base.txt base-private.txt; do [ -f <work>/common/staging/$f ] && cp <work>/common/staging/$f .; done
[ -e <work>/private/.git ] && git -C <path>/private worktree remove --force <work>/private && git -C <path>/private branch -D migrate/v0.6.0
[ -e <work>/.git ] && git -C <path> worktree remove --force <work> && git -C <path> branch -D migrate/v0.6.0
```

**Check** (the user's checkout as it was: the same commit and branch in each repository, nothing changed in either, and nothing of the migration left)

```
[ -f base.txt ] && printf '%s %s\n' "$(git -C <path> rev-parse HEAD)" "$(git -C <path> branch --show-current)" | diff - base.txt
[ -f base-private.txt ] && printf '%s %s\n' "$(git -C <path>/private rev-parse HEAD)" "$(git -C <path>/private branch --show-current)" | diff - base-private.txt
git -C <path> status --short; git -C <path> branch --list migrate/v0.6.0
[ -e <path>/private/.git ] && { git -C <path>/private status --short; git -C <path>/private branch --list migrate/v0.6.0; }
[ -e <work> ] && echo "<work> is still there"
```

These print nothing. The user was free to work in their checkout meanwhile: a commit or a change of their own shows here as theirs, and is left alone. The scratch directory is the user's to delete.
