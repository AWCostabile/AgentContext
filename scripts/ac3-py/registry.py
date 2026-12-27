"""ac³ registry — the one writer of common/registry.xml, and its reader for people and agents.

The registry names the workspace, its modules and its projects, and who assigned each name and
when. A verb is one row of VERBS, its name spelled there alone.
"""
import os
from collections import namedtuple
from datetime import datetime, timezone
from xml.etree.ElementTree import Element, SubElement

import document
from conf import conf_key
from schema import CURRENT, ROOT, TIME, TIME_FORMAT
from tree import REGISTRY, Refusal, find_tree, one_line

HELP = "the workspace, its modules and its projects, kept in %s" % REGISTRY

Verb = namedtuple("Verb", "name does add_arguments run")


# -- the tree and the document ------------------------------------------------------------------

def _open(args):
    """The tree's registry: its path, and the document in it."""
    tree = find_tree(args.root, (REGISTRY,), REGISTRY)
    path = os.path.join(tree, REGISTRY)
    return tree, path, document.read(path, REGISTRY)


def _save(root, path, says):
    document.write(root, path, REGISTRY)
    print("%s: %s" % (REGISTRY, says))
    return 0


def _find(root, kind, name):
    for node in root.iter(kind):
        if node.get("id") == name:
            return node
    return None


# -- who assigned a name, and when ---------------------------------------------------------------

def _assign(node, conf, agent=None):
    """Stamp `node` as assigned: now, by the agent named, else by the person the .conf names."""
    assignment = SubElement(node, "assignment")
    if agent is not None:
        if not agent.strip():
            raise Refusal("--agent names no agent")
        assignment.text = "%s (agent)" % agent
    else:
        assignment.text = conf_key(conf, "MY_NAME").strip()
        if not assignment.text:
            raise Refusal("no MY_NAME in %s to record as who assigned this: set it there" % conf)
        identity = conf_key(conf, "MY_ID").strip()
        if identity:
            assignment.set("id", identity)
    assignment.set("at", _now())


def _now():
    # For the tests alone: a fixed time in place of the clock, so the bytes can be compared.
    fixed = os.environ.get("AC3_NOW")
    if fixed is None:
        return datetime.now(timezone.utc).strftime(TIME_FORMAT)
    if not TIME.fits(fixed):
        raise Refusal("AC3_NOW is %r, not %s" % (fixed, TIME.says))
    return fixed


def _conf_argument(parser):
    parser.add_argument("--conf", metavar="<file>", help="the .conf naming you; default the tree's own")


# -- the verbs -------------------------------------------------------------------------------------

def _init_arguments(parser):
    parser.add_argument("--designation", metavar="<ABC>", required=True,
                        help="the three capitals that stand for the workspace")
    parser.add_argument("--name", metavar="<name>", required=True, help="what the workspace is called")
    _conf_argument(parser)


def _init(args):
    tree = find_tree(args.root, ("common", "public"), "tree (a directory holding common/ and public/)")
    path = os.path.join(tree, REGISTRY)
    if os.path.lexists(path):
        raise Refusal("%s is there already: it is made once" % REGISTRY)
    root = Element(ROOT, designation=args.designation, name=args.name, schema=CURRENT)
    _assign(root, args.conf or os.path.join(tree, ".conf"))
    SubElement(root, "modules")
    SubElement(root, "projects")
    return _save(root, path, "made for workspace %s, %s" % (args.designation, args.name))


def _show(args):
    _, _, root = _open(args)
    print("workspace  %s  %s" % (root.get("designation"), root.get("name")))
    print("  %s" % _assigned(root))
    for kind in ("module", "project"):
        nodes = sorted(root.iter(kind), key=lambda node: node.get("id"))
        if not nodes:
            print("%ss: none" % kind)
        for node in nodes:
            print("  ".join([kind, node.get("id")] + [node.get("name")] * (kind == "project")))
            if kind == "project":
                print("  %s" % _assigned(node))
                for branch in sorted(branch.text for branch in node.findall("branch")):
                    print("  branch public/%s" % branch)
    return 0


def _assigned(node):
    assignment = node.find("assignment")
    identity = assignment.get("id")
    return "assigned by %s%s, %s" % (
        assignment.text, "" if identity is None else " <%s>" % identity, assignment.get("at"))


def _add_project_arguments(parser):
    parser.add_argument("--id", metavar="<ABC>", required=True,
                        help="the three capitals that stand for the project")
    parser.add_argument("--name", metavar="<name>", required=True, help="what the project is called")
    parser.add_argument("--branch", metavar="<path>", action="append", default=[],
                        help="a branch of public/ the project has, relative to it and ending in /; repeatable")
    parser.add_argument("--agent", metavar="<name>", help="the agent assigning the id, in place of you")
    _conf_argument(parser)


def _add_project(args):
    tree, path, root = _open(args)
    project = SubElement(root.find("projects"), "project", id=args.id, name=args.name)
    _assign(project, args.conf or os.path.join(tree, ".conf"), args.agent)
    for branch in args.branch:
        SubElement(project, "branch").text = branch
    return _save(root, path, "project %s, %s, recorded" % (args.id, args.name))


def _add_branch_arguments(parser):
    parser.add_argument("--project", metavar="<ABC>", required=True, help="the project's id")
    parser.add_argument("path", metavar="<path>",
                        help="a branch of public/, relative to it and ending in /")


def _add_branch(args):
    _, path, root = _open(args)
    project = _find(root, "project", args.project)
    if project is None:
        raise Refusal("no project %s in %s" % (args.project, REGISTRY))
    SubElement(project, "branch").text = args.path
    return _save(root, path, "branch %s recorded for project %s" % (args.path, args.project))


def _add_module_arguments(parser):
    parser.add_argument("id", metavar="<id>", help="the module's name")


def _add_module(args):
    _, path, root = _open(args)
    if _find(root, "module", args.id) is not None:
        print("%s: module %s is recorded already" % (REGISTRY, args.id))
        return 0
    SubElement(root.find("modules"), "module", id=args.id)
    return _save(root, path, "module %s recorded" % args.id)


def _check_arguments(parser):
    parser.add_argument("--file", metavar="<path>", help="a registry to check in place of the tree's own")


def _check(args):
    if args.file is None:
        label = REGISTRY
        path = os.path.join(find_tree(args.root, (REGISTRY,), REGISTRY), REGISTRY)
    else:
        label = path = args.file
    root, fault = document.parse(document.read_bytes(path, label))
    unknown = None if root is None else document.unknown_schema(root)
    if unknown:
        print(one_line("%s %s %s" % (document.NOT_THE_SCHEMA, label, unknown)))
        return 1
    faults = [fault] if fault else document.find_faults(root)
    for check, says in faults:
        print(one_line("%s %s: %s" % (check, label, says)))
    return 1 if faults else 0


VERBS = (
    Verb("init", "make the registry, once, for a workspace", _init_arguments, _init),
    Verb("show", "print the workspace, its modules and its projects", lambda parser: None, _show),
    Verb("add-project", "record a project under an id of its own", _add_project_arguments, _add_project),
    Verb("add-branch", "record a branch of public/ as a project's", _add_branch_arguments, _add_branch),
    Verb("add-module", "record a module the tree has adopted", _add_module_arguments, _add_module),
    Verb("check", "print one line per fault of the registry, led by its check id", _check_arguments, _check),
)


def add_arguments(parser):
    verbs = parser.add_subparsers(dest="verb", metavar="<verb>", required=True)
    for verb in VERBS:
        sub = verbs.add_parser(verb.name, help=verb.does, description=verb.does)
        sub.add_argument("--root", metavar="<dir>",
                         help="the tree; default the nearest one, from the current directory upwards")
        verb.add_arguments(sub)
        sub.set_defaults(run_verb=verb.run)


def run(args):
    return args.run_verb(args)
