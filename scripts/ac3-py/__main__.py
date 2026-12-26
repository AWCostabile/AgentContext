"""ac³ — the tree's own command. The launcher beside this directory runs it, and a script that
has already found its Python runs the directory itself: python <...>/ac3-py <command> [args]. Either
sets PYTHONDONTWRITEBYTECODE=1, which nothing in here can do in time for this very file: without
it a __pycache__ is left in a tree whose files are committed.

Python 3.9 and its standard library, nothing else. A command is one row of COMMANDS: a module
with a line of HELP, add_arguments(parser) and run(args), which returns the exit code.
"""
import argparse
import sys

import registry
from tree import COMMAND, Refusal, one_line

COMMANDS = {
    "registry": registry,
}


class Parser(argparse.ArgumentParser):
    """argparse, refusing a bad call in one line as every other refusal is."""

    def __init__(self, **settings):
        super().__init__(allow_abbrev=False, **settings)

    def error(self, message):
        raise Refusal("%s (see %s --help)" % (message, self.prog))


def main(argv):
    parser = Parser(prog=COMMAND, description="The tree's own command.")
    commands = parser.add_subparsers(dest="command", metavar="<command>", required=True)
    for name, module in COMMANDS.items():
        module.add_arguments(commands.add_parser(name, help=module.HELP, description=module.HELP))
    args = parser.parse_args(argv)
    return COMMANDS[args.command].run(args)


if __name__ == "__main__":
    # The same bytes on every platform: UTF-8 whatever the console's code page, LF line ends.
    for stream in (sys.stdout, sys.stderr):
        stream.reconfigure(encoding="utf-8", errors="backslashreplace", newline="\n")
    try:
        sys.exit(main(sys.argv[1:]))
    except Refusal as refusal:
        print("%s: %s" % (COMMAND, one_line(str(refusal))), file=sys.stderr)
        sys.exit(2)
