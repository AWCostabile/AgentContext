# How AgentContext works

The method behind the template, in full. The README is the short version; this is the deep dive, section by section, for anyone deciding whether the method fits their organisation or wanting to understand an instance they have been handed.

## The problem it solves

Every new agent session and every new hire starts cold. The knowledge they need is scattered across chat logs, old pull requests and one person's head, so they guess, or someone spends an afternoon explaining it again. Pasting everything into a giant instruction file does not help: it costs tokens on every prompt, it goes stale, and nobody can tell which paragraph still holds.

This method gives everyone one knowledgebase to align to from the first prompt, at low token cost. A reader opens a short root file, descends a few small indexes, and reads only the one or two leaves that answer the question. A decision made in March is still findable in November, along with what replaced it.

## Two trees

An instance has two trees with different audiences.

- **`public/` is what is true.** Your products, how they work, what was decided, what the company is. It is committed to the instance repository and everyone on the team reads it.
- **`private/` is how the work was run.** Plans, kickoff prompts, pull-request bodies, retros, the journal of what is in flux. It belongs to one machine: a nested git repository of its own, sitting inside the instance, which the parent repository ignores wholly.

A fresh clone has no `private/`, and that is normal. A teammate can read all of `public/` and never meet a broken link.

## The branch grammar

The tree is recursive. Every directory, at any depth and in both trees, is a **branch** made of:

- one `.index.md`: a heading, up to about five lines of context, and a `## Contents` table with one row per child;
- one `.tags`: three to six lowercase search tags, one per line, in the words a searcher would use;
- single-topic **leaves**: plain Markdown files, each about one thing.

For example:

```
public/products/Invoicer/design/
  .index.md          "Invoicer design", then a Contents table
  .tags              invoicer, design, how-it-works
  design.billing.md  one subject, about 120 lines at most
```

Two habits keep this cheap:

- **Reading means descending.** Start at the root file and follow `.index.md` files down. When you do not know where something lives, resolve its tags with the search tool rather than crawling directories. The same tool answers what cites a leaf (its backlinks), which leaves carry a marker line, such as every review date older than a given day, and where the trees and the root documents mention a path, each mention marked as a link or a bare spelling and, given a file of moves, shown with its new spelling.
- **Writing is one action.** A leaf, its Contents row and any new tags land together, in the deepest branch that fits. A leaf with no row cannot be found; a row with no leaf is a lie.

The grammar is written out as plain documents an instance carries under `common/rules/`, and `common/HYGIENE.md` lists every check the linter makes against it. A leaf names a tool, never its path: "run the linter", not where its script lives. The tree's one navigation into `common/` is the root `AGENTS.md`, so a release can move the tooling without a leaf going stale, and a smell reports a public leaf that spells such a path.

## The tiers

A branch's tier says who may write in it and how.

**Provenance** is added verbatim and never edited. The record of what happened stays exactly as it happened, so that anything citing it can rely on it.

**Current law** is edited as the truth moves. It is the present-tense answer, and it wins when it disagrees with an older record, saying what it supersedes and why.

**Generated** output is written only by its generator. A code map, say, is regenerated when the change that moved its source lands, and never patched by hand.

Two public branches of every product show the first two apart:

- `history/` holds **rulings**: the decisions as they were made, in the words they were made in. "Refunds are issued to the original payment method, never as credit." That sentence is provenance. If you change your mind, you add a new ruling; you do not edit the old one.
- `design/` holds **current law**: one leaf per subsystem saying how it works today, naming the rulings it rests on. A new teammate reads `design/`; `history/` is there to answer "why".

Corrections go forward. When a landed record turns out wrong, the fix goes in current law, never in the record. Leaves are never deleted or moved either: a retired leaf is marked archived, so anything pointing at it still resolves.

## Links run one way

Private leaves may link into `public/` freely. Nothing under `public/` may link to, or cite the path of, a private record, because it would resolve on exactly one machine. The linter fails a public leaf that does.

There is one sanctioned crossing. **What a change achieved crosses into the feature log; how it was run never does.** Each product has a `features/` branch, one leaf per area, opening with a **State today** paragraph and followed by dated entries. An entry says what is now true of the product:

> **2026-03-04** — Invoices can be split across two payment methods. See the billing design leaf.

It never mentions the plan, the sprint or who asked. So `public/` stays a reflection of what is, and the feature log is the way in: to learn the state of a product, start there and follow its links. The one citable trace of delivery is a merged pull request, or the heading it leaves in a generated change log. Each area leaf carries the date it was last read against the product, as a design leaf does, so both go stale by the same clock; and a design or history leaf that nothing cites is reported, because law nothing reads is not law. Beside the feature log, each product keeps a glossary: one line per settled term, pointing at the design leaf that holds its law, so the lookup and the law never drift apart.

## The private mirror

`private/` repeats the product branches of `public/` under the same paths, and adds a journal. Its layout is deliberately flat:

```
private/
  products/Invoicer/
    plans/        implementation briefs
    kickoffs/     the prompts that launched them
    prs/          one record per pull request
    appendices/   the audit tables behind those records
  journal/
    latest.md     what is in flux, last landed, next open
    inbox.md      one dated line per thought that has no home yet
    entries/  epics/  ledgers/  retros/  reflections/
```

`plans/`, `kickoffs/`, `prs/`, `appendices/` and `journal/retros/` are the provenance tiers of the private tree, each record frozen once it has done its work: a plan when it lands, a kickoff prompt when an agent has run from it, a pull-request body when its landing is stamped. Records in them group by month (`2026-03/`). `latest.md` is rewritten as work moves, and a session reads it before anything else. `inbox.md` is the one cheap landing for a thought mid-session, one dated line per item, appended between triages and removed when the item is promoted into a proper leaf or dropped, within a fortnight. The repository runs on one trunk, with one commit per filing action, and is pushed to a private remote as a backup if one exists. With the constitution adopted, `journal/ledgers/questions.md` keeps the open questions, one dated line each, struck when answered. With the local module adopted, `private/local/` is a freeform branch beside them under conduct of its own, the user's rather than the work's. A weekly `review.sh` prints what the linters, the inbox, the open questions and the journal imply should be looked at, in a screen, and writes nothing.

## Catalogs

You choose the top-level buckets of your catalog. Set them in `.conf`:

```
CATALOGS="products projects"
```

A software shop might use `apps sites`; a consultancy might use `clients`. Each entry becomes a branch of `public/` and of `private/`. Tools read the names from `.conf` and never spell them.

## What an instance tells an agent

An instance's root carries two short pages for two readers. `README.md` is for a person who has never seen the method: what the tree is, where to start (a product's feature log), how to search, how to file, the two trees. The deployer names it after the instance, and it is a core file, so an update keeps the owner's edits to it. `AGENTS.md` is the one instruction every agent session reads first: read `.conf`, read the journal's status page if this machine has one, descend indexes and never crawl, resolve tags with the search tool, obey a branch's standing orders, route a new document by its kind, write a leaf with its row and its tags as one action, and the laws above. It stays short because the law lives in `common/rules/` and the checks in `common/HYGIENE.md`. The core never names an agent harness; an adapter adds what one harness can enforce.

## Deploying and updating

`init.sh`, at the root of a release, is the one deployer and the one unpack. Given a target directory, a `.conf`, and what your workspace is called with the three capitals that stand for it, it copies the skeleton, resolves every placeholder from your catalogs and your details, makes the registry, makes the tree a git repository on `main` and the private mirror another inside it, writes the workspace file and the editor settings, and records a manifest. It commits nothing: the first commit is yours. It is bash, because the agent that runs it has bash wherever it runs; it needs bash 4, git and a working Python 3.9 or later, and refuses a machine without one in one line, before anything is written, because the tree's own command is Python. `--adapter <name>` lays one adapter's payload onto the tree; with no flag it lays down the neutral core and prints the list of adapters, never picking one. `SETUP.md` is the run-sheet an agent follows to do all of this: one command and one check per step, and the questions to ask first.

An instance's root shows its trees and little else: `public/`, `private/`, an adopted `constitution/` and `graphs/`, the two pages above, `.conf`, the repository's own files and an adapter's directory. Everything the template ships and rolls forward sits in one directory, `common/`: the scripts, the rules, the templates, the reference branch, the staging directory, the hygiene document, the `.conf` example, adopted script modules, the manifest, and the one file there that is the tree's own, the registry. The reference branch, `common/reference/`, holds what an agent looks up about the tooling itself: how the registry works, the deployer's refusal table, the migration guides that applied to this instance, and `updates.md`, the deployer's ledger of what it did here; the search tool reads it beside the trees. An agent reads `AGENTS.md` and `.conf` and need not care about the rest of it.

The registry, `common/registry.xml`, is the one structured description of a tree: its workspace (a designation of three capitals and the name they stand for), the modules it has adopted, and its projects, each with a three-letter id, who assigned it and when, and the branches it owns. It is communal, committed with the tree and the same on every machine, and it holds discrete facts, so there is nothing in it to misread. Nobody edits it by hand, person or agent. One command reads and writes it, `common/scripts/ac³` (written `ac3-cli` for a person), a small launcher over Python that needs nothing but the standard library: `registry show` prints the file, `add-project`, `add-branch` and `add-module` record, and each stamps who assigned what from `.conf`. An agent derives a new project's id from its name and records it itself. The command finds its tree from the current directory, as git finds a repository, and it writes one form of the file, a fixed order of elements and attributes with its lists sorted, so two people who each record a project change different lines and git merges them. It refuses a file whose `schema` number it does not know, which is how a later release changes the layout and carries every tree across, and the linter fails a file the schema does not describe.

The manifest, `common/.agentcontext`, is what makes updates safe. It names the release installed, its `ref=` read from inside the release unless `--ref` names it: `RELEASE`, at the release's root, is filled in by `git archive` with the archived commit's tags, so an archive of a tag names that tag whatever its directory is called, and a checkout or an untagged archive falls back to a directory named `AgentContext-<version>`, else `working-tree`. It hashes every core file: everything under `common/` but what is the tree's own (the registry, the ledger and the copied guides), the editor settings, the instruction, the reader page, an adapter's payload and every module adopted with `--adopt`. `init.sh --update --ref <tag>` fetches a later release and, file by file, replaces what you never edited, keeps what you did and tells you so, adds what is new, and reports what the release dropped. It never touches `public/`, `private/`, `.conf`, the workspace file or the registry, and it refuses a tree that is not a git repository: an update is always something git can take back.

A release that moves a core file says so in `MOVES`, one old and new path per line, kept cumulative so an instance that skipped a release still catches up. The update moves an untouched file to its new path and removes the old one, with any directory that leaves empty. The deployer deletes only a file whose bytes equal a hash it holds, the recorded one on an update and the release's on an adoption, and the root manifest it has just rewritten under `common/`; nothing else, ever. An edited file stays where it is, beside the release's copy at the new path. When the update keeps a file, it names the migration guides in `migrations/`, one per release, which say what is left to do by hand, and copies each one it names into the instance's `common/reference/migrations/`. Every update that wrote something or came from another release, and every adoption, appends one dated line to `common/reference/updates.md`, the one file the deployer appends to rather than replaces: an update's line names the two releases and its counts, an adoption's the module and the files it wrote. An update that changed nothing or only kept files, and a dry run, write no line, and neither the ledger nor the guides are in the manifest.

A release that moves things is brought across with `MIGRATE.md`, the migration sheet, a run-sheet like `SETUP.md` fetched from the release itself and never laid into an instance. It works in the instance's staging directory, `common/staging/`, a working directory that ignores its own contents, so nothing in it is committed. `init.sh --update --stage` prints the update's report and writes the release's tree to `common/staging/<release>/` and nothing else; the search tool's `--refs` lists every mention of a path `MOVES` names, each marked when it lies inside a verbatim record, and `--respell` rewrites the others to the new paths. The sheet never works in your checkout. It assesses it, then makes a git worktree of the tree on a branch named for the release, and a worktree of the private repository inside that one, and does everything there: it stages, verifies, makes the update and the respelling, and gives a tree that comes from before the registry its registry, asking for the workspace's name and its three capitals. Only a person brings the result into their branch, by merging it; thrown away, the worktrees leave nothing behind. The deployer never empties the staging directory.

Modules come in through the same deployer. `init.sh --adopt <module>` lays one module at its place (a script module under `common/modules/<name>/`, the constitution at `constitution/`, a private-tree module under `private/`) and records it twice in one run: in the manifest, a `module=<name>` line and its files hashed in the same list as the core's, and in the registry, a `<module>` written through the command (a module of the private tree is not recorded there: the registry is communal). From then on an update treats each of its files exactly as a core file, so an untouched module file is replaced, an edited one kept, a constitution seed still as shipped replaced and a ruling the user adopted kept. A module already in place, copied in by hand before adoption existed, is recorded with nothing copied, file by file reported as matching the release or differing from it; one left at its old place is moved as the core is. The change-log module is the exception: its workflow belongs to each repository, not to the tree, and stays a copy.

## Adapters

The core is plain Markdown and works with any tool that can read a file. Its entry point is `AGENTS.md`, and it never refers to an adapter. An adapter adds what one particular agent harness can enforce on top of it: a guard that refuses a write into an immutable tier, a lint after every write, orientation at session start, the detection of a kickoff prompt, skills and agent profiles.

Adapters are keyed by harness, not by model. Each one lives in `adapters/<harness>/` as a README and a `payload/`, and the payload is copied verbatim into your instance.

- **Claude Code** is the one written adapter.
- **Codex**, **Cursor** and **Gemini CLI** are stubs. Each doubles as a porting spec, listing what a port has to reproduce.

The core works without any adapter. The linter and convention replace pre-write enforcement: a tier violation is caught at lint time rather than at write time, and search and filing are run by hand. No data is lost.

## Modules

`modules/` holds optional additions, adopted or deleted per instance. Each but the change-log module is adopted with `init.sh --adopt <module>`, which records it in the manifest so that updates refresh it.

**The constitution** is the tree's law about itself, as starting law you adopt or delete. It carries a seed set of generic rulings (how a tree is structured, what is immutable, how the private and shared trees relate, how a decision becomes law, how a piece of agent-led work is briefed, run and closed, what hygiene means, how commits and pull requests are shaped, how delegated agents are budgeted), the articles that distil them into current law, and the process half: a kickoff guide, ground rules for the orchestrating session, the delegated agent and the close-out, and the forms to copy (a kickoff, a product's code standards, a bill and a bills branch, an open-questions ledger). Adopting it is one command, `init.sh --adopt constitution`, which lays `tree/` at `<instance>/constitution/`; from then on a change to the process is a bill first, and the owner enacts it.

**The codebase module** reads a product's repository with one command and writes a generated code map under the product's branch (its areas, the surfaces it exposes and one symbols leaf per area, every location a `path:line`), with a `--check` that reports drift. It is never hand-edited, only regenerated when the change that moved the source lands, and it needs Python 3.10 or later. Extractors are keyed by language; TypeScript and Go ship.

**The change-log module** is a GitHub Actions workflow that rewrites every merged pull request into one squash commit, a bubble merge and an entry in `CHANGE_LOG.md` built from the pull request's title and its commit subjects. It is the reason commit subjects take one of seven prefixes and read as product updates, and it is what makes a merged pull request citable from the tree. This repository runs the same workflow on itself.

**The graphify module** keeps one [Graphify](https://github.com/Graphify-Labs/graphify) knowledge graph per repository in a generated `graphs/` tier at the instance root, so an agent asks the graph who calls what before it greps. The graph lives in the tree, not in the repository it describes: the repository's `graphify-out/` is a link (a directory junction on Windows, a symlink elsewhere) into the tree's git-ignored working layer, so graphify's own commit hooks rebuild there without dirtying the tree, and one script rebuilds every graph offline, from scratch, and commits one snapshot per repository. The repositories are named in `.conf`, a version pin makes the graphs reproducible across machines, and `check` reports a stale snapshot or a drifted index.

**The context-retention module** gives every project in the workspace a per-clone identity, `.agents/.id.meta`: an id, a name and a date, never a path, and never committed, because committing it would hand one user's identity to every clone. Two concerns meet in it. A project can move: people rename and move folders, and an agent harness that files a project's memory and history under its path then treats the folder as a stranger; the module keeps a map in the user's home and reports a move, and an adapter turns the report into its harness's repair. And a session should open with its own instruction: the instance's `AGENTS.md` asks the agent to read a sibling project's identity and instruction the first time it touches that project, not at start, so a repository the session never enters costs it nothing; an adapter enforces that where its harness allows.

**The local module** is a branch of the private tree that belongs to the user rather than to the work: `private/local/`, holding their ideas, what they want an agent to remember about how they like to work, and plans not yet ready for a product's branch. It is a module because it is an opinion a team may decline, and a tier with conduct of its own: its `.agent` keeps what is there the user's, never copied or paraphrased into anything shareable without their say. Below its three branches it is freeform, and the linter never walks it; only its row in `private/.index.md` is checked. Adoption needs a private tree, and is refused without one; the row and the `PRIVATE_SCOPES` entry that brings it into search are the user's to add.

**The linkcheck module** asks every `http://` and `https://` URL the tree cites, once each, and reports the dead ones by file and line, so a leaf whose outside source has vanished is found rather than trusted. It needs `curl` and the network, which no core script does, and gives a different answer tomorrow for the same tree, so it is run by hand or on a schedule, never as a gate. A `.linkcheckignore` at the instance root, committed with the tree, lists the URL prefixes never asked; a leaf that rests on one outside source may name it in `_url:_` and `_accessed:_` marker lines, which the core's field query already reads.

## The worked examples

`examples/quillfeather/` is a small fictional startup's filled tree, deployed by the deployer and then filled by hand, so that you can see what the indexes look like with something in them: start at [its reader page](./examples/quillfeather/README.md). Its two products carry generated code maps, made by the codebase module from the two fictional source repositories beside it, `examples/tillwright/` and `examples/spinecard/`.

`examples/edgewing/` is the edge of the template: a two-person gliding-club company whose tree carries everything an instance can, the Claude Code adapter, the constitution pruned and adopted with its first bill, and every module an instance can adopt, its code map generated from `examples/winchbook/` beside it. Start at [its reader page](./examples/edgewing/README.md).

## How this repository checks itself

`tests/tools/deploy-smoke.sh` deploys a throwaway instance from the committed tree, lints it, updates it and proves the refusals and the ledger, lays an adapter down and boots it headless, proves the run-sheet names one release and that it ships every path the sheet reads, lints every example as of its snapshot date and regenerates every code map with a drift check, and proves the change-log module's file is the workflow this repository runs. `tests/check.sh` runs the scripts over `tests/fixture/`, a small deployed-shaped tree carrying one deliberate defect per check beside sound branches, and asserts that every invariant and smell fires on the file planted for it and nowhere else, that the summary counts match, and that search and the review agenda answer as expected; the smoke runs it as a section, so a change to a check cannot land without the fixture that proves it. `tests/tools/migrate-drill.sh` builds an instance from the last release's own tag, with the constitution adopted, two products and a private tree, and brings it across to the committed tree as the migration sheet says, in two worktrees: it must lint clean there, its registry must name what the tree holds, and the checkout it started from must be untouched until the merge. `tests/portable.sh` holds what has to be proven on every platform, written for the bash 3.2 a stock macOS ships: the Python probe, the deployer's refusal of a machine it cannot run on, and the command run by its name writing a registry that is byte for byte the file kept in `tests/registry/`. A workflow, `.github/workflows/test.yml`, runs every gate on Linux and Windows and the portable check on macOS for each pull request; it installs nothing and needs no secret. Neither `tests/` nor the smoke is ever copied into an instance. `bash scripts/cure.sh --root blueprint` and `bash scripts/smell.sh --root blueprint` lint the skeleton itself. Nothing in the repository names a real organisation, product, place or person; the examples are invented.
