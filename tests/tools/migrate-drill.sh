#!/bin/bash
# migrate-drill.sh — this repository's gate for the migration sheet: it builds an instance as an
# earlier release laid it, then runs MIGRATE.md over it, command by command, from the COMMITTED tree.
#
# The commands are read out of the sheet, never copied here: `sheet <step> <n>` runs the n-th
# command block of that step, its placeholders filled in, so a command the sheet gets wrong fails
# here. Every block is run but the one that fetches the release, whose archive is this
# repository's HEAD instead. A walk goes to the merge, which the drill makes as the person would;
# a second one abandons the migration. After every step up to the merge the user's own checkout
# must be exactly what it was, in both repositories.
#
# Usage: bash tests/tools/migrate-drill.sh   (from anywhere; no arguments)
#
# Needs the tag of the release the instance is built from. Prints one [ OK ] / [FAIL] line per
# assertion ([WARN] and [INFO] never count) and exits with the number of fails. Never copied into
# an instance. Its temporary directories are removed on exit. A case inside $( ) or <( ) gives its
# patterns the leading parenthesis: bash before 5.2 misparses one without it.

REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
cd "$REPO" || exit 1

FAIL=0
ok()   { printf '[ OK ] %s\n' "$1"; }
fail() { printf '[FAIL] %s\n' "$1"; FAIL=$((FAIL + 1)); }
warn() { printf '[WARN] %s\n' "$1"; }
check() { if eval "$2"; then ok "$1"; else fail "$1"; fi; }   # check <label> <condition>
first() { [ -z "$1" ] || printf ' (%s)' "${1%%$'\n'*}"; }     # the first line of what was printed, for a label

OLDREL=v0.6.0   # the release the instance is built from
git rev-parse -q --verify "refs/tags/$OLDREL^{commit}" >/dev/null 2>&1 \
  || { fail "$OLDREL is not tagged in this repository: fetch the tags (git fetch --tags) and run again"; exit 1; }

TMP=$(mktemp -d "${TMPDIR:-/tmp}/migrate-drill.XXXXXX") || { echo "cannot create a temporary directory" >&2; exit 1; }
trap 'rm -rf "${TMP:?}"' EXIT
REG=common/registry.xml MIG=migrate/working-tree
# The sheet's commits are made as its reader makes them, with no option of the drill's: the
# fictional person is the environment's.
export GIT_AUTHOR_NAME="Sam Example" GIT_AUTHOR_EMAIL=sam@example.invalid
export GIT_COMMITTER_NAME="$GIT_AUTHOR_NAME" GIT_COMMITTER_EMAIL="$GIT_AUTHOR_EMAIL"

echo "== migration drill — $(date '+%Y-%m-%d %H:%M') =="

# -- the sheet ------------------------------------------------------------------------------------
# HEAD's archive is the release the sheet brings in. Its stamp goes back to the committed
# placeholder, so it names itself working-tree whether or not HEAD is tagged.
[ -n "$(git status --porcelain)" ] && warn "the worktree is dirty; the drill proves HEAD, not the worktree"
SCRATCH="$TMP/scratch"
mkdir -p "$SCRATCH/release" && git archive HEAD | tar -x -C "$SCRATCH/release" && git show HEAD:RELEASE > "$SCRATCH/release/RELEASE"
SHEET="$SCRATCH/release/MIGRATE.md"
PIN=$(sed -n 's/^The pinned release is `\(v[0-9][0-9.]*\)`.*/\1/p' "$SHEET" | head -n 1)
check "MIGRATE.md declares its pinned release (${PIN:-none})" '[ -n "$PIN" ]'
RAN=""
# block <step> <n>: the n-th command block under the heading that begins with <step>
block() {
  awk -v step="## $1" -v n="$2" '
    /^## /  { on = (index($0, step) == 1); k = 0 }
    /^```/  { if (!open) k++; open = !open; next }
    on && open && k == n { print }' "$SHEET"
}
# sheet <step> <n> [<placeholder> <value>]...: run that block from the scratch directory, for the
# instance at $P and the worktree at $W. OUT is what it printed, both streams.
sheet() {
  local id="$1/$2" text
  text=$(block "$1" "$2")
  shift 2
  [ -n "$text" ] || { fail "MIGRATE.md has a command block $id"; OUT="no such block"; return 1; }
  RAN+="$id;"
  text=${text//"AgentContext-${PIN#v}"/release}
  text=${text//"$PIN"/working-tree}
  text=${text//"<path>"/"$P"}
  text=${text//"<work>"/"$W"}
  while [ $# -ge 2 ]; do text=${text//"$1"/"$2"}; shift 2; done
  if printf '%s\n' "$text" | grep -qE '<[A-Za-z]+>'; then fail "every placeholder of block $id was filled in"; fi
  OUT=$(cd "$SCRATCH" && "$BASH" -c "$text" 2>&1 < /dev/null)
}
# state <instance>: branch, commit, status and every file outside .git, of the instance and of
# its private tree
state() {
  local r
  for r in "$1" "$1/private"; do
    printf '%s %s\n' "$(git -C "$r" branch --show-current)" "$(git -C "$r" rev-parse HEAD)"
    git -C "$r" status --porcelain
  done
  (cd "$1" && find . -name .git -prune -o -print | LC_ALL=C sort \
    && find . -name .git -prune -o -type f -print0 | LC_ALL=C sort -z | xargs -0 sha256sum)
}
# begin <instance>: what the sheet's two names stand for, and the user's checkout recorded
begin() { P=$1 W="$1-migration"; STG="$W/common/staging"; WAS=$(state "$P"); }
as_it_was() { check "$1: the user's checkout is as it was, branch, commit and every file, in both repositories" '[ "$(state "$P")" = "$WAS" ]'; }
clean() { [ -z "$(git -C "$1" status --porcelain --untracked-files=all; git -C "$1/private" status --porcelain --untracked-files=all)" ]; }
ahead() { git -C "$1" rev-list --count "main..$MIG"; }   # the commits of the migration's branch
gone() {   # no worktree and no branch of the migration is left, in either repository
  [ ! -e "$W" ] && [ -z "$(git -C "$P" branch --list "$MIG"; git -C "$P/private" branch --list "$MIG")" ] \
    && [ "$(git -C "$P" worktree list | wc -l)" -eq 1 ] && [ "$(git -C "$P/private" worktree list | wc -l)" -eq 1 ]
}

# -- the instance: laid by the earlier release, with a private tree, the constitution, two products --
OLD="$TMP/AgentContext-${OLDREL#v}" MADE="$TMP/quillfeather"
git archive --prefix="AgentContext-${OLDREL#v}/" "$OLDREL" | tar -x -C "$TMP"
{ bash "$OLD/init.sh" --target "$MADE" --conf "$OLD/blueprint/common/.conf.example" --name Quillfeather \
  && bash "$OLD/init.sh" --adopt constitution --target "$MADE"; } > "$TMP/deploy.txt" 2>&1; rc=$?
check "$OLDREL's own init.sh deploys the instance and adopts the constitution" \
  '[ $rc -eq 0 ] && grep -qx "ref=$OLDREL" "$MADE/common/.agentcontext" && grep -qx "module=constitution" "$MADE/common/.agentcontext" && [ ! -e "$MADE/$REG" ]'
# product <Name>: the instance's own product template, filled as SETUP.md's first-product step says
product() {
  local d="$MADE/public/products/$1" f
  cp -R "$MADE/common/templates/product" "$d" && mv "$d/features/features.area.md" "$d/features/features.core.md" || return 1
  while IFS= read -r f; do
    awk -v name="$1" -v tag="${1,,}" -v today="$(date +%F)" -v week="$(date +%G-W%V)" '
      /^<!--/ { comment = 1 }
      comment { if (/-->/) { comment = 0; after = 1 } next }
      after && /^$/ { next }
      { after = 0 }
      /[{][{](term|Subsystem|Research Title)[}][}]/ { next }
      filled { if (/^$/) { filled = 0; print } next }
      /^\*\*State today/          { print "**State today.** " name " opens, reads and saves a document."; filled = 1; next }
      /^\*\*[{][{]YYYY-MM-DD/     { print "**" today "** — " name " saves a document."; filled = 1; next }
      /^## [{][{]YYYY-Www/        { print "## " week; next }
      { gsub(/[{][{]Product Name[}][}]/, name); gsub(/[{][{]product-name[}][}]/, tag)
        gsub(/[{][{]Area[}][}]/, "core"); gsub(/[{][{]area[}][}]/, "core")
        gsub(/[{][{]YYYY-MM-DD[}][}]/, today); gsub(/[{][{]headline features of the area[}][}]/, "open, read, save"); print }
    ' "$f" > "$f.tmp" && mv "$f.tmp" "$f"
  done < <(find "$d" -type f)
  printf '%s\n' "| [$1](./$1/.index.md) | a product of the workspace |" >> "$MADE/public/products/.index.md"
}
product Tillwright; product Spinecard
# The user's own row in the root instruction, as SETUP.md's constitution step has them add it: a
# core file edited, which the update keeps.
awk '{ print } /^\| \[Rules\]/ { print "| [Constitution](./constitution/.index.md) | the tree'"'"'s law about itself |" }' "$MADE/AGENTS.md" > "$TMP/agents.md" \
  && cp "$TMP/agents.md" "$MADE/AGENTS.md"
# A private leaf that cites a product, and names a core file by a path MOVES respells.
LEAF=private/products/sources.md
printf '%s\n' "# Sources" "" "What the work on the products leans on." "" "- [Tillwright](../../public/products/Tillwright/.index.md), for how a document is saved." \
  "- The rule on design leaves, \`rules/design-tier.md\`." "- The glossary of each product, before a term is coined." > "$MADE/$LEAF"
printf '%s\n' "| [Sources](./sources.md) | what the work on the products leans on |" >> "$MADE/private/products/.index.md"
for r in "$MADE" "$MADE/private"; do
  [ -e "$r/.git" ] || git -C "$r" init -q -b main
  git -C "$r" add -A && git -C "$r" commit -q -m "chore: the tree as it stands"
done
out=$(cd "$MADE" && bash common/scripts/cure.sh; bash common/scripts/smell.sh)
check "it lints before the migration: 0 fails, 0 smells" \
  'printf "%s\n" "$out" | grep -q "^== VERDICT: 0 fail(s)" && printf "%s\n" "$out" | grep -q "^== SUMMARY: 0 smell(s)"'
printf '%s\n' "$out" | grep -E '^\[(FAIL|WARN|SMELL)' | sed 's/^/       /'
cp -R "$MADE" "$TMP/second"   # the instance the last section abandons
begin "$MADE"

# -- step 1. Assess ----------------------------------------------------------------------------------
sheet "1." 1
check "Assess: both repositories are clean, and the instance is the root of its own$(first "$OUT")" '[ -z "$OUT" ]'
sheet "1." 2
check "Assess: the baseline is 0 fails" 'printf "%s\n" "$OUT" | grep -q "^== VERDICT: 0 fail(s)"'
sheet "1." 4
check "Assess: the dry run reports the kept AGENTS.md and that there is no registry, and writes nothing" \
  'grep -qx "kept AGENTS.md (changed locally)" "$SCRATCH/assess.txt" && grep -q "^registry: none here" "$SCRATCH/assess.txt" && [ "$(tail -n 1 "$SCRATCH/assess.txt")" = "dry-run: nothing written to $P" ]'
as_it_was "Assess"

# -- step 2. Worktrees ---------------------------------------------------------------------------------
sheet "2." 1
check "Worktrees: the instance and its private tree are each checked out at <work> on $MIG" \
  '[ "$(git -C "$W" branch --show-current)" = "$MIG" ] && [ -f "$W/private/.git" ] && [ "$(git -C "$W/private" branch --show-current)" = "$MIG" ]'
check "Worktrees: git sees neither the private worktree nor the .conf in the instance's" 'clean "$W"'
sheet "2." 2
check "Worktrees: the user's .conf is copied in$(first "$OUT")" '[ -z "$OUT" ] && [ -f "$W/.conf" ]'
as_it_was "Worktrees"

# -- step 3. Stage ---------------------------------------------------------------------------------------
sheet "3." 1
check "Stage: the release's tree is staged in the worktree, and git sees none of it" \
  'tail -n 1 "$STG/report.txt" | grep -q "^staged: common/staging/working-tree/, " && clean "$W"'
check "Stage: the report is the one Assess showed" \
  '[ "$(grep -v "^staged: " "$STG/report.txt")" = "$(grep -v "^dry-run: " "$SCRATCH/assess.txt")" ]'
as_it_was "Stage"

# -- step 4. Verify ----------------------------------------------------------------------------------------
sheet "4." 1
check "Verify: the private leaf's older path is found" 'grep -q "^$LEAF:.*common/rules/design-tier.md" "$STG/refs.md"'
as_it_was "Verify"

# -- step 5. Update ------------------------------------------------------------------------------------------
sheet "5." 1
check "Update: every staged file but the kept one is in place$(first "$OUT")" \
  '[ -z "$OUT" ] && [ "$(grep "^update: " "$STG/update.txt")" = "$(grep "^update: " "$STG/report.txt")" ] && grep -qx "ref=working-tree" "$W/common/.agentcontext"'
check "Update: the reader page still names the tree" '[ "$(head -n 1 "$W/README.md")" = "# Quillfeather" ]'
sheet "5." 2
check "Update: it is one commit, and the worktree is clean after it" '[ "$(ahead "$W")" = 1 ] && clean "$W"'
check "Update: common/scripts/ac³ is committed as executable, 100755" \
  'git -C "$W" ls-tree "$MIG" common/scripts/ac³ | grep -q "^100755 "'
as_it_was "Update"

# -- step 6. Respell ------------------------------------------------------------------------------------------
sheet "6." 1
check "Respell: the private leaf names the path as the release has it, in one commit there" \
  'grep -qF "\`common/rules/design-tier.md\`" "$W/$LEAF" && [ "$(ahead "$W/private")" = 1 ]'
sheet "6." 2
check "Respell: nothing changed but what refs.md lists$(first "$OUT")" '[ -z "$OUT" ] && clean "$W"'
as_it_was "Respell"

# -- step 7. The registry ----------------------------------------------------------------------------------------
sheet "7." 1 "<ABC>" QLF "<name>" Quillfeather
check "The registry: it is made, the constitution recorded, and the two products listed" \
  '[ "$OUT" = "$(printf "%s\n" "$REG: made for workspace QLF, Quillfeather" "$REG: module constitution recorded" products/Spinecard/ products/Tillwright/)" ]'
sheet "7." 2 "<ABC>" TIL "<Product>" Tillwright "<catalog>" products
sheet "7." 2 "<ABC>" SPC "<Product>" Spinecard "<catalog>" products
sheet "7." 3
SHOWN=$(cd "$W" && common/scripts/ac³ registry show 2>&1)
want="workspace  QLF  Quillfeather
  assigned by Sam Example
module  constitution
project  SPC  Spinecard
  assigned by Sam Example
  branch public/products/Spinecard/
project  TIL  Tillwright
  assigned by Sam Example
  branch public/products/Tillwright/"
check "The registry: show gives the workspace, the module and both projects with their branches" \
  '[ "$(printf "%s\n" "$SHOWN" | sed "s/, 20[0-9TZ:-]*\$//")" = "$want" ]'
out=$(cd "$W" && common/scripts/ac³ registry check 2>&1); rc=$?
check "The registry: check is quiet$(first "$out")" '[ $rc -eq 0 ] && [ -z "$out" ]'
check "The registry: it is committed, and the manifest does not list it" \
  'git -C "$W" cat-file -e "$MIG:$REG" && clean "$W" && ! grep -q "$REG" "$W/common/.agentcontext"'
as_it_was "The registry"

# -- step 8. Lint ------------------------------------------------------------------------------------------------
sheet "8." 1
check "Lint: the worktree ends at 0 fails, as the baseline did$(first "$OUT")" '[ "$OUT" = "SAME: 0 fail(s) before, 0 now" ]'
check "Lint: with the .conf there, the linter judged the registry and the catalogs" \
  'grep -q "^\[ OK \].*registry" "$SCRATCH/cure-after.txt" && grep -qi "^\[ OK \].*catalog" "$SCRATCH/cure-after.txt"'
out=$(cd "$W" && bash common/scripts/smell.sh)
check "Lint: the worktree has 0 smells" 'printf "%s\n" "$out" | grep -q "^== SUMMARY: 0 smell(s)"'
printf '%s\n' "$out" | grep '^\[SMELL' | sed 's/^/       /'
as_it_was "Lint"

# -- step 9. Hand over: what the user walks -------------------------------------------------------------------------
sheet "9." 1
check "Hand over: the walk shows the commits of both repositories and the kept file" \
  '[ "$(printf "%s\n" "$OUT" | grep -cE "^[0-9a-f]+ (chore|docs): ")" = 3 ] && printf "%s\n" "$OUT" | grep -qx "kept AGENTS.md (changed locally)"'
said=$(git -C "$W" log --format=%B "main..$MIG"; git -C "$W/private" log --format=%B "main..$MIG")
check "Hand over: every commit message is the sheet's one line, with no trailer and nothing attributed" \
  '[ "$(printf "%s\n" "$said" | grep -c .)" = 3 ] && ! printf "%s\n" "$said" | grep -qiE "^[a-z-]+-by:|generated (with|by)"'
as_it_was "Hand over"

# -- step 9. Hand over: the merge, which is the person's, then the worktrees and branches removed --------------------
tips="$(git -C "$P" rev-parse "$MIG") $(git -C "$P/private" rev-parse "$MIG")"
sheet "9." 2
check "Merge: each repository of the user's is on main at the migration's last commit, and clean" \
  '[ "$(git -C "$P" rev-parse HEAD) $(git -C "$P/private" rev-parse HEAD)" = "$tips" ] && [ "$(git -C "$P" branch --show-current) $(git -C "$P/private" branch --show-current)" = "main main" ] && clean "$P"'
(cd "$P" && bash common/scripts/cure.sh) > /dev/null 2>&1; rc=$?
check "Merge: the user's checkout lints with 0 fails" '[ $rc -eq 0 ]'
out=$(cd "$P" && common/scripts/ac³ registry show 2>&1); rc=$?
check "Merge: registry show answers there as it did in the worktree" '[ $rc -eq 0 ] && [ "$out" = "$SHOWN" ]'
sheet "9." 3
check "Merge: the worktrees and the branches are gone" 'gone'

# -- if the user does not go ahead --------------------------------------------------------------------------------------
begin "$TMP/second"
sheet "2." 1; sheet "3." 1; sheet "5." 1; sheet "5." 2
printf '%s\n' "half made" > "$W/public/misc/half-made.md"; printf '%s\n' "half made" >> "$W/private/journal/inbox.md"
check "Abandon: the update is committed on a second instance's branch, and work is left half made in both worktrees" \
  '[ "$(ahead "$W")" = 1 ] && [ -n "$(git -C "$W" status --porcelain)" ] && [ -n "$(git -C "$W/private" status --porcelain)" ]'
sheet "If the user" 1
check "Abandon: the worktrees and the branches are gone" 'gone'
as_it_was "Abandon"
sheet "If the user" 2
check "Abandon: the sheet's own check prints nothing$(first "$OUT")" '[ -z "$OUT" ]'
sheet "If the user" 1
check "Abandon: run where there is nothing to abandon, it does nothing$(first "$OUT")" '[ -z "$OUT" ]'
as_it_was "Abandon, run again"

# -- every command of the sheet was run ---------------------------------------------------------------------------------
left=$(awk '/^## / { step = ($2 ~ /^[0-9]+\.$/) ? $2 : $2 " " $3 " " $4; k = 0 }
            /^```/ { if (!open) { k++; print step "/" k }; open = !open }' "$SHEET" \
  | while IFS= read -r id; do case ";$RAN" in (*";$id;"*) ;; (*) printf '%s ' "$id" ;; esac; done)
check "the drill ran every command block of MIGRATE.md but the fetch, 1./3 (not run: ${left:-none})" '[ "$left" = "1./3 " ]'

echo "== migration drill: $FAIL fail(s) =="
exit $FAIL
