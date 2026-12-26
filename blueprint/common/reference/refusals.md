# The deployer's refusals

When the deployer refuses, it exits 2, writes nothing, and the last line of its error output, prefixed `init.sh:`, is one of these.

| Message | Meaning | What to do |
| --- | --- | --- |
| `target is not empty: <path> holds …` | the path exists and holds files other than `.conf` | choose another path, or empty it |
| `an install needs --designation <ABC> and --workspace "<name>": …` | one of the two answers the registry is made from was not given: the three capitals that stand for the workspace, and what it is called | ask the user both (the template's `SETUP.md`, "Before you start") and run again with the two flags |
| `nothing written, common/registry.xml would not be sound: …` | the designation is not three capitals, A to Z, or the workspace's name or `MY_NAME` is not one line of text; the end of the line says which | correct it and run again |
| `no .conf: copy blueprint/common/.conf.example, fill it, pass --conf` | neither `--conf` nor `<path>/.conf` was found | the template's `SETUP.md`, step 2 |
| `missing key <KEY> in <conf>` | a required `.conf` line is absent or empty | fill it and run again |
| `bad catalog …` | a `CATALOGS` entry is not `[a-z0-9-]`, is repeated, or is reserved (`catalog`, `misc`, `scratch-tools`) | rename it in `.conf` |
| `adapter '<name>' has no payload in this release` | the adapter is a stub; the list printed above it says which are written | leave `--adapter` out, or pick one marked `written` |
| `no .agentcontext at target: …` | `--update` or `--adopt` on a directory that was not deployed by this tool | deploy fresh, or write the manifest by hand from a known release |
| `<path> is not in a git repository: …` | `--update` on an instance no git repository holds, so what the update changed could be neither read nor undone; git also answers so for a directory another user owns | make it a repository and commit it, in the instance's root: `git init -b main`, `git add -A`, `git commit`; then run the update again |
| `unknown module '<name>'` | `--adopt` names no module of this release; the list printed above it says which exist | check the spelling against the list |
| `module '<name>' has no payload in this release` | the module directory holds nothing to lay down | pick another module, or another release |
| `module 'change-log' is never adopted into an instance …` | the change-log workflow belongs to a repository | the template's `SETUP.md`, the change-log step: copy `post-merge.yml` by hand |
| `module '<name>' goes into the private tree, and <path> has none` | the module lives in `private/` (the local module), and this instance was deployed with `--no-private` | adopt it on the machine that holds the private tree |
| `module '<name>' is already recorded in common/.agentcontext …` | the module was adopted before | nothing to do: `--update` refreshes it |
| `no common/registry.xml in this instance, where an adopted module is recorded: …` | `--adopt` on an instance deployed before the registry existed, which has not been given one | make the registry as the template's `MIGRATE.md` says, then adopt |
| `common/registry.xml is not sound, so nothing can be recorded in it: …` | the registry was edited by hand or merged into something the command cannot use; the end of the line is the first finding | run `common/scripts/ac³ registry check` for all of them, repair it as [HYGIENE.md](../HYGIENE.md) says for that check id, then adopt |
| `the source has no scripts/ac3-py/: …` | the release that `--from` or `--ref` names is older than the registry | use a release that ships `scripts/ac3-py/` |
| `the manifest is at the instance root, as an older release left it …` | `--adopt` on an instance deployed before the common directory, not yet updated | run the update (the template's `SETUP.md`, "How to update") first, then adopt |
| `--stage goes with --update only` | `--stage` was given to an install or an `--adopt` | add `--update`, or leave `--stage` out |
| `common/staging/<ref>/ exists: a tree of <ref> is staged already …` | a tree of that release was staged before and is still there; the deployer never empties the staging directory | finish or abandon the migration that staged it, empty `common/staging/` keeping its `.gitignore`, and run again |
| `--stage: '<ref>' cannot name a directory under common/staging/` | the release's name holds a `/` or is empty, so it cannot be a directory's name | fetch the release as an archive, or extract it to a directory named `AgentContext-<version>` |
| `bash <version> is older than 4: run init.sh with a bash 4 or later` | the deployer and the tree's scripts need bash 4, and this machine ran them with an older one; macOS ships 3.2 as `/bin/bash` | install a current bash and run the same command with it, by its path if it is not the first `bash` on `PATH` |
| `no working Python 3.9 or later (tried: python python3 py): install one and run again` | the tree's own command is Python, and none of the three names runs one at 3.9 or later: none is installed, the name is the Windows Store's stand-in that only offers an install, or the one found is older | install Python 3.9 or later so that one of the three names runs it, then run the same command again |
| `not a template source (no blueprint/AGENTS.md)` | `--from` points at something that is not a release | check the extracted directory's name and contents |
