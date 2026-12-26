"""The registry's schema, as data. The checker and the writer in document.py walk these tables
and know no element by name but the two C16 compares, so a new element or attribute is a new row
here and nothing else.

A new schema number is a second table in SCHEMAS, and one function that brings a document of the
number before it up to it.
"""
import re
from collections import namedtuple
from datetime import datetime

# What a value has to look like: a test of the string, and the words a finding describes it in.
Shape = namedtuple("Shape", "fits says")
# An attribute of an element, in the order it is written.
Attribute = namedtuple("Attribute", "name shape required")
# A child of an element, in the order it is written. `key` is what tells one from the next when
# there may be several: they are sorted by it, and it is used once in the file. It names an
# attribute, or TEXT for the child's own text; None is a child there is exactly one of.
Child = namedtuple("Child", "name key")
TEXT = "#text"
# An element holds either text of a shape or children, never both.
Element = namedtuple("Element", "attributes children text")

TIME_FORMAT = "%Y-%m-%dT%H:%M:%SZ"
# The characters XML can carry, less the tab and the line ends: a value is one line.
_LINE = "[\x20-\ud7ff\ue000-\ufffd\U00010000-\U0010ffff]+"


def _pattern(pattern):
    return lambda value: re.fullmatch(pattern, value) is not None


def _is_line(value):
    return re.fullmatch(_LINE, value) is not None and value == value.strip()


def _is_time(value):
    if not re.fullmatch(r"[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z", value):
        return False
    try:
        datetime.strptime(value, TIME_FORMAT)
    except ValueError:
        return False
    return True


def _is_branch(value):
    if not _is_line(value) or "\\" in value or re.match("[A-Za-z]:", value):
        return False
    *names, last = value.split("/")
    if last != "" or names == [] or any(name in ("", ".", "..") for name in names):
        return False
    # Written from inside public/: a path that names the tree itself was given from the root.
    return names[0] not in ("public", "private")


CODE = Shape(_pattern("[A-Z]{3}"), "three capitals, A to Z")
NUMBER = Shape(_pattern("[0-9]+"), "a number")
WORD = Shape(_pattern("[a-z0-9][a-z0-9-]*"), "lowercase letters, digits and hyphens")
LINE = Shape(_is_line, "one line of text, not empty, no space at either end")
TIME = Shape(_is_time, "a UTC time, YYYY-MM-DDTHH:MM:SSZ")
BRANCH = Shape(_is_branch, "a path relative to public/, with / between its names and at its end")

ROOT = "workspace"

SCHEMA_1 = {
    "workspace": Element(
        attributes=(
            Attribute("designation", CODE, required=True),
            Attribute("name", LINE, required=True),
            Attribute("schema", NUMBER, required=True),
        ),
        children=(Child("assignment", None), Child("modules", None), Child("projects", None)),
        text=None,
    ),
    "assignment": Element(
        attributes=(
            Attribute("id", LINE, required=False),
            Attribute("at", TIME, required=True),
        ),
        children=(),
        text=LINE,
    ),
    "modules": Element(attributes=(), children=(Child("module", "id"),), text=None),
    "module": Element(attributes=(Attribute("id", WORD, required=True),), children=(), text=None),
    "projects": Element(attributes=(), children=(Child("project", "id"),), text=None),
    "project": Element(
        attributes=(
            Attribute("id", CODE, required=True),
            Attribute("name", LINE, required=True),
        ),
        children=(Child("assignment", None), Child("branch", TEXT)),
        text=None,
    ),
    "branch": Element(attributes=(), children=(), text=BRANCH),
}

SCHEMAS = {"1": SCHEMA_1}
CURRENT = "1"
