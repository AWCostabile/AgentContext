"""Where the tree is, and how a command refuses."""
import os

COMMAND = "ac³"
REGISTRY = "common/registry.xml"


class Refusal(Exception):
    """A run that stops before it writes anything: one line on stderr, exit code 2."""


def one_line(text):
    """`text` with every character that would break its line, or not show, written as an escape."""
    return "".join(c if c.isprintable() else repr(c)[1:-1] for c in text)


def find_tree(root, holds, wanted):
    """The tree a command works on: --root when it was given, else the nearest directory from
    the current one upwards that holds every path in `holds`, as git walks up to .git. `wanted`
    names what was looked for, in the refusal."""
    if root is not None:
        if not all(os.path.exists(os.path.join(root, path)) for path in holds):
            raise Refusal("no %s under %s" % (wanted, root))
        return root
    here = os.getcwd()
    while True:
        if all(os.path.exists(os.path.join(here, path)) for path in holds):
            return here
        above = os.path.dirname(here)
        if above == here:
            raise Refusal("no %s here or in any directory above" % wanted)
        here = above
