#!/bin/bash
# deploy-smoke.sh — this repository's gate for the deployer: it deploys throwaway
# instances from the COMMITTED tree, lints them, updates one, proves the refusals, that a
# fresh instance is a git repository and that an update asks for one, lints every worked
# example as of its snapshot date, runs tests/check.sh, the scripts' own
# check over the fixture tree, updates instances of the last release through the move
# rule onto the common directory, adopts modules into instances and updates over them, and
# proves the reference branch's ledger and copied guides, proves the registry is made at install,
# recorded in by an adoption and left alone by every update, stages a release's tree into the
# staging directory without touching the rest of an instance, and proves that an archive of a
# tagged commit names its release from its own stamp, whatever it is called.
#
# Usage: bash tests/tools/deploy-smoke.sh   (from anywhere; no arguments)
#
# Prints one [ OK ] / [FAIL] line per assertion ([WARN] and [INFO] never count) and
# exits with the number of fails. Never copied into an instance. Its temporary
# directories are removed on exit. A case inside $( ) or <( ) gives its patterns the leading
# parenthesis: bash before 5.2 misparses one without it.

REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
cd "$REPO" || exit 1

FAIL=0
ok()   { printf '[ OK ] %s\n' "$1"; }
fail() { printf '[FAIL] %s\n' "$1"; FAIL=$((FAIL + 1)); }
warn() { printf '[WARN] %s\n' "$1"; }
info() { printf '[INFO] %s\n' "$1"; }
check() { if eval "$2"; then ok "$1"; else fail "$1"; fi; }   # check <label> <condition>

TMP=$(mktemp -d "${TMPDIR:-/tmp}/deploy-smoke.XXXXXX") || { echo "cannot create a temporary directory" >&2; exit 1; }
trap 'rm -rf "$TMP"' EXIT
SRC="$TMP/src" CONF="$TMP/my.conf" INIT="$TMP/src/init.sh"
. "$REPO/scripts/lib-python.sh"
find_python   # PY_EXE, for json_ok; empty where there is none
# the two answers every install of this source is given, for the registry
WS=(--designation QLF --workspace Quillfeather)

# The placeholder residue of an instance, as init.sh defines it: inside the trees any
# brace pair at all; in the root documents, which name the syntax in prose, a {{ that
# opens a name. templates/ keeps its placeholders on purpose.
residue() {
  (
    cd "$1" || exit 1
    for t in public private; do [ -d "$t" ] && grep -rlE --exclude-dir=.git '\{\{|\}\}' "$t"; done
    grep -rlE '\{\{[A-Za-z]' --exclude-dir=templates --exclude-dir=public --exclude-dir=private \
      --exclude-dir=.git .
  )
}
# a digest of every file under a directory, to prove a run wrote nothing
tree_digest() { (cd "$1" && find . -type f ! -path './private/.git/*' -print0 | LC_ALL=C sort -z | xargs -0 sha256sum | sha256sum); }
# The editor reads its workspace and settings files as JSON with comments, so a full-line
# // comment is stripped before the strict parse.
json_ok() {
  if [ -n "$PY_EXE" ]; then
    "$PY_EXE" -I -c 'import json,re,sys; json.loads(re.sub(r"^[ \t]*//.*$", "", open(sys.argv[1], encoding="utf-8").read(), flags=re.M))' "$1"
  elif command -v node >/dev/null 2>&1; then
    node -e 'JSON.parse(require("fs").readFileSync(process.argv[1], "utf8").replace(/^[ \t]*\/\/.*$/mg, ""))' "$1"
  else
    return 2
  fi
}

echo "== deploy smoke — $(date '+%Y-%m-%d %H:%M') =="

# -- 1. the committed tree is the source -------------------------------------------------
[ -n "$(git status --porcelain)" ] && warn "the worktree is dirty; the smoke proves HEAD, not the worktree"
mkdir -p "$SRC" && git archive HEAD | tar -x -C "$SRC"
check "git archive of HEAD extracted as the source" '[ -f "$INIT" ] && [ -f "$SRC/blueprint/AGENTS.md" ]'
# The archive fills in the release stamp, naming HEAD's tags when it has any. Every section
# but 23 proves the source as a checkout holds it, so the stamp goes back to its committed
# placeholder and the smoke reads the same whether or not HEAD is tagged; 23 proves the stamp.
check "the archive filled in the release stamp RELEASE" \
  '[ -f "$SRC/RELEASE" ] && ! cmp -s <(git show HEAD:RELEASE) "$SRC/RELEASE" && ! grep -q "\$Format:" "$SRC/RELEASE"'
git show HEAD:RELEASE > "$SRC/RELEASE"

# -- 2. deploy -------------------------------------------------------------------------------
# PRIVATE_SCOPES and ORCH_BUDGET are dropped so the deployer has to derive them.
sed -e 's/^CATALOGS=.*/CATALOGS="products projects"/' -e '/^PRIVATE_SCOPES=/d' -e '/^ORCH_BUDGET=/d' \
  "$REPO/blueprint/common/.conf.example" > "$CONF"
I1="$TMP/instance"
out=$(bash "$INIT" --from "$SRC" --target "$I1" --conf "$CONF" "${WS[@]}" --name Example 2>&1); rc=$?
printf '%s\n' "$out" | sed 's/^/       /'
check "install exits 0" '[ $rc -eq 0 ]'
check "install reports done: <target>" 'printf "%s\n" "$out" | grep -q "^done: $I1\$"'

# -- 3. the instance -----------------------------------------------------------------------
left=$(residue "$I1")
check "no placeholder outside templates/${left:+ (left: $(printf '%s' "$left" | tr '\n' ' '))}" '[ -z "$left" ]'
check "public/products/ and public/projects/ exist, public/catalog/ does not" \
  '[ -f "$I1/public/products/.index.md" ] && [ -f "$I1/public/projects/.index.md" ] && [ ! -e "$I1/public/catalog" ]'
check "private/products/ and private/projects/ exist, private/catalog/ does not" \
  '[ -f "$I1/private/products/.index.md" ] && [ -f "$I1/private/projects/.index.md" ] && [ ! -e "$I1/private/catalog" ]'
check "private/ is a repository of its own" '[ -d "$I1/private/.git" ]'
unborn() {   # unborn <dir>: the root of a repository on main, with no commit and nothing staged
  [ -d "$1/.git" ] && [ "$(git -C "$1" symbolic-ref HEAD)" = refs/heads/main ] \
    && ! git -C "$1" rev-parse -q --verify HEAD >/dev/null && [ -z "$(git -C "$1" ls-files)" ]
}
check "the instance is a repository on main with no commit and nothing staged, and so is private/" \
  'printf "%s\n" "$out" | grep -qx "repository: initialised on main" && unborn "$I1" && unborn "$I1/private"'
if [ -f "$I1/Example.code-workspace" ]; then
  json_ok "$I1/Example.code-workspace"; jrc=$?
  if [ $jrc -eq 2 ]; then info "no JSON parser: Example.code-workspace not parsed"
  else check "Example.code-workspace parses as JSON" '[ $jrc -eq 0 ]'; fi
  check "the workspace holds the tree and ./private, no sibling" \
    'grep -c "\"path\":" "$I1/Example.code-workspace" | grep -q "^2$" && ! grep -q "\.\./" "$I1/Example.code-workspace"'
else
  fail "Example.code-workspace exists"
fi
check ".vscode/extensions.json and settings.json present" \
  '[ -f "$I1/.vscode/extensions.json" ] && [ -f "$I1/.vscode/settings.json" ]'
ncore=$(sed '1,/^$/d' "$I1/common/.agentcontext" 2>/dev/null | grep -c .)
check "common/.agentcontext names ref=working-tree and lists $ncore core files (at least 20)" \
  'grep -q "^ref=working-tree$" "$I1/common/.agentcontext" && [ "$ncore" -ge 20 ]'
check ".gitignore names /private/ and /.conf" \
  'grep -q "^/private/$" "$I1/.gitignore" && grep -q "^/\.conf$" "$I1/.gitignore"'
check ".conf gained the derived PRIVATE_SCOPES and ORCH_BUDGET" \
  'grep -q "^PRIVATE_SCOPES=\"products projects journal\"$" "$I1/.conf" && grep -q "^ORCH_BUDGET=full$" "$I1/.conf"'
check "README.md is the reader page, named after the instance, with no placeholder left" \
  '[ -f "$I1/README.md" ] && [ "$(head -n 1 "$I1/README.md")" = "# Example" ] && ! grep -q "{{" "$I1/README.md"'
check "README.md is listed in the manifest as a core file" 'grep -q "  README.md$" "$I1/common/.agentcontext"'
check "no tests/ directory and no MIGRATE.md are laid into an instance" '[ ! -e "$I1/tests" ] && [ ! -e "$I1/MIGRATE.md" ]'
check "the release stamp is never laid into an instance: no RELEASE at its root or under common/" \
  '[ ! -e "$I1/RELEASE" ] && [ -z "$(find "$I1/common" -name RELEASE)" ]'
root1=$(ls -A "$I1" | LC_ALL=C sort | tr '\n' ' ')   # the fresh root, judged in section 18

REG=common/registry.xml
check "the install makes the registry and reports it: registry: QLF Quillfeather" \
  'printf "%s\n" "$out" | grep -qx "registry: QLF Quillfeather" && [ -f "$I1/$REG" ]'
out=$(cd "$I1/public" && "$I1/common/scripts/ac³" registry show 2>&1); rc=$?
check "the instance's own ac³ reads it back from inside the tree: the workspace, assigned by the .conf's MY_NAME" \
  '[ $rc -eq 0 ] && [ "$(printf "%s\n" "$out" | sed "s/, 20[0-9TZ:-]*\$//")" = "$(printf "workspace  QLF  Quillfeather\n  assigned by Sam Example\nmodules: none\nprojects: none")" ]'
check "the registry is in no manifest, and the command that writes it is" \
  '! grep -q "  $REG\$" "$I1/common/.agentcontext" && grep -q "  common/scripts/ac³\$" "$I1/common/.agentcontext" && grep -q "  common/scripts/ac3-py/__main__.py\$" "$I1/common/.agentcontext"'
"$I1/common/scripts/ac³" registry add-project --root "$I1" --id TIL --name Tillwright > /dev/null   # the instance's own from here on
reg1=$(sha256sum < "$I1/$REG")

# -- 4. the instance lints clean ----------------------------------------------------------------
cure=$(bash "$I1/common/scripts/cure.sh" --root "$I1" 2>&1); crc=$?
info "cure: $(printf '%s\n' "$cure" | grep '^== VERDICT')"
check "cure.sh reports 0 fails on the instance" '[ $crc -eq 0 ]'
smell=$(bash "$I1/common/scripts/smell.sh" --root "$I1" --quiet 2>&1); src=$?
info "smell: $(printf '%s\n' "$smell" | grep '^== SUMMARY')"
if [ $src -eq 0 ]; then ok "smell.sh reports 0 smells on the instance"
else warn "smell.sh reports $src smell(s):"; bash "$I1/common/scripts/smell.sh" --root "$I1" | grep '^\[SMELL'; fi

# -- 5. an update from the same source changes nothing --------------------------------------------
out=$(bash "$INIT" --update --target "$I1" --from "$SRC" 2>&1); rc=$?
check "update from the same source: 0 moved, 0 replaced, 0 kept, 0 added, 0 removed-upstream" \
  '[ $rc -eq 0 ] && printf "%s\n" "$out" | grep -q "^update: 0 moved, 0 replaced, 0 kept, 0 added, 0 removed-upstream$"'
check "the update neither writes nor reports the registry the user has recorded a project in" \
  '[ "$(sha256sum < "$I1/$REG")" = "$reg1" ] && ! printf "%s\n" "$out" | grep -qi registry'

# -- 6. a local edit is kept; a dry run writes nothing ----------------------------------------------
printf '%s\n' "A local note." >> "$I1/common/rules/branch-grammar.md"
edited=$(sha256sum < "$I1/common/rules/branch-grammar.md")
out=$(bash "$INIT" --update --target "$I1" --from "$SRC" 2>&1); rc=$?
report=$(printf '%s\n' "$out" | grep '^update: ')
check "a locally edited core file is reported kept, exactly once" \
  '[ $rc -eq 0 ] && [ "$report" = "update: 0 moved, 0 replaced, 1 kept, 0 added, 0 removed-upstream" ] && printf "%s\n" "$out" | grep -q "^kept common/rules/branch-grammar.md (changed locally)$"'
check "the kept file is unchanged" '[ "$(sha256sum < "$I1/common/rules/branch-grammar.md")" = "$edited" ]'
before=$(tree_digest "$I1")
out=$(bash "$INIT" --update --target "$I1" --from "$SRC" --dry-run 2>&1); rc=$?
check "--dry-run prints the same report" '[ $rc -eq 0 ] && [ "$(printf "%s\n" "$out" | grep "^update: ")" = "$report" ]'
check "--dry-run writes nothing" '[ "$(tree_digest "$I1")" = "$before" ]'

# -- 7. no private tree -------------------------------------------------------------------------------
I2="$TMP/instance2"
out=$(bash "$INIT" --from "$SRC" --target "$I2" --conf "$CONF" "${WS[@]}" --no-private 2>&1); rc=$?
check "--no-private installs, with no private/ directory" '[ $rc -eq 0 ] && [ -d "$I2/public" ] && [ ! -e "$I2/private" ]'
bash "$I2/common/scripts/cure.sh" --root "$I2" >/dev/null 2>&1; crc=$?
check "cure.sh reports 0 fails on the instance without a private tree" '[ $crc -eq 0 ]'

# -- 8. an adapter without a payload refuses ---------------------------------------------------------------
STUB=""
for d in "$SRC"/adapters/*/; do
  [ -d "$d" ] || continue
  [ -n "$(find "${d}payload" -type f ! -path "${d}payload/README.md" 2>/dev/null)" ] && continue
  STUB=${d%/}; STUB=${STUB##*/}; break
done
[ -n "$STUB" ] || STUB=no-such-adapter
I3="$TMP/instance3"
err=$(bash "$INIT" --from "$SRC" --target "$I3" --conf "$CONF" "${WS[@]}" --adapter "$STUB" 2>&1 >/dev/null); rc=$?
check "--adapter $STUB refuses with exit 2, naming it and listing the adapters" \
  '[ $rc -eq 2 ] && printf "%s\n" "$err" | grep -q "adapter .$STUB. has no payload in this release" && printf "%s\n" "$err" | grep -qE "(stub|written)$"'
check "nothing written at the refused target" '[ ! -e "$I3" ]'

# -- 9. the other refusals ---------------------------------------------------------------------------------
I4="$TMP/instance4"
mkdir -p "$I4" && printf 'x\n' > "$I4/notes.txt"
err=$(bash "$INIT" --from "$SRC" --target "$I4" --conf "$CONF" "${WS[@]}" 2>&1 >/dev/null); rc=$?
check "a non-empty target refuses with exit 2" \
  '[ $rc -eq 2 ] && printf "%s\n" "$err" | grep -q "target is not empty" && [ "$(ls -A "$I4")" = notes.txt ]'
grep -v '^CATALOGS=' "$CONF" > "$TMP/bad.conf"
I5="$TMP/instance5"
err=$(bash "$INIT" --from "$SRC" --target "$I5" --conf "$TMP/bad.conf" "${WS[@]}" 2>&1 >/dev/null); rc=$?
check "a .conf without CATALOGS refuses with exit 2, naming the key" \
  '[ $rc -eq 2 ] && printf "%s\n" "$err" | grep -q "missing key CATALOGS" && [ ! -e "$I5" ]'
err=$(bash "$INIT" --from "$SRC" --target "$I5" --conf "$CONF" --designation QLF 2>&1 >/dev/null); rc=$?
check "an install without both answers for the registry refuses with exit 2, in one line naming the two flags" \
  '[ $rc -eq 2 ] && [ "$(printf "%s\n" "$err" | wc -l)" -eq 1 ] && printf "%s\n" "$err" | grep -q "^init.sh: an install needs --designation <ABC> and --workspace" && [ ! -e "$I5" ]'
err=$(bash "$INIT" --from "$SRC" --target "$I5" --conf "$CONF" --designation Qlf --workspace Quillfeather 2>&1 >/dev/null); rc=$?
check "a designation that is not three capitals refuses with exit 2, in the command's own words" \
  '[ $rc -eq 2 ] && [ "$(printf "%s\n" "$err" | wc -l)" -eq 1 ] && printf "%s\n" "$err" | grep -q "^init.sh: .*designation is .Qlf., not three capitals" && [ ! -e "$I5" ]'
out=$(bash "$INIT" --from "$SRC" --target "$I5" --conf "$CONF" "${WS[@]}" --dry-run 2>&1); rc=$?
check "an install's --dry-run lists the registry among what it would write, and writes nothing" \
  '[ $rc -eq 0 ] && printf "%s\n" "$out" | grep -qx "would write $I5/$REG" && [ ! -e "$I5" ]'
check "it says the repositories it would initialise" \
  '[ "$(printf "%s\n" "$out" | grep -cxE "(repository: would be initialised on main|private: would be initialised)")" -eq 2 ]'
# A tree kept inside a larger repository is part of it: no repository of its own is made.
O="$TMP/outer"; mkdir -p "$O" && git -C "$O" init -q
want="repository: none initialised, the tree is inside the work tree of $(git -C "$O" rev-parse --show-toplevel)"
out=$(bash "$INIT" --from "$SRC" --target "$O/docs/tree" --conf "$CONF" "${WS[@]}" --dry-run 2>&1)
check "an install's --dry-run into a directory inside another work tree says it would initialise none" \
  'printf "%s\n" "$out" | grep -qxF "$want" && [ ! -e "$O/docs" ]'
out=$(bash "$INIT" --from "$SRC" --target "$O/docs/tree" --conf "$CONF" "${WS[@]}" 2>&1); rc=$?
check "the install there initialises none and names the work tree, and private/ is still its own repository" \
  '[ $rc -eq 0 ] && printf "%s\n" "$out" | grep -qxF "$want" && [ ! -e "$O/docs/tree/.git" ] && unborn "$O/docs/tree/private"'
out=$(bash "$INIT" --update --target "$O/docs/tree" --from "$SRC" 2>&1); rc=$?
check "an update of the tree inside that repository runs" '[ $rc -eq 0 ]'
# An instance that is in no repository: the update has nothing to be read or undone in.
I5N="$TMP/instance5n"
cp -R "$I2" "$I5N" && rm -rf "$I5N/.git"
before=$(tree_digest "$I5N") refused=""
for mode in "" --stage --dry-run; do
  err=$(bash "$INIT" --update --target "$I5N" --from "$SRC" $mode 2>&1 >/dev/null); rc=$?
  [ $rc -eq 2 ] && [ "$(printf '%s\n' "$err" | wc -l)" -eq 1 ] && printf '%s\n' "$err" | grep -q "^init.sh: $I5N is not in a git repository: .*git init -b main" \
    || refused+="--update${mode:+ $mode}(rc=$rc) "
done
check "--update, with --stage and --dry-run too, refuses an instance in no git repository, in one line saying what to do${refused:+ (not: $refused)}" \
  '[ -z "$refused" ] && [ "$(tree_digest "$I5N")" = "$before" ]'
out=$(bash "$INIT" --adopt codebase --target "$I5N" --from "$SRC" 2>&1); rc=$?
check "--adopt asks for no repository" '[ $rc -eq 0 ]'
err=$(bash "$INIT" --update --target "$I5" --from "$SRC" 2>&1 >/dev/null); rc=$?
check "--update on a directory with no .agentcontext refuses with exit 2" \
  '[ $rc -eq 2 ] && printf "%s\n" "$err" | grep -q "no .agentcontext at target"'
# A machine with no working Python: three stand-ins that fail the version test, first on PATH,
# so python, python3 and py are each found and each passed over, whatever this machine has.
NOPY="$TMP/nopy"
mkdir -p "$NOPY"
for p in python python3 py; do printf '#!/bin/sh\nexit 1\n' > "$NOPY/$p"; chmod +x "$NOPY/$p"; done
I5P="$TMP/instance5p"
err=$(PATH="$NOPY:$PATH" bash "$INIT" --from "$SRC" --target "$I5P" --conf "$CONF" "${WS[@]}" 2>&1 >/dev/null); rc=$?
check "an install on a machine with no working Python refuses with exit 2, in one line, and writes nothing" \
  '[ $rc -eq 2 ] && [ "$(printf "%s\n" "$err" | wc -l)" -eq 1 ] && printf "%s\n" "$err" | grep -q "^init.sh: no working Python 3.9 or later" && [ ! -e "$I5P" ]'
before=$(tree_digest "$I1")
err=$(PATH="$NOPY:$PATH" bash "$INIT" --update --target "$I1" --from "$SRC" 2>&1 >/dev/null); rc=$?
check "an update there refuses with the same line and leaves the instance as it was" \
  '[ $rc -eq 2 ] && printf "%s\n" "$err" | grep -q "^init.sh: no working Python 3.9 or later" && [ "$before" = "$(tree_digest "$I1")" ]'

# -- 10. the first adapter with a payload lays down, and boots -------------------------------------------
# No harness is spelled here: the adapter is the first directory whose payload holds a file
# other than its README, and every assertion is derived from that payload.
ADP=""
for d in "$SRC"/adapters/*/; do
  [ -d "$d" ] || continue
  [ -n "$(find "${d}payload" -type f ! -path "${d}payload/README.md" 2>/dev/null)" ] || continue
  ADP=${d%/}; ADP=${ADP##*/}; break
done
if [ -z "$ADP" ]; then
  info "no adapter has a payload: adapter step not run"
else
  PAY="$SRC/adapters/$ADP/payload"
  I6="$TMP/instance6"
  out=$(bash "$INIT" --from "$SRC" --target "$I6" --conf "$CONF" "${WS[@]}" --adapter "$ADP" 2>&1); rc=$?
  check "--adapter $ADP installs, exit 0" '[ $rc -eq 0 ] && printf "%s\n" "$out" | grep -q "^done: $I6\$"'
  root6=$(ls -A "$I6" | LC_ALL=C sort | tr '\n' ' ')   # the fresh root, judged in section 18
  mapfile -t pfiles < <(cd "$PAY" && find . -type f | sed 's|^\./||' | grep -v '^README\.md$' | LC_ALL=C sort)
  missing=""
  for f in "${pfiles[@]}"; do cmp -s "$PAY/$f" "$I6/$f" || missing+="$f "; done
  check "all ${#pfiles[@]} payload files laid down byte for byte${missing:+ (missing or changed: $missing)}" '[ -z "$missing" ]'
  check "the payload README is not laid down" '! cmp -s "$PAY/README.md" "$I6/README.md" 2>/dev/null'
  imports=$(cd "$I6" && for f in *.md; do [ "$(cat "$f")" = "@AGENTS.md" ] && printf '%s ' "$f"; done)
  check "a root instruction file is the one line @AGENTS.md (${imports:-none})" '[ -n "$imports" ]'
  jbad="" jn=0
  for f in "${pfiles[@]}"; do
    case "$f" in *.json) ;; *) continue ;; esac
    json_ok "$I6/$f"; jrc=$?
    [ $jrc -eq 2 ] && { info "no JSON parser: $f not parsed"; continue; }
    jn=$((jn + 1)); [ $jrc -eq 0 ] || jbad+="$f "
  done
  check "$jn payload JSON file(s) parse${jbad:+ (bad: $jbad)}" '[ -z "$jbad" ]'
  mapfile -t hooks < <(cd "$I6" && for f in "${pfiles[@]}"; do case "$f" in (*.json) grep -oE '[A-Za-z0-9_./-]*hooks/[A-Za-z0-9_-]+\.sh' "$f" ;; esac; done | sed 's|^.*/\([^/]*/hooks/\)|\1|' | LC_ALL=C sort -u)
  hmiss=""
  for h in "${hooks[@]}"; do [ -f "$I6/$h" ] || hmiss+="$h "; done
  check "the ${#hooks[@]} hook scripts the settings register are present (expected 6)${hmiss:+ (missing: $hmiss)}" \
    '[ ${#hooks[@]} -eq 6 ] && [ -z "$hmiss" ]'
  mlist=$(sed '1,/^$/d' "$I6/common/.agentcontext" 2>/dev/null | awk '{print $2}')
  mmiss=""
  for f in "${pfiles[@]}"; do printf '%s\n' "$mlist" | grep -qF -- "$f" || mmiss+="$f "; done
  check "common/.agentcontext carries adapter=$ADP and lists every payload file${mmiss:+ (unlisted: $mmiss)}" \
    'grep -q "^adapter=$ADP\$" "$I6/common/.agentcontext" && [ -z "$mmiss" ]'
  bash "$I6/common/scripts/cure.sh" --root "$I6" >/dev/null 2>&1; crc=$?
  check "cure.sh reports 0 fails on the instance with the adapter" '[ $crc -eq 0 ]'

  # the headless boot: the adapter's own boot check, when it ships one (exit 3 = not run)
  BOOT="$SRC/adapters/$ADP/boot-check.sh"
  if [ ! -f "$BOOT" ]; then
    info "headless boot not run: adapter $ADP ships no boot-check.sh"
  else
    boot=$(bash "$BOOT" "$I6" 2>&1); brc=$?
    if [ $brc -eq 3 ]; then
      info "headless boot not run: $(printf '%s' "$boot" | head -n 1)"
    else
      printf '%s\n' "$boot" | sed 's/^/       /'
      check "headless boot: the session start context reached the session" '[ $brc -eq 0 ]'
    fi
  fi
fi

# -- 11. every worked example lints clean ------------------------------------------------------------------
# An example is a deployed instance committed under examples/: any directory there holding a
# .conf. The repository's own scripts lint it, and it carries no placeholder outside templates/.
nex=0
for ex in "$SRC"/examples/*/; do
  [ -f "${ex}.conf" ] || continue
  ex=${ex%/}; name=${ex##*/}; nex=$((nex + 1))
  bash "$SRC/scripts/cure.sh" --root "$ex" >/dev/null 2>&1; crc=$?
  check "example $name: cure.sh reports 0 fails" '[ $crc -eq 0 ]'
  # An example is a snapshot: the calendar smells (S01, S21) are judged as of the day its
  # manifest was last written, so the lint is the same on any day.
  # The manifest sits under common/; an example laid before the common directory kept it at the root.
  man="$ex/common/.agentcontext"; [ -f "$man" ] || man="$ex/.agentcontext"
  asof=$(sed -n 's/^updated=//p' "$man" 2>/dev/null | head -n 1)
  [ -n "$asof" ] || asof=$(sed -n 's/^installed=//p' "$man" 2>/dev/null | head -n 1)
  check "example $name: its manifest names the snapshot date (${asof:-none})" '[ -n "$asof" ]'
  smells=$(bash "$SRC/scripts/smell.sh" --root "$ex" ${asof:+--today "$asof"} 2>/dev/null | grep '^\[SMELL ' || true)
  check "example $name: smell.sh reports 0 smells as of its snapshot date ${asof:-today}${smells:+ ($(printf '%s\n' "$smells" | head -n 1))}" '[ -z "$smells" ]'
  left=$(grep -rlE '\{\{[A-Za-z]' --exclude-dir=.git "$ex" | grep -v /templates/)
  check "example $name: no placeholder outside templates/${left:+ (left: $(printf '%s' "$left" | tr '\n' ' '))}" '[ -z "$left" ]'
done
[ $nex -eq 0 ] && info "no example holds a .conf: example step not run"

# -- 12. every example code map regenerates without drift ------------------------------------------------
# A generated code map's .agent names the command that wrote it, as run from the repository
# root; that command with --check, run from the source's root, must report no drift. The
# module's own reproducibility check runs beside it.
PY=""
for p in python3 python py; do
  if "$p" -c 'import sys; sys.exit(0 if sys.version_info >= (3, 10) else 1)' >/dev/null 2>&1; then PY=$p; break; fi
done
if [ -z "$PY" ]; then
  info "no Python 3.10+: code-map step not run"
else
  ncb=0
  for agent in "$SRC"/examples/*/public/*/*/codebase/.agent; do
    [ -f "$agent" ] || continue
    tier=${agent#"$SRC"/}; tier=${tier%/.agent}; ncb=$((ncb + 1))
    cmd=$(sed -n 's|^ *python[0-9]* \(modules/codebase/codebase\.py .*\)$|\1|p' "$agent" | head -n 1)
    if [ -z "$cmd" ]; then fail "code map $tier: its .agent names a codebase.py command"; continue; fi
    out=$(cd "$SRC" && "$PY" $cmd --check 2>&1); rc=$?
    drift=$(printf '%s\n' "$out" | grep -E '^\[FAIL\]' | head -n 3 | tr '\n' ' ')
    check "code map $tier: --check reports no drift${drift:+ ($drift)}" '[ $rc -eq 0 ]'
  done
  [ $ncb -eq 0 ] && info "no example carries a code map: code-map drift not checked"
  out=$(PYTHON=$PY bash "$SRC/modules/codebase/check.sh" 2>&1); rc=$?
  check "modules/codebase/check.sh reports 0 fails${rc:+ ($(printf '%s\n' "$out" | tail -n 1))}" '[ $rc -eq 0 ]'
fi

# -- 13. the change-log module is the workflow this repository runs ---------------------------------------
# modules/change-log/post-merge.yml is the one source; .github/workflows/post-merge.yml is its copy.
if cmp -s "$SRC/modules/change-log/post-merge.yml" "$SRC/.github/workflows/post-merge.yml"; then same=1; else same=0; fi
check "the change-log module's workflow and .github/workflows/post-merge.yml are identical" '[ $same -eq 1 ]'

# -- 14. the graphify module: its own check, and homing a repository beside a deployed instance -----------
# The module's check proves the script end to end over a stand-in graphify. Here, on the first
# instance, home links a copy of the example repository into graphs/<slug>/live/, the instance
# still lints, and the workspace the deployer wrote hides the two tooling paths.
out=$(bash "$SRC/modules/graphify/check.sh" 2>&1); rc=$?
check "modules/graphify/check.sh reports 0 fails${rc:+ ($(printf '%s\n' "$out" | tail -n 1))}" '[ $rc -eq 0 ]'
cp -R "$SRC/examples/tillwright" "$TMP/tillwright"
mkdir -p "$I1/common/modules" && cp -R "$SRC/modules/graphify" "$I1/common/modules/graphify"
printf '%s\n' 'GRAPHS="tillwright=../tillwright"' >> "$I1/.conf"
out=$(cd "$I1" && bash common/modules/graphify/graphs.sh home tillwright 2>&1); rc=$?
check "graphify home on the instance exits 0${rc:+ ($(printf '%s\n' "$out" | grep -E '^\[FAIL\]|^refused' | head -n 1))}" '[ $rc -eq 0 ]'
check "graphify-out in the repository links into the instance's graphs/tillwright/live/" \
  '[ -L "$TMP/tillwright/graphify-out" ] && [ "$(cd "$TMP/tillwright/graphify-out" && pwd -P)" = "$(cd "$I1/graphs/tillwright/live" && pwd -P)" ]'
check "the instance's .gitignore keeps graphs/*/graph.json and ignores the rest" \
  'grep -qx "graphs/\*/\*" "$I1/.gitignore" && grep -qx "!graphs/\*/graph.json" "$I1/.gitignore" && grep -qx "/private/" "$I1/.gitignore"'
out=$(cd "$I1" && bash common/scripts/cure.sh --fast 2>&1); rc=$?
check "the homed instance lints with 0 fails${rc:+ ($(printf '%s\n' "$out" | grep -E '^\[FAIL\]' | head -n 1))}" '[ $rc -eq 0 ]'
check "the deployed workspace hides graphify-out and .graphifyignore" \
  'grep -q "\"\*\*/graphify-out\": true" "$I1/Example.code-workspace" && grep -q "\"\*\*/.graphifyignore\": true" "$I1/Example.code-workspace"'

# -- 15. the context-retention module: its own check, and init on a deployed instance with a throwaway HOME --
# The module's check proves the script in a throwaway HOME with two fake projects. Here, on the first
# instance, init with the excludes question answered no writes the identity and the map and nothing
# to git; the instance still lints; the workspace hides the file; and no identity file is anywhere in
# the committed tree, which the deployer never writes one into.
out=$(bash "$SRC/modules/context-retention/check.sh" 2>&1); rc=$?
check "modules/context-retention/check.sh reports 0 fails${rc:+ ($(printf '%s\n' "$out" | tail -n 1))}" '[ $rc -eq 0 ]'
mkdir -p "$I1/common/modules" && cp -R "$SRC/modules/context-retention" "$I1/common/modules/context-retention"
H="$TMP/home"; mkdir -p "$H"
out=$(cd "$I1" && HOME="$H" XDG_CONFIG_HOME= bash common/modules/context-retention/meta.sh init --no 2>&1 < /dev/null); rc=$?
check "retention init on the instance exits 0 and writes .agents/.id.meta there${rc:+ ($(printf '%s\n' "$out" | grep -E '^\[FAIL\]|^refused|^usage' | head -n 1))}" \
  '[ $rc -eq 0 ] && [ -f "$I1/.agents/.id.meta" ]'
check "the identity is the closed shape, id=<slug>-<6 hex>, name= and created=, with no path" \
  '[ "$(cut -d= -f1 "$I1/.agents/.id.meta" | tr "\n" " ")" = "id name created " ] && grep -qE "^id=[a-z0-9-]+-[0-9a-f]{6}$" "$I1/.agents/.id.meta" && ! grep -q "/" "$I1/.agents/.id.meta"'
check "the no answer wrote nothing to git: no global configuration, no excludes file in the throwaway HOME" \
  '[ ! -f "$H/.gitconfig" ] && [ ! -e "$H/.config/git" ]'
check "the map in the throwaway HOME records the instance by id and path" \
  '[ -f "$H/.config/agentcontext/projects" ] && grep -q "^$(sed -n "s/^id=//p" "$I1/.agents/.id.meta")	" "$H/.config/agentcontext/projects"'
out=$(cd "$I1" && HOME="$H" XDG_CONFIG_HOME= bash common/modules/context-retention/meta.sh check 2>&1 < /dev/null); rc=$?
check "retention check on the instance: 0 fails, the instance current" '[ $rc -eq 0 ] && printf "%s\n" "$out" | grep -q "^\[ OK \] .*: .* at "'
out=$(cd "$I1" && bash common/scripts/cure.sh --fast 2>&1); rc=$?
check "the instance with an identity lints with 0 fails${rc:+ ($(printf '%s\n' "$out" | grep -E '^\[FAIL\]' | head -n 1))}" '[ $rc -eq 0 ]'
check "the deployed workspace hides **/.agents/.id.meta" 'grep -q "\"\*\*/.agents/.id.meta\": true" "$I1/Example.code-workspace"'
check "no identity file anywhere in the committed tree, and the deployer wrote none into a fresh instance" \
  '! git ls-files | grep -q "\.id\.meta$" && [ -z "$(find "$SRC" -name .id.meta)" ] && [ ! -e "$I6/.agents/.id.meta" ]'


# -- 16. the run-sheet's pinned release ships every path it names -------------------------------------------
# SETUP.md names one release and reads every file out of that release's archive; README.md's
# prompt fetches the same release's SETUP.md. A path the sheet names must exist in the release
# it pins: in the tag when it has been cut, in HEAD before it is (the tag is cut from HEAD).
# MIGRATE.md, the migration sheet, pins the same release and reads out of the same archive.
PIN=$(sed -n 's/^The pinned release is `\(v[0-9][0-9.]*\)`.*/\1/p' SETUP.md | head -n 1)
check "SETUP.md declares one pinned release${PIN:+ ($PIN)}" '[ -n "$PIN" ]'
MPIN=$(sed -n 's/^The pinned release is `\(v[0-9][0-9.]*\)`.*/\1/p' MIGRATE.md | head -n 1)
check "MIGRATE.md declares the same pinned release (found: ${MPIN:-none})" '[ -n "$MPIN" ] && [ "$MPIN" = "$PIN" ]'
others=$(grep -ohE 'AgentContext-[0-9]+\.[0-9]+\.[0-9]+|AgentContext/v[0-9]+\.[0-9]+\.[0-9]+|tags/v[0-9]+\.[0-9]+\.[0-9]+' README.md SETUP.md \
  | sed -E 's/.*[-/]v?//' | sort -u | tr '\n' ' ')
check "README.md and SETUP.md name no release but the pinned one (found: ${others:-none})" '[ "$others" = "${PIN#v} " ]'
others=$(grep -ohE 'AgentContext-[0-9]+\.[0-9]+\.[0-9]+|v[0-9]+\.[0-9]+\.[0-9]+' MIGRATE.md | sed -E 's/^(AgentContext-|v)//' | sort -u | tr '\n' ' ')
check "MIGRATE.md names no release but the pinned one (found: ${others:-none})" '[ "$others" = "${PIN#v} " ]'
if git rev-parse -q --verify "refs/tags/$PIN^{commit}" >/dev/null 2>&1; then REL="$PIN"; else REL=HEAD; info "$PIN is not tagged yet: its paths are checked against HEAD"; fi
missing=""
for p in $(grep -ohE "AgentContext-${PIN#v}/[A-Za-z0-9_./-]+" SETUP.md MIGRATE.md | sed "s|^AgentContext-${PIN#v}/||" | sort -u) \
         $(grep -ohE "AgentContext/$PIN/[A-Za-z0-9_./-]+" README.md | sed "s|^AgentContext/$PIN/||" | sort -u); do
  git ls-tree -r --name-only "$REL" -- "$p" | grep -q . || missing="$missing $p"
done
check "every path the run-sheet names under the pinned release exists in $REL${missing:+ (missing:$missing)}" '[ -z "$missing" ]'

# -- 17. the scripts against the fixture tree ----------------------------------------------------------------
# tests/check.sh runs cure.sh, smell.sh, find.sh and review.sh over tests/fixture/ and asserts
# every check fires on the file planted for it and nowhere else; a change to a check cannot
# land without the fixture that proves it. It runs from the archive, so HEAD is what is proved.
# Its stdin is held open and never written, as a backgrounded shell's can be: a script that
# reads stdin when it was handed no file hangs there, and the timeout turns that into a fail.
# The open end is a process substitution on its own descriptor, killed afterwards, so the check
# takes its own time rather than the sleep's (a pipeline would wait for every member).
exec 3< <(exec sleep 300); held=$!
out=$(timeout 240 bash "$SRC/tests/check.sh" <&3 3<&- 2>&1); rc=$?
exec 3<&-; kill "$held" 2>/dev/null
check "tests/check.sh reports 0 fails, with stdin held open${rc:+ ($( [ $rc -eq 124 ] && printf 'timed out: a script read stdin' || printf '%s\n' "$out" | grep -E '^\[FAIL\]' | head -n 1))}" '[ $rc -eq 0 ]'
check "the fixture's CRLF leaf kept its bytes through git archive" \
  '[ "$(awk -v BINMODE=3 "/\r$/" "$SRC/tests/fixture/public/misc/leaves/crlf.md" | wc -l | tr -d " ")" = 6 ]'

# -- 18. the move rule on a v0.4.0 instance, and the fresh root ----------------------------------------------
# v0.4.0 laid its core files at the instance root. An instance deployed by that release's own
# init.sh, from its archive (so its manifest names ref=v0.4.0), is updated by this source's
# init.sh: every untouched core file moves to the path MOVES gives it, the edited one is kept
# where it is, nothing is left at an old path, the manifest lands at common/.agentcontext and
# verifies, and the instance lints. The old paths are read from MOVES, never spelled here.
OLDREL=v0.4.0
if ! git rev-parse -q --verify "refs/tags/$OLDREL^{commit}" >/dev/null 2>&1; then
  info "$OLDREL is not tagged here: the move-rule step not run"
else
  OV=${OLDREL#v}
  ARC="$TMP/AgentContext-$OV.tar.gz"
  git archive --format=tar.gz --prefix="AgentContext-$OV/" "$OLDREL" > "$ARC"
  mkdir -p "$TMP/old" && tar --force-local -xzf "$ARC" -C "$TMP/old"
  OLD="$TMP/old/AgentContext-$OV"
  sed -e '/^PRIVATE_SCOPES=/d' -e '/^ORCH_BUDGET=/d' "$OLD/template/.conf.example" > "$TMP/old.conf"
  mapfile -t MVOLD < <(awk '!/^#/ && NF >= 2 { print $1 }' "$SRC/MOVES")

  # (a) the adapter instance, one core file edited
  I7="$TMP/instance7"
  out=$(bash "$OLD/init.sh" --from "$ARC" --target "$I7" --conf "$TMP/old.conf" --name Old --adapter claude-code 2>&1); rc=$?
  check "$OLDREL's own init.sh deploys an instance from its archive, exit 0" '[ $rc -eq 0 ] && [ -f "$I7/.agentcontext" ]'
  grep -q "^ref=$OLDREL$" "$I7/.agentcontext" || sed -i "s/^ref=.*/ref=$OLDREL/" "$I7/.agentcontext"
  check "the $OLDREL instance's manifest names ref=$OLDREL" 'grep -q "^ref=$OLDREL$" "$I7/.agentcontext"'
  printf '%s\n' "A local note." >> "$I7/rules/branch-grammar.md"
  git -C "$I7" init -q   # an instance that release laid is in no repository until its user makes it one
  before=$(tree_digest "$I7")
  out=$(bash "$INIT" --update --target "$I7" --from "$SRC" --dry-run 2>&1); rc=$?
  check "the move rule's --dry-run exits 0 and writes nothing" '[ $rc -eq 0 ] && [ "$(tree_digest "$I7")" = "$before" ]'
  out=$(bash "$INIT" --update --target "$I7" --from "$SRC" 2>&1); rc=$?
  printf '%s\n' "$out" > "$TMP/move.txt"
  check "an instance with no registry is updated, makes none, and the report's last line points at MIGRATE.md" \
    '[ ! -e "$I7/$REG" ] && tail -n 1 "$TMP/move.txt" | grep -q "^registry: none here; .*MIGRATE\.md"'
  nmv=$(grep -c '^moved ' "$TMP/move.txt")
  check "the update from $OLDREL exits 0 and moves $nmv file(s)" '[ $rc -eq 0 ] && [ "$nmv" -ge 1 ]'
  check "the process files and the renamed agents are among the moves" \
    'grep -qx "moved KICKOFF.md -> .claude/process/KICKOFF.md" "$TMP/move.txt" && grep -qx "moved .claude/agents/brainiac.md -> .claude/agents/historian.md" "$TMP/move.txt"'
  check "the edited core file is kept, its release copy at the new path" \
    'grep -qx "kept rules/branch-grammar.md (changed locally; moved to common/rules/branch-grammar.md)" "$TMP/move.txt" && [ -f "$I7/common/rules/branch-grammar.md" ]'
  check "the summary's moved count is the number of moved lines ($nmv)" 'grep -q "^update: $nmv moved, " "$TMP/move.txt"'
  left=""
  for o in "${MVOLD[@]}"; do
    case "$o" in
      rules/) [ "$(ls -A "$I7/rules" 2>/dev/null)" = branch-grammar.md ] || left+="$o " ;;
      *) [ -e "$I7/${o%/}" ] && left+="$o " ;;
    esac
  done
  check "no core file is left at an old path but the edited one${left:+ (left: $left)}" '[ -z "$left" ]'
  empty=$(find "$I7" -type d -empty ! -path '*/.git/*' | sed "s|^$I7/||" | tr '\n' ' ')
  check "no empty directory is left${empty:+ (empty: $empty)}" '[ -z "$empty" ]'
  check "the manifest moved to common/.agentcontext" '[ -f "$I7/common/.agentcontext" ] && [ ! -e "$I7/.agentcontext" ]'
  (cd "$I7" && sed '1,/^$/d' common/.agentcontext | sha256sum -c --quiet >/dev/null 2>&1); hrc=$?
  check "every hash the moved manifest records verifies" '[ $hrc -eq 0 ]'
  stale=$(sed '1,/^$/d' "$I7/common/.agentcontext" | awk '{ print substr($0, 67) }' | while IFS= read -r p; do
    case "$p" in (.agentcontext|common/.agentcontext) printf '%s ' "$p"; continue ;; esac
    for o in "${MVOLD[@]}"; do
      case "$o" in (*/) case "$p" in ("$o"*) printf '%s ' "$p" ;; esac ;; (*) [ "$p" = "$o" ] && printf '%s ' "$p" ;; esac
    done
  done)
  check "the manifest lists no old path and not itself${stale:+ (listed: $stale)}" '[ -z "$stale" ]'
  (cd "$I7" && bash common/scripts/cure.sh >/dev/null 2>&1); crc=$?
  (cd "$I7" && bash common/scripts/smell.sh --quiet >/dev/null 2>&1); src=$?
  check "the moved instance lints: cure.sh 0 fails, smell.sh 0 smells" '[ $crc -eq 0 ] && [ $src -eq 0 ]'
  check "the update names the $OV migration guide" 'grep -qx "guide: migrations/$OV.md" "$TMP/move.txt"'
  out=$(bash "$INIT" --update --target "$I7" --from "$SRC" 2>&1); rc=$?
  check "a second update moves nothing" '[ $rc -eq 0 ] && printf "%s\n" "$out" | grep -q "^update: 0 moved, "'

  before=$(tree_digest "$I7")
  err=$(bash "$INIT" --adopt graphify --target "$I7" --from "$SRC" 2>&1 >/dev/null); rc=$?
  check "--adopt on an instance with no registry refuses with exit 2, naming it and MIGRATE.md, and writes nothing" \
    '[ $rc -eq 2 ] && [ "$(printf "%s\n" "$err" | wc -l)" -eq 1 ] && printf "%s\n" "$err" | grep -q "^init.sh: no $REG in this instance.*MIGRATE\.md" && [ "$(tree_digest "$I7")" = "$before" ]'
  # the registry made after the update, as a migration makes it, by the instance's own command
  (cd "$I7" && common/scripts/ac³ registry init --designation QLF --name Quillfeather >/dev/null 2>&1); rc=$?
  reg7=$(sha256sum < "$I7/$REG")
  out=$(bash "$INIT" --update --target "$I7" --from "$SRC" 2>&1)
  check "made after the update by the instance's own ac³, the registry is left as it is by the next one" \
    '[ $rc -eq 0 ] && [ "$(sha256sum < "$I7/$REG")" = "$reg7" ] && ! grep -q "  $REG\$" "$I7/common/.agentcontext" && ! printf "%s\n" "$out" | grep -qi registry'

  # (b) a kept root document asks for the linter
  I8="$TMP/instance8"
  bash "$OLD/init.sh" --from "$ARC" --target "$I8" --conf "$TMP/old.conf" --no-private >/dev/null 2>&1
  printf '%s\n' "A local note." >> "$I8/AGENTS.md"
  git -C "$I8" init -q
  out=$(bash "$INIT" --update --target "$I8" --from "$SRC" 2>&1); rc=$?
  check "a kept AGENTS.md is reported, and the update asks for cure.sh" \
    '[ $rc -eq 0 ] && printf "%s\n" "$out" | grep -qx "kept AGENTS.md (changed locally)" && printf "%s\n" "$out" | grep -qx "run bash common/scripts/cure.sh: 1 kept file(s) may name moved paths"'
fi

# (c) the fresh root holds what CD1 lists for its deploy, and nothing else
want1=".conf .git .gitattributes .gitignore .vscode AGENTS.md Example.code-workspace README.md common private public "
check "the fresh root without an adapter is exactly: $want1" '[ "$root1" = "$want1" ]'
want1b=$(printf '%s\n' $want1 .agents graphs | LC_ALL=C sort | tr '\n' ' ')
now1=$(ls -A "$I1" | LC_ALL=C sort | tr '\n' ' ')
check "with graphify and retention adopted, the root gains graphs/ and .agents/ alone$([ "$now1" = "$want1b" ] || printf " (now: %s)" "$now1")" '[ "$now1" = "$want1b" ]'
if [ "$ADP" = claude-code ]; then
  want6=".claude .conf .git .gitattributes .gitignore .vscode AGENTS.md CLAUDE.md README.md common instance6.code-workspace private public "
  check "the fresh root with the $ADP adapter is exactly: $want6" '[ "$root6" = "$want6" ]'
else
  info "the first adapter is ${ADP:-none}, not claude-code: its fresh root not judged"
fi

# -- 19. module adoption, and the update over adopted modules -------------------------------------------------
# (a) The first instance carries graphify and context-retention copied in by hand, which its manifest
# never recorded: an update leaves them as they are; --adopt records graphify with nothing copied,
# a file edited beforehand reported as differing and then kept by the next update; a second --adopt
# refuses.
dig_mods() { (cd "$1/common/modules" && find . -type f -print0 | LC_ALL=C sort -z | xargs -0 sha256sum | sha256sum); }
before=$(dig_mods "$I1")
out=$(bash "$INIT" --update --target "$I1" --from "$SRC" 2>&1); rc=$?
check "an update over a manifest with no module= line touches nothing under common/modules/" \
  '[ $rc -eq 0 ] && [ "$(dig_mods "$I1")" = "$before" ] && ! printf "%s\n" "$out" | grep -q "common/modules/"'
printf '%s\n' "A local note." >> "$I1/common/modules/graphify/README.md"
ngf=$(cd "$SRC/modules/graphify" && find . -type f | wc -l | tr -d ' ')
out=$(bash "$INIT" --adopt graphify --target "$I1" --from "$SRC" 2>&1); rc=$?
check "--adopt of a module already in place records it with nothing copied: 1 differs, $((ngf - 1)) match" \
  '[ $rc -eq 0 ] && printf "%s\n" "$out" | grep -qx "differs common/modules/graphify/README.md" && printf "%s\n" "$out" | grep -q "^recorded graphify, already at common/modules/graphify/: $((ngf - 1)) match, 1 differ, 0 missing"'
check "the registry records it beside the project the user recorded, in the same run" \
  'printf "%s\n" "$out" | grep -qx "registry: module graphify recorded" && grep -qx "    <module id=\"graphify\"/>" "$I1/$REG" && grep -q "<project id=\"TIL\"" "$I1/$REG"'
check "the manifest carries module=graphify and the release's hash for each of its $ngf files" \
  'grep -qx "module=graphify" "$I1/common/.agentcontext" && [ "$(grep -c "  common/modules/graphify/" "$I1/common/.agentcontext")" -eq "$ngf" ] && grep -q "^$(sha256sum < "$SRC/modules/graphify/README.md" | cut -c1-64)  common/modules/graphify/README.md$" "$I1/common/.agentcontext"'
out=$(bash "$INIT" --update --target "$I1" --from "$SRC" 2>&1); rc=$?
check "the next update keeps the file edited before the adoption" \
  '[ $rc -eq 0 ] && printf "%s\n" "$out" | grep -qx "kept common/modules/graphify/README.md (changed locally)"'
before=$(tree_digest "$I1")
err=$(bash "$INIT" --adopt graphify --target "$I1" --from "$SRC" 2>&1 >/dev/null); rc=$?
check "a second --adopt of the module refuses with exit 2 and writes nothing" \
  '[ $rc -eq 2 ] && printf "%s\n" "$err" | grep -q "already recorded" && [ "$(tree_digest "$I1")" = "$before" ]'

# (b) A fresh instance adopts two modules, one of each kind: a script module and a tree module.
I9="$TMP/instance9"
bash "$INIT" --from "$SRC" --target "$I9" --conf "$CONF" "${WS[@]}" >/dev/null 2>&1
before=$(tree_digest "$I9")
out=$(bash "$INIT" --adopt codebase --target "$I9" --from "$SRC" --dry-run 2>&1); rc=$?
check "--adopt --dry-run exits 0 and writes nothing" '[ $rc -eq 0 ] && [ "$(tree_digest "$I9")" = "$before" ]'
arc=0
for m in constitution codebase; do bash "$INIT" --adopt "$m" --target "$I9" --from "$SRC" >/dev/null 2>&1 || arc=1; done
check "--adopt constitution and --adopt codebase exit 0" '[ $arc -eq 0 ]'
check "the registry records both modules, sorted" \
  '[ "$(sed -n "s/^ *<module id=\"\(.*\)\"\/>\$/\1/p" "$I9/$REG" | tr "\n" " ")" = "codebase constitution " ]'
check "the constitution's tree/ is laid at constitution/ byte for byte, its README left in the release" \
  'diff -r -q "$SRC/modules/constitution/tree" "$I9/constitution" >/dev/null && [ ! -e "$I9/constitution/README.md" ]'
check "the codebase module is laid whole at common/modules/codebase/ byte for byte" \
  'diff -r -q "$SRC/modules/codebase" "$I9/common/modules/codebase" >/dev/null'
nct=$(cd "$SRC/modules/constitution/tree" && find . -type f | wc -l | tr -d ' ')
ncb=$(cd "$SRC/modules/codebase" && find . -type f | wc -l | tr -d ' ')
check "the manifest's header names both modules, sorted, and its list hashes their $nct + $ncb files" \
  '[ "$(grep "^module=" "$I9/common/.agentcontext" | tr "\n" " ")" = "module=codebase module=constitution " ] && [ "$(grep -c "  constitution/" "$I9/common/.agentcontext")" -eq "$nct" ] && [ "$(grep -c "  common/modules/codebase/" "$I9/common/.agentcontext")" -eq "$ncb" ]'
(cd "$I9" && sed '1,/^$/d' common/.agentcontext | sha256sum -c --quiet >/dev/null 2>&1); hrc=$?
check "every hash the manifest records verifies" '[ $hrc -eq 0 ]'
(cd "$I9" && bash common/scripts/cure.sh >/dev/null 2>&1); crc=$?
check "the instance with two adopted modules lints with 0 fails" '[ $crc -eq 0 ]'

# (c) The refusals: exit 2 and nothing written. A second source carries a module with no payload,
# which this release does not ship.
SRC2="$TMP/src2"; cp -R "$SRC" "$SRC2"
mkdir -p "$SRC2/modules/empty"
printf '%s\n' "# Empty" > "$SRC2/modules/empty/README.md"
before=$(tree_digest "$I9")
refused=""
for m in no-such-module change-log constitution empty; do
  err=$(bash "$INIT" --adopt "$m" --target "$I9" --from "$SRC2" 2>&1 >/dev/null); rc=$?
  [ $rc -eq 2 ] || refused+="$m(rc=$rc) "
done
check "an unknown module, change-log, one already recorded and one with no payload refuse with exit 2${refused:+ (not: $refused)}" '[ -z "$refused" ]'
check "the four refusals wrote nothing" '[ "$(tree_digest "$I9")" = "$before" ]'
err=$(bash "$INIT" --adopt change-log --target "$I9" --from "$SRC" 2>&1 >/dev/null)
check "the change-log refusal points at a repository's .github/workflows/" 'printf "%s\n" "$err" | grep -q "\.github/workflows/"'
before=$(tree_digest "$I2")
err=$(bash "$INIT" --adopt local --target "$I2" --from "$SRC" 2>&1 >/dev/null); rc=$?
check "the local module on an instance without a private tree refuses with exit 2 and writes nothing" \
  '[ $rc -eq 2 ] && printf "%s\n" "$err" | grep -q "goes into the private tree" && [ "$(tree_digest "$I2")" = "$before" ]'

cp "$I9/$REG" "$TMP/reg9.xml"; cp "$SRC/tests/registry/broken/C17.duplicate-project.xml" "$I9/$REG"
before=$(tree_digest "$I9")
err=$(bash "$INIT" --adopt linkcheck --target "$I9" --from "$SRC" 2>&1 >/dev/null); rc=$?
check "--adopt on an instance whose registry is not sound refuses with exit 2, giving the finding, and writes nothing" \
  '[ $rc -eq 2 ] && printf "%s\n" "$err" | grep -q "^init.sh: $REG is not sound, .*C17" && [ "$(tree_digest "$I9")" = "$before" ]'
cp "$TMP/reg9.xml" "$I9/$REG"

# (d) An update from a source with one changed and one new module file, one removed, one changed
# seed and one changed ruling the user had marked adopted, over one module file edited locally.
R=history/rulings SEED=rulings.hygiene-and-gates.md ADOPTED=rulings.tree-structure.md
printf '%s\n' "" "A line new upstream." >> "$SRC2/modules/codebase/README.md"
printf '%s\n' "A file new upstream." > "$SRC2/modules/codebase/NOTES.md"
rm "$SRC2/modules/codebase/fixture/profile.json"
for f in $SEED $ADOPTED; do printf '%s\n' "" "- **ZZ1.** A ruling new upstream." >> "$SRC2/modules/constitution/tree/$R/$f"; done
sed -i 's/^_status:_ seed.*$/_status:_ adopted 2026-01-01/' "$I9/constitution/$R/$ADOPTED"
printf '%s\n' "# a local edit" >> "$I9/common/modules/codebase/codebase.py"
out=$(bash "$INIT" --update --target "$I9" --from "$SRC2" 2>&1); rc=$?
printf '%s\n' "$out" > "$TMP/modupdate.txt"
check "the update over adopted modules: 0 moved, 2 replaced, 2 kept, 1 added, 1 removed-upstream" \
  '[ $rc -eq 0 ] && grep -qx "update: 0 moved, 2 replaced, 2 kept, 1 added, 1 removed-upstream" "$TMP/modupdate.txt"'
check "the changed module file and the seed still marked seed are replaced" \
  'grep -qx "replaced common/modules/codebase/README.md" "$TMP/modupdate.txt" && grep -qx "replaced constitution/$R/$SEED" "$TMP/modupdate.txt" && grep -q "ZZ1" "$I9/constitution/$R/$SEED"'
check "the locally edited module file and the ruling marked adopted are kept" \
  'grep -qx "kept common/modules/codebase/codebase.py (changed locally)" "$TMP/modupdate.txt" && grep -qx "kept constitution/$R/$ADOPTED (changed locally)" "$TMP/modupdate.txt" && ! grep -q "ZZ1" "$I9/constitution/$R/$ADOPTED"'
check "the new module file is added and the removed one reported, its copy left" \
  'grep -qx "added common/modules/codebase/NOTES.md" "$TMP/modupdate.txt" && grep -qx "removed-upstream common/modules/codebase/fixture/profile.json" "$TMP/modupdate.txt" && [ -f "$I9/common/modules/codebase/fixture/profile.json" ]'
check "both module= lines survive the update" \
  '[ "$(grep "^module=" "$I9/common/.agentcontext" | tr "\n" " ")" = "module=codebase module=constitution " ]'

# (e) A release that no longer ships an adopted module: reported once, its line dropped, its files left.
SRC3="$TMP/src3"; cp -R "$SRC2" "$SRC3"; rm -rf "$SRC3/modules/codebase"
out=$(bash "$INIT" --update --target "$I9" --from "$SRC3" 2>&1); rc=$?
check "a module the release dropped is reported, its module= line dropped, its files left" \
  '[ $rc -eq 0 ] && printf "%s\n" "$out" | grep -qx "removed-upstream module codebase (its files stay)" && ! grep -qx "module=codebase" "$I9/common/.agentcontext" && grep -qx "module=constitution" "$I9/common/.agentcontext" && [ -f "$I9/common/modules/codebase/codebase.py" ]'

# (f) A v0.4.0 instance: --adopt refuses before its update, and after it finds a module copied in by
# hand at its old place (MOVES), moving every file that matches the release.
if [ -n "${OLD:-}" ] && [ -d "${I7:-}" ]; then
  I10="$TMP/instance10"
  bash "$OLD/init.sh" --from "$ARC" --target "$I10" --conf "$TMP/old.conf" --no-private >/dev/null 2>&1
  before=$(tree_digest "$I10")
  err=$(bash "$INIT" --adopt graphify --target "$I10" --from "$SRC" 2>&1 >/dev/null); rc=$?
  check "--adopt on an instance whose manifest is still at the root refuses with exit 2 and writes nothing" \
    '[ $rc -eq 2 ] && printf "%s\n" "$err" | grep -q "update the instance to this release first" && [ "$(tree_digest "$I10")" = "$before" ]'
  # the hand copy: the release's files, one of them edited by the user
  mkdir -p "$I7/modules" && cp -R "$SRC/modules/context-retention" "$I7/modules/context-retention"
  printf '%s\n' "# a local edit" >> "$I7/modules/context-retention/meta.sh"
  ncr=$(cd "$SRC/modules/context-retention" && find . -type f | wc -l | tr -d ' ')
  out=$(bash "$INIT" --adopt context-retention --target "$I7" --from "$SRC" 2>&1); rc=$?
  printf '%s\n' "$out" > "$TMP/oldadopt.txt"
  check "--adopt finds the hand copy at modules/ through MOVES: $((ncr - 1)) moved, the edited one kept" \
    '[ $rc -eq 0 ] && grep -qx "adopted context-retention from modules/context-retention/: $((ncr - 1)) moved, 1 kept, 0 added" "$TMP/oldadopt.txt" && grep -qx "kept modules/context-retention/meta.sh (differs from the release; moved to common/modules/context-retention/meta.sh)" "$TMP/oldadopt.txt"'
  check "the release's copy of every file is at common/modules/context-retention/" \
    'diff -r -q "$SRC/modules/context-retention" "$I7/common/modules/context-retention" >/dev/null'
  check "the moved files' old paths are gone, the edited one alone left at modules/" \
    '[ "$(cd "$I7/modules" && find . -type f)" = "./context-retention/meta.sh" ]'
  (cd "$I7" && sed '1,/^$/d' common/.agentcontext | sha256sum -c --quiet >/dev/null 2>&1); hrc=$?
  check "the manifest records module=context-retention and every hash verifies" \
    'grep -qx "module=context-retention" "$I7/common/.agentcontext" && [ $hrc -eq 0 ]'
else
  info "no $OLDREL instance: --adopt over a hand copy at the old place not run"
fi

# -- 20. the linkcheck and local modules: the link check's own check, and the local branch adopted --------
# The linkcheck module's check proves the script over a stand-in curl, with no network. The local
# module lays its tree into the first instance's private tree: byte for byte, recorded with a hash
# per file, an orphan of the private root (C03) until the user adds its row, and clean after it.
# Its refusal on an instance without a private tree is section 19 (c).
out=$(bash "$SRC/modules/linkcheck/check.sh" 2>&1); rc=$?
check "modules/linkcheck/check.sh reports 0 fails${rc:+ ($(printf '%s\n' "$out" | tail -n 1))}" '[ $rc -eq 0 ]'
err=$(bash "$INIT" --adopt no-such-module --target "$I1" --from "$SRC" 2>&1 >/dev/null); rc=$?
check "the refusal of an unknown module lists the release's modules, linkcheck and local among them" \
  '[ $rc -eq 2 ] && printf "%s\n" "$err" | grep -qx "  linkcheck" && printf "%s\n" "$err" | grep -qx "  local"'
out=$(bash "$INIT" --adopt local --target "$I1" --from "$SRC" 2>&1); rc=$?
check "--adopt local exits 0 and lays tree/ at private/local/ byte for byte, its README left in the release" \
  '[ $rc -eq 0 ] && diff -r -q "$SRC/modules/local/tree" "$I1/private/local" >/dev/null && [ ! -e "$I1/private/local/README.md" ]'
check "the registry does not record the local module, and the report says so in one line" \
  '! grep -q "id=\"local\"" "$I1/$REG" && [ "$(printf "%s\n" "$out" | grep "^registry: ")" = "registry: module local is not recorded there: it lives in the private tree" ]'
nlo=$(cd "$SRC/modules/local/tree" && find . -type f | wc -l | tr -d ' ')
check "the manifest carries module=local and one hash for each of its $nlo files" \
  'grep -qx "module=local" "$I1/common/.agentcontext" && [ "$(grep -c "  private/local/" "$I1/common/.agentcontext")" -eq "$nlo" ]'
(cd "$I1" && grep "  private/local/" common/.agentcontext | sha256sum -c --quiet >/dev/null 2>&1); hrc=$?
check "every hash recorded for private/local/ verifies" '[ $hrc -eq 0 ]'
out=$(bash "$I1/common/scripts/cure.sh" --root "$I1" 2>&1); rc=$?
check "before its row, cure.sh fails exactly the orphan: [FAIL] orphan (not in private/.index.md): private/local" \
  '[ $rc -eq 1 ] && [ "$(printf "%s\n" "$out" | grep "^\[FAIL\]")" = "[FAIL] orphan (not in private/.index.md): private/local" ]'
printf '%s\n' "| [Local](./local/.index.md) | the user's own ideas, memories and plans: read its \`.agent\` first |" >> "$I1/private/.index.md"
out=$(bash "$I1/common/scripts/cure.sh" --root "$I1" 2>&1); rc=$?
check "with the row appended to private/.index.md, cure.sh reports 0 fails${rc:+ ($(printf '%s\n' "$out" | grep -E '^\[FAIL\]' | head -n 1))}" '[ $rc -eq 0 ]'

# -- 21. the reference branch: the ledger and the copied guides ------------------------------------------------
# A fresh instance carries common/reference/ and no ledger. An update that changes nothing, one
# that only keeps a file it kept before, and every dry run append nothing; an update that keeps a file from a versioned ref appends exactly
# one well-formed line and copies the guide it names into common/reference/migrations/; --adopt
# appends its line, 0 file(s) for a module recorded in place. Outside common/ nothing moves.
outside() { (cd "$1" && find . -type f ! -path './common/*' ! -path './private/.git/*' -print0 | LC_ALL=C sort -z | xargs -0 sha256sum | sha256sum); }
I11="$TMP/instance11"; L11="$I11/common/reference/updates.md"
bash "$INIT" --from "$SRC" --target "$I11" --conf "$CONF" "${WS[@]}" >/dev/null 2>&1
check "a fresh instance carries common/reference/ with its index and the refusal table, and no ledger" \
  '[ -f "$I11/common/reference/.index.md" ] && [ -f "$I11/common/reference/refusals.md" ] && [ ! -e "$L11" ] && [ ! -e "$I11/common/reference/migrations" ]'
lines() { grep -c '^- ' "$L11" 2>/dev/null || true; }
o0=$(outside "$I11")
out=$(bash "$INIT" --update --target "$I11" --from "$SRC" 2>&1); rc=$?
check "an update that changes nothing appends nothing: no ledger written" '[ $rc -eq 0 ] && [ ! -e "$L11" ]'
sed -i 's/^ref=.*/ref=v0.5.0/' "$I11/common/.agentcontext"
printf '%s\n' "A local note." >> "$I11/common/rules/design-tier.md"
out=$(bash "$INIT" --update --target "$I11" --from "$SRC" --dry-run 2>&1); rc=$?
check "a dry run appends nothing and copies no guide" '[ $rc -eq 0 ] && [ ! -e "$L11" ] && [ ! -e "$I11/common/reference/migrations" ]'
out=$(bash "$INIT" --update --target "$I11" --from "$SRC" 2>&1); rc=$?
re='^- [0-9]{4}-[0-9]{2}-[0-9]{2} — update v0\.5\.0 → working-tree: 0 moved, 0 replaced, 1 kept, 0 added, 0 removed-upstream$'
check "an update that changed something appends exactly one well-formed line ($(tail -n 1 "$L11" 2>/dev/null))" \
  '[ $rc -eq 0 ] && [ "$(lines)" = 1 ] && grep -qE "$re" "$L11"'
named=$(printf "%s\n" "$out" | sed -n 's|^guide: migrations/||p' | sort -V | tr '\n' ' ')
same=1; for g in $named; do cmp -s "$SRC/migrations/$g" "$I11/common/reference/migrations/$g" || same=0; done
check "the guides the update named, 0.5.0.md onwards, are copied byte for byte into common/reference/migrations/ (named: ${named:-none})" \
  '[ "${named%% *}" = 0.5.0.md ] && [ $same -eq 1 ] && [ "$(ls "$I11/common/reference/migrations" | sort -V | tr "\n" " ")" = "$named" ]'
check "neither the ledger nor the guide is in the manifest" '! grep -qE "  common/reference/(updates\.md|migrations/)" "$I11/common/.agentcontext"'
n0=$(lines)
out=$(bash "$INIT" --update --target "$I11" --from "$SRC" 2>&1); rc=$?
check "an update from the same release that only keeps a file appends nothing" \
  '[ $rc -eq 0 ] && printf "%s\n" "$out" | grep -q "^update: 0 moved, 0 replaced, 1 kept, 0 added, 0 removed-upstream$" && [ "$(lines)" = "$n0" ]'
n1=$(lines)
out=$(bash "$INIT" --adopt codebase --target "$I11" --from "$SRC" --dry-run 2>&1); rc=$?
check "an --adopt dry run appends nothing" '[ $rc -eq 0 ] && [ "$(lines)" = "$n1" ]'
ncb=$(cd "$SRC/modules/codebase" && find . -type f | wc -l | tr -d ' ')
out=$(bash "$INIT" --adopt codebase --target "$I11" --from "$SRC" 2>&1); rc=$?
check "--adopt appends one line naming the module and the $ncb file(s) it wrote" \
  '[ $rc -eq 0 ] && [ "$(lines)" = $((n1 + 1)) ] && tail -n 1 "$L11" | grep -qE "^- [0-9]{4}-[0-9]{2}-[0-9]{2} — adopt codebase: $ncb file\(s\)$"'
mkdir -p "$I11/common/modules" && cp -R "$SRC/modules/graphify" "$I11/common/modules/graphify"
out=$(bash "$INIT" --adopt graphify --target "$I11" --from "$SRC" 2>&1); rc=$?
check "--adopt of a module already in place appends 0 file(s)" \
  '[ $rc -eq 0 ] && tail -n 1 "$L11" | grep -qE "^- [0-9]{4}-[0-9]{2}-[0-9]{2} — adopt graphify: 0 file\(s\)$"'
check "outside common/ the instance is byte-identical after every update and adoption" '[ "$(outside "$I11")" = "$o0" ]'
(cd "$I11" && bash common/scripts/cure.sh >/dev/null 2>&1); crc=$?
check "the instance with a ledger and a copied guide lints with 0 fails" '[ $crc -eq 0 ]'

# -- 22. the staging directory: --update --stage -------------------------------------------------------------
# An instance in a git repository, with a module adopted, one core file it will replace (its
# recorded hash rewritten to its edited bytes, as an older release's file), one it will add (file
# and manifest line removed), one it keeps (edited), and no staging directory, as an instance laid
# before there was one. --stage prints the update's own report, lays the staging directory's
# .gitignore and writes the release's tree under common/staging/<ref>/; outside that directory the
# instance is byte-identical, git sees the .gitignore alone, and a copy of the instance then updated
# for real holds every staged file's bytes but the kept one's. The refusals write nothing.
G=(git -c user.name=smoke -c user.email=smoke@example.invalid -c core.autocrlf=false -c core.safecrlf=false)
I12="$TMP/instance12"; M12="$I12/common/.agentcontext"; STG="$I12/common/staging"
bash "$INIT" --from "$SRC" --target "$I12" --conf "$CONF" "${WS[@]}" >/dev/null 2>&1
check "a fresh instance carries common/staging/ holding its .gitignore alone, recorded in the manifest" \
  '[ "$(ls -A "$STG")" = .gitignore ] && [ "$(cat "$STG/.gitignore")" = "$(printf "*\n!.gitignore")" ] && grep -q "  common/staging/.gitignore$" "$M12"'
bash "$INIT" --adopt codebase --target "$I12" --from "$SRC" >/dev/null 2>&1
rehash() { awk -v p="$1" -v h="$2" 'substr($0, 67) == p { $0 = h "  " p } { print }' "$M12" > "$M12.tmp" && mv "$M12.tmp" "$M12"; }
printf '%s\n' "An older release's line." >> "$I12/common/rules/design-tier.md"
rehash common/rules/design-tier.md "$(sha256sum < "$I12/common/rules/design-tier.md" | cut -c1-64)"
rm "$I12/.vscode/extensions.json"; sed -i '/  \.vscode\/extensions\.json$/d' "$M12"
printf '%s\n' "A local note." >> "$I12/common/rules/branch-grammar.md"
rm "$STG/.gitignore" && rmdir "$STG"; sed -i '/  common\/staging\/\.gitignore$/d' "$M12"
"${G[@]}" -C "$I12" init -q && "${G[@]}" -C "$I12" add -A && "${G[@]}" -C "$I12" commit -q -m "chore: the instance"
whole=$(tree_digest "$I12")
nled=$(grep -c '^- ' "$I12/common/reference/updates.md" 2>/dev/null)
dry=$(bash "$INIT" --update --target "$I12" --from "$SRC" --dry-run 2>&1)
out=$(bash "$INIT" --update --target "$I12" --from "$SRC" --stage --dry-run 2>&1); rc=$?
check "--stage --dry-run prints the report and the tree it would stage, and writes nothing" \
  '[ $rc -eq 0 ] && printf "%s\n" "$out" | grep -q "^would stage: common/staging/working-tree/, [0-9]* file(s)$" && [ "$(tree_digest "$I12")" = "$whole" ]'
before=$(cd "$I12" && find . -type f ! -path './common/staging/*' ! -path './.git/*' ! -path './private/.git/*' -print0 | LC_ALL=C sort -z | xargs -0 sha256sum | sha256sum)
cp "$M12" "$TMP/m12.before"
out=$(bash "$INIT" --update --target "$I12" --from "$SRC" --stage 2>&1); rc=$?
printf '%s\n' "$out" > "$TMP/stage.txt"
nst=$(cd "$STG/working-tree" && find . -type f | wc -l | tr -d ' ')
check "--stage exits 0 and ends naming the staged tree and its $nst file(s)" \
  '[ $rc -eq 0 ] && [ "$(tail -n 1 "$TMP/stage.txt")" = "staged: common/staging/working-tree/, $nst file(s); nothing written outside common/staging/" ]'
check "--stage stages no registry and says nothing of the instance's own" \
  '[ -f "$I12/$REG" ] && [ ! -e "$STG/working-tree/$REG" ] && ! grep -qi "registry" "$TMP/stage.txt"'
check "--stage prints the update's own report: replaced, added and kept as a dry run says" \
  '[ "$(grep -vE "^(laid |staged: )" "$TMP/stage.txt")" = "$(printf "%s\n" "$dry" | grep -v "^dry-run: ")" ] && grep -qx "replaced common/rules/design-tier.md" "$TMP/stage.txt" && grep -qx "added .vscode/extensions.json" "$TMP/stage.txt" && grep -qx "kept common/rules/branch-grammar.md (changed locally)" "$TMP/stage.txt"'
check "--stage lays the staging directory's .gitignore on an instance that had none" \
  'grep -q "^laid common/staging/.gitignore" "$TMP/stage.txt" && [ "$(cat "$STG/.gitignore")" = "$(printf "*\n!.gitignore")" ]'
after=$(cd "$I12" && find . -type f ! -path './common/staging/*' ! -path './.git/*' ! -path './private/.git/*' -print0 | LC_ALL=C sort -z | xargs -0 sha256sum | sha256sum)
check "outside common/staging/ the instance is byte-identical after --stage" '[ "$after" = "$before" ]'
check "--stage leaves the manifest as it was and writes no ledger line" \
  'cmp -s "$M12" "$TMP/m12.before" && [ "$(grep -c "^- " "$I12/common/reference/updates.md" 2>/dev/null)" = "$nled" ]'
check "git sees the staging directory's .gitignore and nothing staged beneath it" \
  '[ "$("${G[@]}" -C "$I12" status --porcelain --untracked-files=all)" = "?? common/staging/.gitignore" ]'
(cd "$I12" && bash common/scripts/cure.sh >/dev/null 2>&1); crc=$?
check "the instance holding a staged tree lints with 0 fails: the staging directory is no branch" '[ $crc -eq 0 ]'
I12u="$TMP/instance12u"
cp -R "$I12" "$I12u" && rm -rf "$I12u/common/staging/working-tree"
bash "$INIT" --update --target "$I12u" --from "$SRC" >/dev/null 2>&1
staged=$(cd "$STG/working-tree" && find . -type f | sed 's|^\./||' | LC_ALL=C sort)
check "the staged tree holds exactly the paths the real update records, codebase's among them" \
  '[ "$staged" = "$(sed "1,/^$/d" "$I12u/common/.agentcontext" | cut -c67- | LC_ALL=C sort)" ] && printf "%s\n" "$staged" | grep -q "^common/modules/codebase/"'
differ=$(printf '%s\n' "$staged" | while IFS= read -r p; do
  grep -qxF "kept $p (changed locally)" "$TMP/stage.txt" && continue
  cmp -s "$STG/working-tree/$p" "$I12u/$p" || printf '%s ' "$p"
done)
check "every staged file but the kept one is byte for byte what the real update placed${differ:+ (differ: $differ)}" '[ -z "$differ" ]'
whole=$(tree_digest "$I12")
err=$(bash "$INIT" --update --target "$I12" --from "$SRC" --stage 2>&1 >/dev/null); rc=$?
check "a second --stage into the same common/staging/<ref>/ refuses with exit 2 and writes nothing" \
  '[ $rc -eq 2 ] && printf "%s\n" "$err" | grep -q "^init.sh: common/staging/working-tree/ exists: " && [ "$(tree_digest "$I12")" = "$whole" ]'
err1=$(bash "$INIT" --stage --target "$I12" --from "$SRC" 2>&1 >/dev/null); rc1=$?
err2=$(bash "$INIT" --adopt linkcheck --stage --target "$I12" --from "$SRC" 2>&1 >/dev/null); rc2=$?
check "--stage without --update refuses with exit 2 and writes nothing" \
  '[ $rc1 -eq 2 ] && [ $rc2 -eq 2 ] && printf "%s\n" "$err1" "$err2" | grep -c "^init.sh: --stage goes with --update only" | grep -qx 2 && [ "$(tree_digest "$I12")" = "$whole" ]'

# -- 23. the release stamp: a release names itself from inside --------------------------------------------------
# A throwaway repository holds the source, its stamp the committed placeholder, and tags it v9.9.9:
# an archive of the tag records v9.9.9 whatever its file or directory is called, for an install, a
# staged tree and an update; an adoption records no release of its own; --ref still wins (curl
# stood in for by a copy of the archive). A checkout records working-tree, and an archive of an
# untagged commit what its directory's name gives, as without a stamp; a stamp naming two tags
# takes the one the directory spells, else the highest. This repository's tags are never touched.
SR="$TMP/stamp"; RP="$SR/repo"
refof() { sed -n 's/^ref=//p' "$1/common/.agentcontext" 2>/dev/null; }
lay() { bash "$INIT" --from "$1" --target "$2" --conf "$CONF" "${WS[@]}" --no-private >/dev/null 2>&1; }
unpack() { mkdir -p "$SR/x" && "${G[@]}" -C "$RP" archive --format=tar.gz --prefix="$2/" "$1" | tar -xz -C "$SR/x"; }
mkdir -p "$RP" && cp -R "$SRC/." "$RP/"
"${G[@]}" -C "$RP" init -q && "${G[@]}" -C "$RP" add -A && "${G[@]}" -C "$RP" commit -q -m "chore: a release" \
  && "${G[@]}" -C "$RP" tag v9.9.9
"${G[@]}" -C "$RP" archive --format=tar.gz --prefix=anything/ v9.9.9 > "$SR/download.tar.gz"
unpack v9.9.9 anything
check "an archive of the tag fills the stamp with it" 'grep -q "^refs=.*tag: v9\.9\.9" "$SR/x/anything/RELEASE"'
lay "$SR/x/anything" "$SR/i-dir"
check "an install from the tag's archive extracted as anything/ records ref=v9.9.9 (found: $(refof "$SR/i-dir"))" '[ "$(refof "$SR/i-dir")" = v9.9.9 ]'
lay "$SR/download.tar.gz" "$SR/i-arc"
check "an install from the tag's archive file download.tar.gz records ref=v9.9.9 (found: $(refof "$SR/i-arc"))" '[ "$(refof "$SR/i-arc")" = v9.9.9 ]'
lay "$SRC" "$SR/i-up"
sed -i 's/^ref=.*/ref=v0.5.0/' "$SR/i-up/common/.agentcontext"
out=$(bash "$INIT" --update --target "$SR/i-up" --from "$SR/download.tar.gz" --stage 2>&1); rc=$?
check "--stage from the tag's archive file stages the tree under common/staging/v9.9.9/" \
  '[ $rc -eq 0 ] && printf "%s\n" "$out" | grep -q "^staged: common/staging/v9\.9\.9/, " && [ -d "$SR/i-up/common/staging/v9.9.9" ]'
out=$(bash "$INIT" --update --target "$SR/i-up" --from "$SR/download.tar.gz" 2>&1); rc=$?
check "an update from the tag's archive file records ref=v9.9.9 and its ledger line names v0.5.0 → v9.9.9" \
  '[ $rc -eq 0 ] && [ "$(refof "$SR/i-up")" = v9.9.9 ] && tail -n 1 "$SR/i-up/common/reference/updates.md" | grep -q " — update v0\.5\.0 → v9\.9\.9: "'
lay "$SRC" "$SR/i-adopt"
out=$(bash "$INIT" --adopt codebase --target "$SR/i-adopt" --from "$SR/download.tar.gz" 2>&1); rc=$?
check "an adoption from the tag's archive file leaves the instance's ref=working-tree as it was" \
  '[ $rc -eq 0 ] && [ "$(refof "$SR/i-adopt")" = working-tree ] && grep -qx "module=codebase" "$SR/i-adopt/common/.agentcontext"'
mkdir -p "$SR/bin" && printf '%s\n' '#!/bin/bash' 'while [ $# -gt 0 ]; do [ "$1" = -o ] && cp "$SMOKE_ARCHIVE" "$2"; shift; done' > "$SR/bin/curl" && chmod +x "$SR/bin/curl"
lay "$SRC" "$SR/i-ref"
out=$(PATH="$SR/bin:$PATH" SMOKE_ARCHIVE="$SR/download.tar.gz" bash "$INIT" --update --target "$SR/i-ref" --ref v9.9.8 2>&1); rc=$?
check "--ref wins over the stamp: the archive of v9.9.9 fetched as v9.9.8 records ref=v9.9.8 (found: $(refof "$SR/i-ref"))" \
  '[ $rc -eq 0 ] && [ "$(refof "$SR/i-ref")" = v9.9.8 ]'
lay "$RP" "$SR/i-co"
check "an install from a checkout, its stamp the placeholder, records ref=working-tree (found: $(refof "$SR/i-co"))" '[ "$(refof "$SR/i-co")" = working-tree ]'
"${G[@]}" -C "$RP" commit -q --allow-empty -m "chore: after the release"
unpack HEAD AgentContext-1.2.3; unpack HEAD untagged
lay "$SR/x/AgentContext-1.2.3" "$SR/i-un1"; lay "$SR/x/untagged" "$SR/i-un2"
check "an archive of an untagged commit records what its directory's name gives: v1.2.3 as AgentContext-1.2.3/, working-tree as untagged/" \
  '[ "$(refof "$SR/i-un1")" = v1.2.3 ] && [ "$(refof "$SR/i-un2")" = working-tree ]'
"${G[@]}" -C "$RP" tag v9.9.10 v9.9.9
unpack v9.9.9 AgentContext-9.9.9; unpack v9.9.9 both
lay "$SR/x/AgentContext-9.9.9" "$SR/i-two1"; lay "$SR/x/both" "$SR/i-two2"
check "a stamp naming v9.9.9 and v9.9.10 records the one the directory spells, else the highest: v9.9.9, v9.9.10" \
  '[ "$(refof "$SR/i-two1")" = v9.9.9 ] && [ "$(refof "$SR/i-two2")" = v9.9.10 ]'

echo "== deploy smoke: $FAIL fail(s) =="
exit $FAIL
