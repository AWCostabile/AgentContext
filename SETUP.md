# Setting up a knowledge tree

This is a run-sheet. It is written for a coding agent working on a user's machine, and it reads just as well for a person at a terminal. Every step has a **Run** line and a **Check** line: run the command, then confirm the check against what is now on disk before moving to the next step. Nothing here asks you to read another file and work out what to do; when a step refuses, stop and tell the user what it said.

The pinned release is `v0.6.0`. Replace it everywhere below if the user names another.

## Before you start: ask the user

Ask these questions first and keep the answers; several steps use them.

1. **Where** should the tree live? A path to a directory that does not exist yet, or is empty. This becomes the instance; its basename becomes the repository name unless the user gives one.
2. **What is the organisation called**, and how does the user want to be addressed (name, short name, pronouns, role, user name)? These fill the `MY_` lines of `.conf`.
3. **What are the catalogs**: the top-level buckets of `public/`, named in the user's own words, for example `products projects`, `apps sites`, or `clients`. Each becomes one branch of `public/` and of `private/`.
4. **A private tree on this machine, or not?** Yes for the person who runs the work (plans, kickoffs, pull-request records, the journal); no for a reader-only clone.
5. **An adapter, or none?** An adapter adds what one agent harness can enforce on top of the plain tree. With none, the tree works on convention and the linter. The deployer prints the list of adapters it ships; pick one of those names or leave it out.
6. **How the agent should speak**: how technical (`beginner`, `junior`, `mid`, `senior`) and in what tone (`casual`, `direct`, `friendly`, `reserved`). These fill the `AI_` lines.
7. **Which repositories sit beside the tree?** The folder names of the product repositories the tree will describe, each a sibling directory of the instance. They become the workspace file's folders at deploy (step 3), and every later step that reads "the repository beside the instance, as the workspace sees it" reads that file.
8. **What is the workspace called?** The one name for everything the tree describes, often the organisation's own, for example `Quillfeather`.
9. **Which three capitals stand for it?** Its designation, for example `QLF`: three letters, A to Z. It is given once, and no project in the tree may ever take it. This answer and the eighth go into the registry, `common/registry.xml`, which names the workspace, its modules and its projects with who assigned each three-letter id and when.

## 0. Requirements

**Run**

```
bash --version | head -1 && git --version && curl --version | head -1 && tar --version | head -1
for p in python python3 py; do "$p" -c 'import sys; sys.exit(sys.version_info < (3, 9))' 2>/dev/null && { "$p" --version; break; }; done
```

**Check**: five version lines, the first naming bash 4 or later and the last a Python 3.9 or later. On Windows these come from Git Bash; run every command below in it. A missing tool is the user's to install before step 1, and the deployer refuses a machine that lacks either of these two:

- **bash 4 or later.** macOS ships bash 3.2 as `/bin/bash`: install a current one and use it for every `bash` command below.
- **Python 3.9 or later**, under the name `python`, `python3` or `py`. No fifth line means none of the three runs one: the tree's own command is Python, so nothing can be deployed without it. On Windows a `python` or `python3` that opens the Store is not a Python.

## 1. Fetch the release

Work in a scratch directory the user is happy to delete afterwards.

**Run**

```
curl -fsSL https://github.com/AWCostabile/AgentContext/archive/refs/tags/v0.6.0.tar.gz | tar xz
```

**Check**: a directory `AgentContext-0.6.0/` exists and holds `init.sh`, `blueprint/AGENTS.md`, `scripts/cure.sh` and `adapters/`. (GitHub names the archive's top directory after the tag without its `v`.) Nothing else has been written anywhere.

## 2. Write the `.conf`

**Run**

```
cp AgentContext-0.6.0/blueprint/common/.conf.example ./my.conf
```

Then edit `my.conf` from the user's answers: the `AI_` lines, the `MY_` lines and `CATALOGS`. `MY_ID` is optional, the user's identity at their workplace, recorded in the registry beside their name: uncomment and fill it if they have one. Delete the `PRIVATE_SCOPES` line: the example's value names the example's own catalogs, and with the line absent the deployer derives it from `CATALOGS` plus `journal`. If the user asked for a specific search scope, respell the line instead, naming only their catalogs and `journal`. Leave `ORCH_BUDGET` as it is unless the user asked for something specific.

**Check**

```
grep -E '^(AI_TECHNICALITY|AI_TONE|MY_NAME|MY_NICK|MY_PRONOUNS|MY_ROLE|MY_USER|CATALOGS)=' my.conf | wc -l
```

prints `8`; `grep '^CATALOGS=' my.conf` shows the user's catalogs in quotes; and `grep -c '^PRIVATE_SCOPES=' my.conf` prints `0` (or, if the line was respelled, `grep '^PRIVATE_SCOPES=' my.conf` names only the user's catalogs and `journal`).

## 3. Deploy

**Run** (drop `--no-private` if the user wants a private tree; add `--adapter <name>` if they chose one; add `--name <RepositoryName>` if the directory's basename is not the name they want; one `--sibling <name>` per repository from the seventh answer; the workspace's name and its three capitals are the eighth and ninth)

```
bash AgentContext-0.6.0/init.sh --target <path> --conf ./my.conf --designation <ABC> --workspace "<name>" --sibling <name>
```

**Check**: the output is one line per stage, `copied N files`, `catalogs: <the catalogs>`, `repository: initialised on main`, `private: initialised` (or `skipped`), `workspace: <RepositoryName>.code-workspace`, `registry: <ABC> <name>` and `manifest: N core files`, then, with an adapter, `adapter: <name>` and last `done: <path>`. Without an adapter, `done: <path>` is followed by `adapters (none laid down; pass --adapter <name> for a written one):` and one line per adapter the release ships, each marked `written` or `stub`. The `repository:` line says the tree is a git repository, with no commit yet: step 5 makes the first. When `<path>` is inside a repository the user already has, the line is `repository: none initialised, the tree is inside the work tree of <directory>` and the tree is part of that repository; tell the user, since it is right only when they mean to keep the tree there. Then:

```
grep -rlE '\{\{[A-Za-z]' --exclude-dir=.git <path> | grep -v '/templates/'
```

prints nothing: no placeholder is left outside the templates directory (the core documents mention the placeholder syntax itself, which is why the check looks for a brace pair followed by a letter). `<path>/public/` holds one directory per catalog beside the two reserved branches the skeleton ships, `misc/` and `scratch-tools/`, and no `catalog/`; `<path>/common/.agentcontext` exists and its `ref=` line names the release; `<path>/<RepositoryName>.code-workspace` exists and its `folders` name the tree, the private tree when there is one, and each `--sibling`; with a private tree, `<path>/private/.git` exists. Last, the registry read back:

```
cd <path> && common/scripts/ac³ registry show
```

prints `workspace  <ABC>  <name>`, then `assigned by` with the user's name and the time of the install in UTC, then `modules: none` and `projects: none`. `ac³` is the tree's own command and the only thing that writes the registry: never edit that file by hand.

If the deployer refuses, it exits 2 and the last line of its error output, prefixed `init.sh:`, says why: a non-empty target, a designation that is not three capitals, a missing `.conf` key, a catalog name that is not lowercase letters, digits and hyphens, an adapter with no payload in this release. Fix the cause and run it again; it builds the instance in a staging directory and writes nothing to the target when it refuses.

## 4. Verify the tree

**Run**

```
cd <path> && bash common/scripts/cure.sh && bash common/scripts/smell.sh --quiet && bash common/scripts/find.sh -l
```

**Check**: `cure.sh` ends with `== VERDICT: 0 fail(s), 0 warning(s) ==`; `smell.sh` prints `== SUMMARY: 0 smell(s)` as its first line; `find.sh -l` lists the tree's tags with their counts. Anything else is a deployer defect: tell the user and keep the output.

## 5. Make the first commit

The deployer made the tree a repository in step 3, and an update refuses a tree that is not in one.

**Check** (before the commit)

```
cd <path> && git symbolic-ref --short HEAD; git rev-parse -q --verify HEAD || echo "no commit yet"
```

prints `main` and `no commit yet`. For a tree inside a repository the user already has, it prints that repository's branch and last commit instead: there, `git add -A .` takes the place of `git add -A` below, so nothing outside the tree is committed with it.

**Run** (the message is written as given, with nothing added to it, here and wherever this sheet commits)

```
cd <path> && git add -A && git update-index --chmod=+x common/scripts/ac³ && git commit -m "chore: a knowledge tree from the template"
```

The middle command records that `common/scripts/ac³` is executable, which git on Windows does not record by itself: a clone on macOS or Linux runs the command by its name.

**Check**: `git status --short` prints nothing, and the line `git ls-files -s common/scripts/ac³` prints begins `100755`. `cat .gitignore` names `/private/` and `/.conf`: the private tree is a repository of its own that this one ignores, and `.conf` is this machine's. With a private tree, `git -C private status` reports a repository on `main` with everything untracked; it takes its first commit when the user files something there.

## 6. Open it

**Run**: open `<path>/<RepositoryName>.code-workspace` in the editor. It holds the tree and, when present, the private tree as two folders; `.vscode/` carries the recommended extensions and the settings for Markdown and search.

**Check**: the editor shows `AGENTS.md` at the root. That file is the instruction every agent session in this tree reads first, and the tree is usable from here.

**The first product** is a copy of `common/templates/product` in one of the catalogs; every product after it is laid the same way. Ask the user for the product's name and its catalog.

**Run** (from the instance root)

```
cp -R common/templates/product public/<catalog>/<Name>
```

Then follow the comment at the top of the copy's `.index.md`: replace every `{{ }}` in every file of the copy, `.tags` included and inside backticks too; remove each file's guidance comment; and deal with what stands for leaves not yet written: the example rows of the Contents tables are filled or removed; the leaf `features/features.area.md` is either removed or filled and renamed `features.<area>.md`, its row respelled to match; the example term of `glossary.md` is removed, since it links a design leaf that does not exist yet and `cure.sh` would fail the dead link. Add the product's row to the Contents table of `public/<catalog>/.index.md`:

```
| [<Name>](./<Name>/.index.md) | <one-line purpose> |
```

**Check**: `grep -rn '{{' public/<catalog>/<Name>` prints nothing; `bash common/scripts/cure.sh` ends with 0 fails. Commit.

The steps below are optional modules, in the order they are best adopted: what concerns the instance and this machine first, then the process law, then the repository's workflow, then the two generated tiers with their installs, and last the user's own private branch and the link check. Each is laid down by the deployer, `init.sh --adopt <module>`, run from the scratch directory as in step 3: it copies the module to its place and records it in `common/.agentcontext` (the ledger `common/reference/updates.md` gains a line naming it), so a later update refreshes it file by file as it does the core, and in the registry, so every user of the tree sees which modules it has; the output says so in its `registry:` line. The local module is the exception: it lives in the private tree, so the registry, which is communal, does not record it. The change-log module alone is copied by hand, because it belongs to each repository rather than to the tree.

## 7. Project context retention (optional)

The context-retention module gives every project in the workspace a per-clone identity, `.agents/.id.meta` (an id, a name and a date, never a path), so an agent can keep a project's memory and history when the folder is renamed or moved, and the instance's `AGENTS.md` keeps a session's start prompt to this tree's own instruction, reading a sibling's on first touch. An instance works without it. This step asks the user for each setting rather than taking it; ask these three and keep the answers:

1. **Ignore `.agents/.id.meta` in git's global excludes?** Recommended: yes. The file is one user's identity for the folder and must never be committed; in a clone it would hand the same identity to everyone. Git's global excludes ignore it everywhere for this user alone, without touching any repository's `.gitignore`. `init` prints this reason again and asks before it writes; a no leaves the file visible to git in every project that does not ignore it itself.
2. **Which folders get an identity?** By default the instance and every folder its workspace file names (the siblings from the seventh opening answer). The user may name fewer; a folder they skip is reported by `check` as having none, never failed.
3. **Keep the start prompt to this tree's own instruction?** Measure first, and quote the number:

```
cd <path> && self="../$(basename "$PWD")/" && for d in ../*/; do [ "$d" = "$self" ] && continue; for f in "${d}CLAUDE.md" "${d}AGENTS.md"; do [ -f "$f" ] && wc -c < "$f"; done; done | awk '{ s += $1 } END { printf "%d bytes, about %d tokens of sibling instruction per session\n", s, s / 4 }'
```

   That is what every session would pay to load the siblings' instruction files at start (the instance's own `AGENTS.md` and `CLAUDE.md` are skipped), whether or not it enters those repositories (a `CLAUDE.md` that only imports its `AGENTS.md` is counted twice, so the figure is an upper bound). With the Claude Code adapter the deployed settings already keep them out (`CLAUDE_CODE_ADDITIONAL_DIRECTORIES_CLAUDE_MD` at `0`) and a hook hands a sibling's instruction over the first time the session touches it; a user who wants everything loaded at start removes that `env` line from `.claude/settings.json`. Without an adapter the rule stands in `AGENTS.md` alone.

**Run** (the first line from the scratch directory; its `cd` takes you to the instance root for the second)

```
bash AgentContext-0.6.0/init.sh --adopt context-retention --target <path> && cd <path>
bash common/modules/context-retention/meta.sh init
```

When the user is not at the terminal, `meta.sh init --yes` or `meta.sh init --no` carries the first answer instead of the prompt. Pass the folders from the second answer as paths after `init` when the user named fewer than the workspace file does.

**Check**: the deployer's output ends with `manifest: module=context-retention, …`; `<path>/.agents/.id.meta` exists and is exactly three lines, `id=`, `name=` and `created=`, with no path in it; each named folder has one too; `bash common/modules/context-retention/meta.sh check` ends with `0 fail(s)` and one `[ OK ]` line per project; `bash common/modules/context-retention/meta.sh list` prints one row per project with its path; with a yes to the first question, `git -C <path> status --short` does not list `.agents/`, and `git config --global core.excludesFile` names a file containing the line `.agents/.id.meta`. Commit `common/`: the adoption changed `common/.agentcontext` and added `common/modules/context-retention/`. The identity files and the map are never committed: the identity is this user's, and the map is this machine's.

**With the Claude Code adapter, measure the prompt-cache lifetime too.** An orchestrating session that waits on a delegated job for longer than the cache lives pays a cold write of its whole prompt on its next turn; the harness caches for five minutes by default on an API key or a cloud provider, and for an hour on a subscription within its plan.

```
bash AgentContext-0.6.0/adapters/claude-code/cache-ttl.sh <path>
```

**Check**: the second line reads `prompt cache: 1h …` or `prompt cache: 5m …`. On `5m`, ask the user whether to try for the hour: `… cache-ttl.sh <path> --apply` writes `promptCacheTtl` and `subagentPromptCacheTtl` as `"1h"` into `<path>/.claude/settings.local.json` (this machine's file; add `.claude/settings.local.json` to the instance's `.gitignore` if `git check-ignore` does not already ignore it) and probes again. If the second probe still says `5m`, the account does not grant the hour or the build predates the setting (Claude Code 2.1.242): tell the user to ask their account's administrator, and keep `ORCH_BUDGET=lean` in `.conf`, which keeps an orchestrator's waits short.

## 8. Adopt the constitution module (optional)

The constitution is the tree's law about itself: starting rulings, the articles that distil them, and the process half (a kickoff guide, ground rules by reader, the forms to copy: a kickoff, a product's code standards, a bill, an open-questions ledger). An instance works without it; with it, every later change to the process starts as a bill. Ask the user; a team that will run agent-led work wants it.

**Run**

```
bash AgentContext-0.6.0/init.sh --adopt constitution --target <path> && cd <path> && bash common/scripts/cure.sh
```

Then add one row to the index table in `<path>/AGENTS.md`, after the Rules row:

```
| [Constitution](./constitution/.index.md) | the tree's law about itself: bills, the seed rulings, the articles, the process half |
```

With a private tree, the user also copies the open-questions ledger into the journal; the deployer never writes it, and an instance without a private tree skips this:

```
cp constitution/process/templates/questions.md private/journal/ledgers/questions.md
```

then removes its guidance comment and adds its row to the Contents of `private/journal/ledgers/.index.md`, the date today's:

```
| [Open questions](./questions.md) | ledger | YYYY-MM-DD | YYYY-MM-DD | — |
```

**Check**: `<path>/constitution/.index.md`, `constitution/history/rulings/`, `constitution/articles/` and `constitution/process/` exist; `cure.sh` still ends with 0 fails; `constitution/README.md` does not exist (the module's README stays in the release, only `tree/` is laid); `grep -x module=constitution common/.agentcontext` prints the line; with the ledger copied, `bash common/scripts/review.sh` prints `Questions: none open`.

Then prune: the seed rulings ship with `_status:_ seed — adopt, amend or delete` under each H1, and the user keeps what applies and strikes the rest before the first commit. When a leaf is as the user wants it, change that line to `_status:_ adopted YYYY-MM-DD`; the status line is what freezes it (an adapter's pre-write guard lets a seed leaf be edited and blocks an adopted one), and it is also what an update reads: a leaf still exactly as the release shipped it, a seed, is replaced by the next release's seed, and any leaf the user has changed is kept and reported. The adoption steps in `AgentContext-0.6.0/modules/constitution/README.md` walk the same ground. Commit here (`AGENTS.md`, `common/`, `constitution/`), and the ledger with its row in the private repository.

## 9. Adopt the change-log module (optional)

The change-log module is a GitHub Actions workflow for any repository the user keeps on GitHub, the instance itself or a product's: every merged pull request becomes one squash commit, a bubble merge and an entry in `CHANGE_LOG.md` built from the pull request's title and its commit subjects. It is what makes a merged pull request citable from the tree. Ask the user which repositories should carry it.

**Run** (from the scratch directory, once per such repository, with `<repository>` its path and the repository on `main`)

```
mkdir -p <repository>/.github/workflows && cp AgentContext-0.6.0/modules/change-log/post-merge.yml <repository>/.github/workflows/post-merge.yml
git -C <repository> add .github/workflows/post-merge.yml && git -C <repository> commit -m "chore: the post-merge workflow squashes, bubble-merges and logs each pull request"
```

This is the one module `init.sh --adopt` refuses: the workflow lives in each repository, not in the tree, so the tree's manifest never records it.

Then the user adds a repository secret named `ACTION_TOKEN` (a fine-grained personal access token with Contents: read and write on that repository) under Settings, Secrets and variables, Actions, and checks three settings: "Allow merge commits" on, "Automatically delete head branches" off, and force pushes to `main` allowed for their account if the branch is protected. The agent cannot do these; say exactly what to click.

**Check**: `.github/workflows/post-merge.yml` is on `main` and is identical to the module's file (`cmp AgentContext-0.6.0/modules/change-log/post-merge.yml <repository>/.github/workflows/post-merge.yml` prints nothing); the secret exists; the next merged pull request leaves `main` with a `merge: pull request #<n>` bubble and a `CHANGE_LOG.md` whose first heading is that pull request's title. Every clone then re-syncs with `git fetch && git reset --hard origin/main`, never a pull. `modules/change-log/README.md` says what the workflow asks of commit subjects.

## 10. Adopt the codebase module (optional)

The codebase module keeps a generated code map of a product's repository in the tree: its source areas, the surfaces it exposes and one symbols leaf per area, every location a `path:line`. An instance works without it. Ask the user which products have a repository worth mapping; the repository sits beside the instance, as the workspace sees it, and the product's branch, `public/<catalog>/<Product>/`, is the one laid as in step 6 ("The first product").

Write the profile first, at the repository's root as `codebase.profile.json`: the product's name, its areas (a name and the path prefixes it claims; the longest prefix wins) and the sections the surfaces leaf carries. A minimal one:

```
{
  "name": "<Product>",
  "areas": [{"name": "server", "paths": ["server/"]}, {"name": "web", "paths": ["src/"]}],
  "surfaces": {"entry-points": true, "exports-per-area": true, "env-keys": true}
}
```

An area name is lowercase letters, digits and hyphens, never `map` or `surfaces`; an unknown key is refused. Without a profile each top-level directory holding source is an area; drop `--profile` then.

**Run** (the first line from the scratch directory, its `cd` taking you to the instance root; the command after it once per product, `<repository>` the product's checkout beside the instance)

```
bash AgentContext-0.6.0/init.sh --adopt codebase --target <path> && cd <path>
python common/modules/codebase/codebase.py --repo ../<repository> --into public/<catalog>/<Product>/codebase \
  --profile ../<repository>/codebase.profile.json --write-agent
```

Then add one row to the Contents table of `public/<catalog>/<Product>/.index.md`, in its alphabetical place among the rows (the table is followed by a paragraph, so a line appended to the file lands outside it):

```
| [<Product> code base](./codebase/.index.md) | the generated code map: areas, surfaces, symbols; never hand-edited |
```

and respell the tier's `.tags`, which the generator writes once with generic words, to the words a searcher would use for that code.

**Check**: `public/<catalog>/<Product>/codebase/` holds `.index.md`, `.tags`, `.agent`, `codebase.map.md`, `codebase.surfaces.md` and one `codebase.<area>.md` per area; the command `.agent` names, run again with `--check`, ends with no drift; `cure.sh` still ends with 0 fails. Commit here, and commit `codebase.profile.json` in the product's repository, where it lives.

The tier is regenerated with that command at the landing of the change that moved the source, and never hand-edited. Python 3.10 or later is the module's one requirement.

## 11. Adopt the graphify module (optional)

The graphify module keeps one Graphify knowledge graph per repository in the tree, under `graphs/<slug>/`, and links each repository's `graphify-out/` back into it, so an agent asks the graph who calls what before it greps and the repository's own graphify hooks never dirty the tree. An instance works without it. Ask the user which repositories to graph; each sits beside the instance, as the workspace sees it.

**Run** (the first line from the scratch directory, its `cd` taking you to the instance root for the rest; `<slug>` a short lowercase name per repository)

```
bash AgentContext-0.6.0/init.sh --adopt graphify --target <path> && cd <path>
printf 'GRAPHS="<slug>=../<repository>"\n' >> .conf
bash common/modules/graphify/graphs.sh home <slug>
uv tool install "graphifyy[mcp]" && graphify install
bash common/modules/graphify/graphs.sh scan
```

`home` seeds the repository's `.graphifyignore` and its `graphify-out/` ignore line, links `graphify-out` into `graphs/<slug>/live/` (a junction on Windows, a symlink elsewhere), scaffolds `graphs/` and appends the `graphs/` block to the instance's `.gitignore`. The user edits the seeded `.graphifyignore` (dependencies, build output, generated code; `graphify-out/` stays). Then add one row to the table in `AGENTS.md`:

```
| [Graphs](./graphs/.index.md) | one Graphify knowledge graph per repository: query it before grepping |
```

The install line is the user's: `graphify install` registers the `/graphify` skill with their assistant (`--platform <name>` for one other than its default), and the query server is registered once over `~/.graphify/global-graph.json`, which `scan` keeps current; `modules/graphify/README.md` says how. Pin the version `scan` reports with `GRAPHIFY_VERSION=` in `.conf` so every machine builds the same graph, then run `bash common/modules/graphify/graphs.sh scan` again so the index row carries the pin: each row of `graphs/.index.md` names the pinned version, or `unpinned`, and `check` compares the index with what `scan` would write now, so an index scanned before the pin drifts.

**Check**: `bash common/modules/graphify/graphs.sh check` ends with 0 fails and the snapshot current; `graphs/.index.md` carries one row per repository with its counts and commit; in each repository `git status` shows only `.graphifyignore` and the `.gitignore` line as new, never `graphify-out/`; `cure.sh` still ends with 0 fails. Commit here everything the step changed (`graphs/`, the `.gitignore` block, the `AGENTS.md` row and `common/`), and the two files there.

The snapshot is regenerated with `scan` at the landing of the change that moved the source, never hand-edited; the live layer may run ahead through the repository's hooks, and `check` says when it does.

## 12. Adopt the local module (optional)

The local module is a branch of the private tree that belongs to the user rather than to the work, `private/local/`: their ideas, what they want an agent to remember about how they like to work, and plans not yet ready for a product's branch. Its `.agent` keeps it theirs: nothing in it is copied or paraphrased into anything shareable without their say. Below its three branches it is freeform, and the linter never walks it. It needs a private tree: the deployer refuses it on an instance deployed with `--no-private`, and the step is skipped there. Ask the user.

**Run** (from the scratch directory)

```
bash AgentContext-0.6.0/init.sh --adopt local --target <path> && cd <path>
```

Then the user adds its row to the Contents of `private/.index.md` (until they do, `cure.sh` fails the private root with `orphan (not in private/.index.md): private/local`, C03):

```
| [Local](./local/.index.md) | personal: the user's own ideas, memories and plans; its .agent governs; never shared |
```

and adds `local` to `PRIVATE_SCOPES` in `.conf` (`PRIVATE_SCOPES="<the words already there> local"`). The scope list is what `find.sh` and the search tools search by default; with `local` in it the branch is in every search on this machine, and without it only `find.sh -p`, which searches all of `private/` regardless, reaches it. `.conf` is this machine's, so the choice is made on each. The branch and the row are committed in the private repository as any other filing; `common/.agentcontext`, which the adoption changed, is committed here.

**Check**: `private/local/.index.md`, `private/local/.agent`, `private/local/ideas/`, `private/local/memories/` and `private/local/plans/` exist; `grep -x module=local common/.agentcontext` prints the line; `bash common/scripts/cure.sh` ends with 0 fails; `bash common/scripts/find.sh -l` lists the local branch's tags among the tree's.

## 13. Adopt the linkcheck module (optional)

The linkcheck module asks every `http://` and `https://` URL the leaves in the search scope cite (`public/` and the private branches `PRIVATE_SCOPES` names; `common/`, `constitution/` and `graphs/` are not leaves and are not read), once each, and reports the dead ones by file and line. It writes nothing and needs `curl` and the network, so it is run by hand or on a schedule, never as a gate. An instance works without it. Ask the user.

**Run** (from the scratch directory, then from the instance root)

```
bash AgentContext-0.6.0/init.sh --adopt linkcheck --target <path> && cd <path>
bash common/modules/linkcheck/linkcheck.sh
```

`--all` widens the run from the search scope to every private branch. A URL that is meant to fail or cannot be reached from where the check runs (an intranet host, a page behind a login) goes in `.linkcheckignore` at the instance root, one URL prefix per line, `#` comments allowed. That file is the user's to create when the first URL needs it, and it is committed with the tree, a fact shared by every clone; no mode of the deployer writes it. A leaf that rests on one outside source may name it in two marker lines under its H1, `_url:_ <the URL>` and `_accessed:_ YYYY-MM-DD`; `bash common/scripts/find.sh -f url` then lists every source, and `find.sh -f 'accessed<YYYY-MM-DD'` those last read before a date.

**Check**: the run ends with its summary line, `linkcheck: N dead link(s) in N file(s), N url(s) asked, N ignored`, each dead link above it as `DEAD <code> <file>:<line> <url>`, and its exit code (`echo $?`) is the dead count (0 when none; 2 also for a refusal, told apart by the missing summary line); `grep -x module=linkcheck common/.agentcontext` prints the line. Commit `common/`.

## How to update

A release of the template changes the core files an instance received: everything under `common/` (`scripts/`, `rules/`, `templates/`, `reference/`, `staging/.gitignore`, `HYGIENE.md`, `.conf.example`), `.vscode/`, `AGENTS.md`, `README.md`, an adapter's payload, and every module adopted with `--adopt` (the steps above), file by file as the core. It never changes what the user has filed: `public/`, `private/`, `.conf`, the workspace file, the registry `common/registry.xml`. The tree must be in a git repository, where what the update changed is read and can be undone, and the deployer refuses one that is not: run `git init -b main` in `<path>`, commit everything as in step 5, then update. The manifest `common/.agentcontext` records the release installed and a hash of every core file, so the update can tell a file the user edited from one they left alone. (An instance deployed before the common directory keeps its manifest at the root; the update reads it there and rewrites it under `common/`.)

Always run the update with the **new** release's `init.sh`: an older one cannot read a newer layout. When the update keeps a file, it names the migration guides that apply (`migrations/<version>.md` in the template repository, one per release, read in order from the instance's own) and copies each into the instance as `common/reference/migrations/<version>.md`; they say what to finish by hand.

A release that moves things (its `MOVES` file lists a pair the instance has not crossed) is brought across with the migration sheet instead of the steps below: fetch https://raw.githubusercontent.com/AWCostabile/AgentContext/<tag>/MIGRATE.md and follow it as a run-sheet, as this one is followed. It stages the release with `init.sh --update --stage`, which prints the report below and writes the release's tree to `common/staging/<tag>/` and nothing else, then makes the update, respells the moved paths and makes the registry of a tree that has none. All of it happens in a second checkout beside the tree, on a branch named for the release; the user's own checkout changes only when they merge that branch.

**Run** (with the new tag; the deployer fetches that release itself)

```
curl -fsSL https://github.com/AWCostabile/AgentContext/archive/refs/tags/<tag>.tar.gz | tar xz
bash AgentContext-<tag without v>/init.sh --update --target <path> --ref <tag>
```

**Check**: the report ends with `update: N moved, N replaced, N kept, N added, N removed-upstream` and then `manifest: ref=<tag>, N core files` (with `, N module files (<modules>)` when modules are adopted), one line per file above them; an adopted module's files take the same verbs as the core's:

- `moved <old> -> <new>`: a core file the release moved (its `MOVES` file lists them), never edited by the user: written at the new path, the old one removed with any directory it leaves empty. The deployer deletes only a file whose bytes equal a hash it holds (the recorded one on an update, the release's on an adoption) and the root manifest it has just rewritten under `common/`; nothing else, ever;
- `kept <old> (changed locally; moved to <new>)`: a moved file the user edited; it stays at its old path, the release's copy is written at the new one, and the user brings the change across and deletes the old file;
- `replaced`: a core file the user never edited, now the new release's version;
- `kept … (changed locally)`: a core file the user edited; it is left as it was, and the user merges   the release's version by hand if they want it (`deleted locally` and `exists locally` are the same outcome for a file the user removed, or created before the release shipped one);
- `added`: a core file new in this release;
- `removed-upstream`: a core file the release no longer ships; the local copy stays;
- `removed-upstream module <name> (its files stay)`: an adopted module the release no longer ships; its `module=` line leaves the manifest and its files stay where they are.

On an instance with no registry the last line is `registry: none here; the template's MIGRATE.md makes common/registry.xml`: the update is done, and `--adopt` refuses until the registry is made.

After the summary, `run bash common/scripts/cure.sh: N kept file(s) may name moved paths` means an edited root document (an `AGENTS.md`, say) still names old paths, and `guide: migrations/<version>.md` names each guide to read, copied into `common/reference/migrations/`. An update that wrote something, or came from another release, has appended one line to `common/reference/updates.md`, `- YYYY-MM-DD — update <from> → <to>:` and the counts; `tail -n 1 common/reference/updates.md` shows it. Then run step 4 again (`cure.sh` at 0 fails) and commit:

```
cd <path> && git add -A && git update-index --chmod=+x common/scripts/ac³ && git commit -m "chore: core files updated to <tag>"
```

The middle command is step 5's, for the same reason.

`--dry-run` before `--target` prints the report and writes nothing, the ledger included, which is the way to preview.

**A module copied in by hand** (every module before `--adopt` existed) is not in the manifest, so the update leaves it alone. After the update, run the same `--adopt <module>` its step names, with the same release: a module already at its place is recorded with nothing copied, each file reported `matches` or `differs` (a differing file is then kept by every update, as an edited core file is); one still at the old place `modules/<name>/` is moved to `common/modules/<name>/` file by file, as the update moves the core, an edited file staying at its old path beside the release's copy.

## What the deployer fills

The skeleton carries `{{ }}` placeholders. The deployer resolves every one outside `common/templates/`:

| Placeholder | Becomes |
| --- | --- |
| `{{catalog}}`, `{{Catalog}}` | one branch per `CATALOGS` entry, under `public/` and `private/`, the placeholder `catalog/` removed |
| `{{REPOSITORY_NAME}}` | the workspace file's name; a sibling repository folder only with `--sibling <name>` |
| `{{TREE_NAME}}` | the repository name (`--name`, or the target directory's basename) in the reader page `README.md`'s H1; an update reads it back from the instance's workspace file's name, or the target's basename without one |
| `{{YYYY-MM-DD}}` | the install date, in the journal |
| the status page's fields | `nothing yet`, and `none` for unpushed branches |
| an example Contents row whose target is a placeholder | removed; the table keeps its header |
| a `.tags` line that is a placeholder | removed |
| the skeleton's set-up comments | removed; the deployer did what they describe |

`common/templates/` keeps its placeholders on purpose: those files are copied by hand when a branch or a product is added, and the linter never reads them as part of the tree.

The registry, `common/registry.xml`, is made at install from the two answers the flags carry, by the tree's own command, and is the instance's from then on: it is in no manifest, and no update writes, replaces, stages or reports it.

Besides the core it lays, the deployer keeps two things of its own in `common/reference/`, neither shipped nor recorded in the manifest: `updates.md`, the ledger it appends one line to per update that wrote something or came from another release and per adoption (the one file it appends to rather than replaces), and `migrations/`, the guides an update named. Both appear with the first run that writes them. Beside it, `common/staging/` is a working directory: only its `.gitignore` is laid and recorded, it ignores everything else in it, `--stage` writes a release's tree there, and the deployer never empties it.

## When a step refuses

The deployer's refusal table, every message with what it means and what to do, is `blueprint/common/reference/refusals.md` in the template repository, and `common/reference/refusals.md` in every instance it lays.
