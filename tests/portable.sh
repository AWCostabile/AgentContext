#!/bin/bash
# portable.sh — the checks every machine can run, the stock macOS one included: bash 3.2, the
# POSIX tools and a Python. The other gates (tests/check.sh, tests/tools/deploy-smoke.sh, the
# modules' checks) need bash 4 and the GNU tools, which Linux and Git Bash have and a stock
# macOS does not; this one holds what has to be proven on all three:
#   - the Python probe finds a working interpreter, and refuses a machine whose python,
#     python3 and py all fail it, without printing anything of its own;
#   - under a bash older than 4, init.sh refuses in one line and writes nothing; under a
#     current one, it refuses a machine with no working Python the same way;
#   - the tree's own command, scripts/ac³, runs by its name; the registry it writes is byte for
#     byte tests/registry/expected.xml wherever this runs; it finds its tree as git does; and
#     each refusal is one line, exit 2, with nothing written.
# Written for bash 3.2 on purpose: no associative array, no mapfile, no GNU-only flag.
#
# Usage: bash tests/portable.sh   (from anywhere; no arguments)
# Exit: the number of failed assertions. Never copied into an instance.
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)

FAIL=0
ok()    { printf '[ OK ] %s\n' "$1"; }
fail()  { printf '[FAIL] %s\n' "$1"; FAIL=$((FAIL + 1)); }
info()  { printf '[INFO] %s\n' "$1"; }
check() { if eval "$2"; then ok "$1"; else fail "$1"; fi; }

TMP=$(mktemp -d "${TMPDIR:-/tmp}/portable.XXXXXX") || { echo "cannot create a temporary directory" >&2; exit 1; }
trap 'rm -rf "$TMP"' EXIT

echo "== portable check — bash $BASH_VERSION — $(date '+%Y-%m-%d %H:%M') =="

# -- 1. the Python probe ---------------------------------------------------------------------
. "$REPO/scripts/lib-python.sh"
find_python; rc=$?
check "find_python finds a working Python 3.9 or later on this machine" '[ $rc -eq 0 ] && [ -n "$PY_EXE" ]'
[ -n "$PY_EXE" ] && info "the interpreter: $PY_EXE, $("$PY_EXE" --version 2>&1 | tr -d '\r')"
printf 'import sys\nprint("ran " + sys.argv[1])\n' > "$TMP/tool.py"
run_python "$TMP/tool.py" once; rc=$?
check "run_python runs a script with it and hands back its output and exit code" \
  '[ $rc -eq 0 ] && [ "$PY_RC" -eq 0 ] && [ "$(printf "%s" "$PY_OUT" | tr -d "\r")" = "ran once" ]'
printf 'import sys\nsys.stderr.write("first\\nsecond\\n")\nsys.exit(3)\n' > "$TMP/bad.py"
run_python "$TMP/bad.py"; rc=$?
check "a tool that fails is reported as failed, with its exit code and the end of its stderr" \
  '[ $rc -eq 1 ] && [ "$PY_RC" -eq 3 ] && [ "$PY_TAIL" = "first | second" ]'
# A machine with no working Python: three stand-ins that fail the version test, first on PATH,
# so each name is found and each is passed over, whatever the machine really has.
NOPY="$TMP/nopy"
mkdir -p "$NOPY"
for p in $PY_NAMES; do printf '#!/bin/sh\nexit 1\n' > "$NOPY/$p"; chmod +x "$NOPY/$p"; done
out=$(PATH="$NOPY:$PATH"; find_python; printf 'rc=%s exe=[%s]' "$?" "$PY_EXE")
check "with python, python3 and py all failing the version test, find_python returns 2 and prints nothing" \
  '[ "$out" = "rc=2 exe=[]" ]'
out=$(PATH="$NOPY:$PATH"; run_python "$TMP/tool.py" once; printf 'rc=%s py_rc=%s out=[%s]' "$?" "$PY_RC" "$PY_OUT")
check "run_python then returns 2 with the exit code 127 and runs nothing" '[ "$out" = "rc=2 py_rc=127 out=[]" ]'

# -- 2. the deployer's refusals of a machine ---------------------------------------------------
T="$TMP/target"
if [ "${BASH_VERSINFO[0]:-0}" -lt 4 ]; then
  err=$(bash "$REPO/init.sh" --target "$T" 2>&1 >/dev/null); rc=$?
  check "under bash $BASH_VERSION, init.sh refuses with exit 2, in one line naming bash 4, and writes nothing" \
    '[ $rc -eq 2 ] && [ "$(printf "%s\n" "$err" | wc -l | tr -d " ")" = 1 ] && printf "%s\n" "$err" | grep -q "^init.sh: bash .* is older than 4" && [ ! -e "$T" ]'
  out=$(bash "$REPO/init.sh" --help 2>&1); rc=$?
  check "init.sh --help still prints the usage there" '[ $rc -eq 0 ] && printf "%s\n" "$out" | grep -q "^Usage:"'
else
  info "bash $BASH_VERSION is 4 or later: the refusal of an older bash is proven where one runs this"
  err=$(PATH="$NOPY:$PATH" bash "$REPO/init.sh" --target "$T" 2>&1 >/dev/null); rc=$?
  check "with no working Python, init.sh refuses with exit 2, in one line saying so, and writes nothing" \
    '[ $rc -eq 2 ] && [ "$(printf "%s\n" "$err" | wc -l | tr -d " ")" = 1 ] && printf "%s\n" "$err" | grep -q "^init.sh: no working Python 3.9 or later (tried: python python3 py)" && [ ! -e "$T" ]'
fi

# -- 3. the tree's own command, and the registry it writes ----------------------------------------
# Run by its name, as a person types it, never through bash: the name is not ASCII, and the
# executable bit and the first line have to do their part on every platform.
AC3="$REPO/scripts/ac³" REGISTRY=common/registry.xml BROKEN="$REPO/tests/registry/broken"
AC3_NOW=2026-11-03T09:00:00Z; export AC3_NOW   # the command's test seam: a fixed clock
NAME="Spinecard & <\"Søn's\">"                   # not ASCII, and all five of XML's special characters
W="$TMP/tree"
mkdir -p "$W/common" "$W/public/products/Tillwright"
printf '%s\n' 'MY_NAME=Nobody' '# the last line naming a key counts' 'MY_NAME="Sam Example"' 'MY_ID=sam.example' > "$W/.conf"
out=$(cd "$W" && "$AC3" registry init --designation QLF --name Quillfeather 2>&1); rc=$?
check "ac³ runs by its name, and registry init makes $REGISTRY${out:+ ($out)}" '[ $rc -eq 0 ] && [ -f "$W/$REGISTRY" ]'
# In an order that needs sorting, from a nested directory and through --root alike.
(
  cd "$W/public/products/Tillwright" \
    && "$AC3" registry add-project --id TIL --name Tillwright --branch products/Tillwright/ --branch apps/Till/ \
    && "$AC3" registry add-module linkcheck \
    && cd / \
    && "$AC3" registry add-project --root "$W" --id SPC --name "$NAME" --agent "Claude Opus" \
    && "$AC3" registry add-module --root "$W" constitution \
    && "$AC3" registry add-branch --root "$W" --project SPC products/Spinecard/
) > "$TMP/verbs.txt" 2>&1; rc=$?
check "add-project, add-branch and add-module find the tree from a nested directory and through --root" '[ $rc -eq 0 ]'
if cmp -s "$REPO/tests/registry/expected.xml" "$W/$REGISTRY"; then same=1; else same=0; fi
check "the registry is byte for byte tests/registry/expected.xml" '[ $same -eq 1 ]'
[ $same -eq 1 ] || { cat "$TMP/verbs.txt"; diff "$REPO/tests/registry/expected.xml" "$W/$REGISTRY"; } | sed 's/^/       /'
out=$(cd "$W" && "$AC3" registry check 2>&1); rc=$?
check "registry check finds nothing in it, prints nothing and exits 0" '[ $rc -eq 0 ] && [ -z "$out" ]'
out=$(cd "$W" && "$AC3" registry show 2>&1); rc=$?
check "registry show gives the name with its special characters back as it was typed, and who assigned it" \
  '[ $rc -eq 0 ] && printf "%s\n" "$out" | grep -qF "project  SPC  $NAME" && printf "%s\n" "$out" | grep -qF "  assigned by Claude Opus (agent), $AC3_NOW"'
out=$(cd "$W" && "$AC3" registry add-module constitution 2>&1); rc=$?
check "a module recorded already is said to be, exit 0, and the file is as it was" \
  '[ $rc -eq 0 ] && printf "%s\n" "$out" | grep -q "constitution is recorded already" && cmp -s "$REPO/tests/registry/expected.xml" "$W/$REGISTRY"'
# Read and written again, as it stands and with every element's children turned round.
cat > "$TMP/rewrite.py" <<'PY'
import sys
sys.path.insert(0, sys.argv[1])
import document
root = document.read(sys.argv[2], "the registry")
if sys.argv[3] == "reversed":
    for node in root.iter():
        node[:] = list(node)[::-1]
sys.stdout.buffer.write(document.serialise(root))
PY
for how in unchanged reversed; do
  PYTHONDONTWRITEBYTECODE=1 "$PY_EXE" "$TMP/rewrite.py" "$REPO/scripts/ac3-py" "$W/$REGISTRY" $how > "$TMP/again.xml"
  check "read and written again, its elements $how, it is the same bytes" 'cmp -s "$TMP/again.xml" "$W/$REGISTRY"'
done
mkdir -p "$TMP/clock/common" "$TMP/clock/public"
(unset AC3_NOW; cd "$TMP/clock" && "$AC3" registry init --designation QLF --name Quillfeather --conf "$W/.conf") > /dev/null 2>&1
check "with no fixed clock the assignment is stamped now, in UTC, from the .conf that --conf names" \
  'grep -qE "<assignment id=\"sam.example\" at=\"$(date -u +%Y-%m-%d)T[0-9]{2}:[0-9]{2}:[0-9]{2}Z\">Sam Example</assignment>" "$TMP/clock/$REGISTRY"'
mkdir -p "$TMP/quoted/common" "$TMP/quoted/public"
printf '%s\n' "MY_NAME=\"Sam O'Example\"" > "$TMP/quoted/.conf"
(cd "$TMP/quoted" && "$AC3" registry init --designation QLF --name Quillfeather) > /dev/null 2>&1
check "a name in quotes is recorded without them, and keeps the apostrophe inside it" \
  'grep -qF ">Sam O'"'"'Example</assignment>" "$TMP/quoted/$REGISTRY"'

# refuses <label> <directory> <text of the line> <argument...>: exit 2, one line on stderr led by
# the command's name and holding the text, and the directory as it was
state() { (cd "$1" && find . -type f -exec cksum {} \; | LC_ALL=C sort); }
refuses() {
  local label=$1 dir=$2 text=$3 before err rc
  shift 3
  before=$(state "$dir")
  err=$(cd "$dir" && "$AC3" registry "$@" 2>&1 >/dev/null); rc=$?
  if [ $rc -eq 2 ] && [ "$(printf '%s\n' "$err" | wc -l | tr -d ' ')" = 1 ] && [ "$before" = "$(state "$dir")" ] \
    && case "$err" in "ac³: "*"$text"*) true ;; *) false ;; esac
  then ok "refused, nothing written: $label"; else fail "refused, nothing written: $label (exit $rc: $err)"; fi
}
refuses "a second init" "$W" "is there already" init --designation QLF --name Quillfeather
refuses "a project id that is not three capitals" "$W" "three capitals" add-project --id Abc --name Abacus
refuses "a project id another project has" "$W" "project TIL is recorded twice" add-project --id TIL --name Tilework
refuses "a project taking the designation" "$W" "QLF is the workspace's designation" add-project --id QLF --name Quill
refuses "a branch another project has" "$W" "products/Tillwright/ is recorded twice" add-branch --project SPC products/Tillwright/
for p in products/Spinecard /products/Spinecard/ products/../Spinecard/ 'products\Spinecard/' public/products/Spinecard/; do
  refuses "a branch that is no path under public/ ending in /: $p" "$W" "a path relative to public/" add-branch --project SPC "$p"
done
refuses "a branch for a project there is none of" "$W" "no project ABC" add-branch --project ABC products/Abacus/
refuses "a module id that is not one" "$W" "lowercase letters" add-module Constitution
refuses "a name holding a tab" "$W" "one line of text" add-project --id ABC --name "Aba	cus"
refuses "a name holding a line end" "$W" "one line of text" add-project --id ABC --name "Aba
cus"
refuses "a verb there is none of" "$W" "invalid choice" rename
N="$TMP/new"; mkdir -p "$N/common" "$N/public"; printf 'MY_NICK=Sam\n' > "$N/.conf"
refuses "a designation that is not three capitals" "$N" "three capitals" init --designation QUILL --name Quillfeather --conf "$W/.conf"
refuses "a .conf with no MY_NAME" "$N" "no MY_NAME in" init --designation QLF --name Quillfeather
refuses "no registry from here upwards" "$N" "no $REGISTRY here or in any directory above" show
refuses "no registry under --root" "$W" "no $REGISTRY under" show --root "$N"
cp "$BROKEN/C15.unknown-schema.xml" "$N/$REGISTRY"; cp "$W/.conf" "$N/.conf"
LATER="$REGISTRY is schema 2; this command knows 1: update the tree's core files first"
refuses "a registry of an unknown schema, by show" "$N" "$LATER" show
refuses "a registry of an unknown schema, by add-project" "$N" "$LATER" add-project --id ABC --name Abacus
refuses "a registry of an unknown schema, by add-branch" "$N" "$LATER" add-branch --project ABC products/Abacus/
refuses "a registry of an unknown schema, by add-module" "$N" "$LATER" add-module constitution
cp "$BROKEN/C17.duplicate-project.xml" "$N/$REGISTRY"
refuses "a registry that is not sound, by a verb that would write it" "$N" "is not sound: C17" add-module constitution
refuses "a file to check that is not there" "$W" "cannot read" check --file no-such.xml
err=$(PATH="$NOPY:$PATH" "$AC3" registry show 2>&1 >/dev/null); rc=$?
check "with no working Python the command says so in one line and exits 2" \
  '[ $rc -eq 2 ] && [ "$err" = "ac³: no working Python 3.9 or later (tried: python python3 py)" ]'
check "running the command leaves no __pycache__ beside it" '[ -z "$(find "$REPO/scripts" -name __pycache__)" ]'

echo "== portable check: $FAIL fail(s) =="
exit $FAIL
