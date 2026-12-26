"""Reading one key of a .conf: the last line naming it, as conf_key in lib-scopes.sh takes it.

Where that function drops every quote (its values are lists of words), this one drops only the
pair a value is wrapped in: what it reads is a person's name, kept in the registry for good, and
a name may hold an apostrophe.
"""
import re

from tree import Refusal


def conf_key(path, key):
    """The value of the last line naming `key`, without the quotes round it; "" when no line does."""
    try:
        with open(path, encoding="utf-8", newline="\n") as conf:
            text = conf.read()
    except (OSError, UnicodeDecodeError) as error:
        raise Refusal("cannot read %s: %s" % (path, error))
    value = ""
    for line in text.split("\n"):
        if re.match(r"\s*%s=" % re.escape(key), line):
            value = line.partition("=")[2]
    value = value.strip()
    if len(value) >= 2 and value[0] == value[-1] and value[0] in "\"'":
        value = value[1:-1]
    return value
