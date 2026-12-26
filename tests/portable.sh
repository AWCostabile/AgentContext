#!/bin/bash
# portable.sh — the checks every machine can run, the stock macOS one included: bash 3.2, the
# POSIX tools and a Python. The other gates (tests/check.sh, tests/tools/deploy-smoke.sh, the
# modules' checks) need bash 4 and the GNU tools, which Linux and Git Bash have and a stock
# macOS does not; this one holds what has to be proven on all three:
#   - the Python probe finds a working interpreter, and refuses a machine whose python,
#     python3 and py all fail it, without printing anything of its own;
#   - under a bash older than 4, init.sh refuses in one line and writes nothing; under a
#     current one, it refuses a machine with no working Python the same way.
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

echo "== portable check: $FAIL fail(s) =="
exit $FAIL
