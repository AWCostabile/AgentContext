"""The registry as a file: parsed, checked against its schema, and written in its one form.

The document in memory is a plain ElementTree. It is read with xml.etree.ElementTree and written
by serialise() below, so the bytes are this file's own on every Python and every platform, and
two machines' edits differ only in the lines that were edited.
"""
import os
import xml.etree.ElementTree as ElementTree
from collections import namedtuple

from schema import ROOT, SCHEMAS, TEXT
from tree import Refusal

# The checks. Their reference is HYGIENE.md, and cure.sh prints what they find.
NOT_THE_SCHEMA = "C15"
DESIGNATION_REUSED = "C16"
USED_TWICE = "C17"

Finding = namedtuple("Finding", "check says")


def parse(data):
    """(the root element, None), or (None, the finding that says why there is none)."""
    try:
        return ElementTree.fromstring(data), None
    except (ElementTree.ParseError, LookupError, ValueError) as error:
        return None, Finding(NOT_THE_SCHEMA, "it is not XML that parses: %s" % error)


def unknown_schema(root):
    """What to say of a schema number no table here is for; None when there is one, or when the
    document gives no number at all, which find_faults() reports."""
    number = root.get("schema")
    if root.tag != ROOT or number is None or number in SCHEMAS:
        return None
    return "is schema %s; this command knows %s: update the tree's core files first" % (
        number, ", ".join(SCHEMAS))


def find_faults(root):
    """Every finding of a document whose schema number is known, or that gives none."""
    if root.tag != ROOT:
        return [Finding(NOT_THE_SCHEMA, "its root element is <%s>, not <%s>" % (root.tag, ROOT))]
    if root.get("schema") is None:
        return [Finding(NOT_THE_SCHEMA, "%s: the attribute schema is missing" % ROOT)]
    table = SCHEMAS[root.get("schema")]
    faults = []
    keyed = {}
    _walk(root, ROOT, table, faults, keyed)
    designation = root.get("designation")
    if ("project", designation) in keyed:
        faults.append(Finding(
            DESIGNATION_REUSED,
            "project id %s is the workspace's designation" % designation))
    for (name, key), places in keyed.items():
        if len(places) > 1:
            where = "" if len(set(places)) == 1 else ", in " + " and in ".join(places)
            faults.append(Finding(USED_TWICE, "%s %s is recorded twice%s" % (name, key, where)))
    return faults


def _walk(node, place, table, faults, keyed):
    """Check one element and what is under it; collect every keyed child's key into `keyed`, as
    (element, key) -> the places holding it."""
    spec = table[node.tag]

    def fault(says):
        faults.append(Finding(NOT_THE_SCHEMA, "%s: %s" % (place, says)))

    known = [attribute.name for attribute in spec.attributes]
    for name in node.attrib:
        if name not in known:
            fault("the schema has no attribute %s here" % name)
    for name, shape, required in spec.attributes:
        value = node.get(name)
        if value is None:
            if required:
                fault("the attribute %s is missing" % name)
        elif not shape.fits(value):
            fault("%s is %r, not %s" % (name, value, shape.says))

    if spec.text is not None:
        if not spec.text.fits(node.text or ""):
            fault("its text is %r, not %s" % (node.text or "", spec.text.says))
    elif any((text or "").strip() for text in [node.text] + [child.tail for child in node]):
        fault("text stands where the schema has none")

    order = [child.name for child in spec.children]
    last = 0
    for child in node:
        if child.tag not in order:
            fault("the schema has no element <%s> here" % child.tag)
            continue
        position = order.index(child.tag)
        if position < last:
            fault("<%s> stands after <%s>" % (child.tag, order[last]))
        last = max(last, position)
        key = _key(child, spec.children[position].key)
        if key is not None:
            keyed.setdefault((child.tag, key), []).append(place)
        _walk(child, "%s/%s%s" % (place, child.tag, "" if key is None else "[%s]" % key),
              table, faults, keyed)
    for name, key in spec.children:
        count = len(node.findall(name))
        if key is None and count != 1:
            fault("it holds %s <%s>, not one" % (count or "no", name))


def _key(node, key):
    if key is None:
        return None
    return (node.text or "") if key == TEXT else node.get(key)


def read(path, label):
    """The document at `path` for a verb to use: sound, or refused."""
    root, fault = parse(read_bytes(path, label))
    unknown = None if root is None else unknown_schema(root)
    if unknown:
        raise Refusal("%s %s" % (label, unknown))
    faults = [fault] if fault else find_faults(root)
    if faults:
        more = " (and %d more)" % (len(faults) - 1) if len(faults) > 1 else ""
        raise Refusal("%s is not sound: %s %s%s" % (label, faults[0].check, faults[0].says, more))
    return root


def read_bytes(path, label):
    try:
        with open(path, "rb") as registry:
            return registry.read()
    except OSError as error:
        raise Refusal("cannot read %s: %s" % (label, error.strerror))


def write(root, path, label):
    """Write the document whole or not at all: refused when it would not be sound, so a verb
    needs no rule of its own; then a temporary file beside it, renamed into place."""
    faults = find_faults(root)
    if faults:
        raise Refusal("nothing written, %s would not be sound: %s" % (label, faults[0].says))
    temporary = "%s.%d.tmp" % (path, os.getpid())
    try:
        with open(temporary, "xb") as registry:
            registry.write(serialise(root))
        os.replace(temporary, path)
    except OSError as error:
        if os.path.exists(temporary):
            os.remove(temporary)
        raise Refusal("cannot write %s: %s" % (label, error.strerror))


def serialise(root):
    """The one canonical form: two spaces of indent, attributes and children in the schema's
    order, keyed children sorted by code point, LF, UTF-8 with no byte-order mark."""
    lines = ['<?xml version="1.0" encoding="UTF-8"?>']
    _lay(root, SCHEMAS[root.get("schema")], "", lines)
    return ("\n".join(lines) + "\n").encode("utf-8")


def _lay(node, table, indent, lines):
    spec = table[node.tag]
    opening = node.tag
    for attribute in spec.attributes:
        value = node.get(attribute.name)
        if value is not None:
            opening += ' %s="%s"' % (attribute.name, _escape(value).replace('"', "&quot;"))
    if spec.text is not None:
        lines.append("%s<%s>%s</%s>" % (indent, opening, _escape(node.text), node.tag))
        return
    children = []
    for name, key in spec.children:
        children += sorted(node.findall(name), key=lambda child: _key(child, key) or "")
    if not children:
        lines.append("%s<%s/>" % (indent, opening))
        return
    lines.append("%s<%s>" % (indent, opening))
    for child in children:
        _lay(child, table, indent + "  ", lines)
    lines.append("%s</%s>" % (indent, node.tag))


def _escape(value):
    return value.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")
