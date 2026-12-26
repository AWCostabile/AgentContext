#!/bin/bash
# lib-python.sh — find a working Python, and run a Python tool once from a shell script.
#
# Source it. Python 3.9 or later is a requirement of the tree: the deployer refuses a machine
# without one, so a script that sources this may count on find_python succeeding in a deployed
# instance and still says so when it does not. It spawns one probe per interpreter tried and
# the tool once: on Windows each spawn costs about 15 ms.
#
#   find_python
#       sets PY_EXE to the first working interpreter of python, python3 and py, each probed
#       with a one-line `-c` version test, which runs no script file and cannot open a
#       prompt. A name that is on PATH and is no Python at all (the Windows Store's
#       `python` and `python3` stand-ins, which only offer an install) fails the test, and
#       so does one older than 3.9, a Python 2 `python` among them: the next name is tried.
#       Returns 0 with PY_EXE set, or 2 with PY_EXE empty when none works. It prints
#       nothing: the caller says what it could not do.
#   run_python <script> [args...]
#       find_python, then the script run with that interpreter, ONCE. It sets:
#         PY_OUT   the tool's stdout
#         PY_RC    its exit code (127 when no interpreter works)
#         PY_TAIL  the last two non-blank lines of its stderr, joined by " | "
#         PY_ERR   every non-blank line of its stderr, one per line
#       and returns 0 when the tool exited 0, 1 when it failed, 2 when no interpreter
#       works. A caller reports a failure and never moves on to another interpreter, so a
#       tool that crashes is never taken for a missing Python.
#
# Plain bash 3.2: this file is sourced by the command's launcher, which runs wherever a
# bash does.
PY_NAMES="python python3 py"
PY_EXE="" PY_OUT="" PY_RC=0 PY_TAIL="" PY_ERR=""

find_python() {
  local py
  PY_EXE=""
  for py in $PY_NAMES; do
    command -v "$py" >/dev/null 2>&1 || continue
    "$py" -c 'import sys; sys.exit(sys.version_info < (3, 9))' >/dev/null 2>&1 || continue
    PY_EXE=$py
    return 0
  done
  return 2
}

run_python() {
  local err
  PY_OUT="" PY_RC=127 PY_TAIL="" PY_ERR=""
  find_python || return 2
  err=$(mktemp)
  PY_OUT=$("$PY_EXE" "$@" 2>"$err"); PY_RC=$?
  PY_TAIL=$(tr -d '\r' < "$err" | awk 'NF { sub(/^[ \t]+/, ""); a = b; b = $0 } END { print (a != "" ? a " | " : "") b }')
  PY_ERR=$(tr -d '\r' < "$err" | awk 'NF')
  rm -f "$err"
  [ "$PY_RC" -eq 0 ] && return 0
  return 1
}
