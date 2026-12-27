# The registry

`common/registry.xml` is the one structured description of this tree: what it is called, which
modules it is built on, and which projects it holds, each with its three-letter id and its
branches. It is communal: the same on every machine, committed with the tree. It holds discrete
facts and no prose, so there is nothing in it to interpret.

**Nobody edits the file by hand, person or agent.** One command reads it and writes it,
`common/scripts/ac³`, and the linter fails a file the command would not have written.[^alias]

[^alias]: Written for a person, the same command is `ac3-cli`.

## What it holds

```xml
<?xml version="1.0" encoding="UTF-8"?>
<workspace designation="QLF" name="Quillfeather" schema="1">
  <assignment id="sam.example" at="2026-11-03T09:00:00Z">Sam Example</assignment>
  <modules>
    <module id="constitution"/>
  </modules>
  <projects>
    <project id="SPC" name="Spinecard">
      <assignment at="2026-11-03T09:12:00Z">Claude Opus (agent)</assignment>
    </project>
    <project id="TIL" name="Tillwright">
      <assignment id="sam.example" at="2026-11-03T09:10:00Z">Sam Example</assignment>
      <branch>products/Tillwright/</branch>
    </project>
  </projects>
</workspace>
```

| Element | Holds |
| --- | --- |
| `<workspace>` | the tree itself. `designation` is its id, three capitals, which leads the tree's own records about itself; `name` is the organisation or workspace group those capitals stand for; `schema` is the number of this layout. The designation and the name are given once, when the tree is set up. |
| `<assignment>` | who assigned an id and when: the text is their name, `id` their identity where they have one, `at` the time in UTC. The workspace has one and so does every project. |
| `<module>` | one for each module the tree has adopted, written when the deployer adopts it. A module that lives in the private tree is not recorded here. |
| `<project>` | one for each project: `id` is its three capitals, which no other project has and which are never the workspace's designation; `name` is the project's name. |
| `<branch>` | a branch of the tree the project owns, written relative to `public/` and ending in `/`; the same path in the private tree is the project's too. A branch belongs to one project. A project with no `<branch>` has reserved its id and has no branch yet. |

A designation and a project's `id` stay as first written: every record filed under one leads
with it.

## Who is recorded as assigning

The command stamps each `<assignment>` itself, with the time and with what it reads from
`.conf`: the text is `MY_NAME`, and `id` is `MY_ID` where that optional key is set. An identity
is unique where a name is not, so two people of one name are told apart. An agent that chose an
id says so with `--agent "<its name>"`: the text is then that name followed by `(agent)`, with no
`id`.

## Deriving a project's id

When a project is created, the agent derives its id from the project's name and records the
project itself. It is a judgement, not a formula: three capitals, taken from how the name is cased
and which letters carry it, that no project of the registry has.

- A name read as one word gives its leading letters: Tillwright is `TIL`.
- A name read as several words gives a letter from each: Till Wright is `TIW`.
- When the natural id is taken, or is the workspace's designation, take the next most
  recognisable three letters of the name.

`common/scripts/ac³ registry show` lists the ids in use; run it first. Where the tree has adopted
the constitution module (`module  constitution` in that list), propose the id to the person and
record the one they give, with no `--agent`: there an id is something people read and type.

## The command

Run it from anywhere inside the tree: it finds the tree from the current directory, walking up to
the directory that holds `common/registry.xml`, as git finds its repository. `--root <dir>` names
the tree instead, and `--help` after the command or any verb lists what it takes.

| Command | Does |
| --- | --- |
| `common/scripts/ac³ registry show` | prints the workspace, its modules and its projects, each with who assigned its id and its branches |
| `common/scripts/ac³ registry add-project --id <ABC> --name "<name>" [--branch <path>]... [--agent "<name>"]` | records a project, stamped with who assigned its id |
| `common/scripts/ac³ registry add-branch --project <ABC> <path>` | records a branch as a project's |
| `common/scripts/ac³ registry add-module <id>` | records an adopted module; the deployer runs it when it adopts one, and a module recorded already is left as it is |
| `common/scripts/ac³ registry check` | prints one line for each fault of the file, led by its check id; nothing when it is sound |
| `common/scripts/ac³ registry init --designation <ABC> --name "<name>"` | makes the file for a tree that has none; the deployer runs it at setup |

The command writes one form of the file: a fixed order of elements and attributes, modules and
projects sorted by id, a project's branches sorted, two spaces of indent, one kind of line end.
Two people who each record a project on their own machine therefore change different lines, and
git merges them. The file holds no time but an assignment's `at`.

It exits 0 when it did what was asked, and 2 with one line led by `ac³:` when it refuses, having
written nothing:

- a `schema` number it does not know: the file was written by a later release, and the tree's
  core files are updated before it is touched;
- a project whose `id` another project has, or whose `id` is the workspace's designation;
- an `id` or a designation that is not three capitals, A to Z;
- a branch another project has, or one that is not a path relative to `public/` ending in `/`;
- a second `registry init`: the file is made once;
- no `MY_NAME` in `.conf` and no `--agent`: nobody to record as assigning.

## What the linter checks

`common/scripts/cure.sh` runs `registry check` on every run and fails on each line it prints:
the file is not what its schema says (C15), a project has the workspace's designation as its id
(C16), an id or a branch is recorded twice (C17). [HYGIENE.md](../HYGIENE.md) says how each is
put right.

## What the deployer does with it

The deployer makes the file once, when the tree is set up, from the designation and the name it
is given. It never rewrites the file on an update, never reports it and never hashes it in the
manifest `common/.agentcontext`: the file is this tree's own, as the ledger `updates.md` is.
Adopting a module records its `<module>` through the command.
