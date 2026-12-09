# meta-skill-loop: design

Status: release 0.4.0 · 2026-12-07. The record's file and JSON formats are specified in [format.md](format.md); this page explains why they are that way.

## 1. Problem

People accumulate agent skills: their own, their team's, public ones. A skill is usually 90% right. The other 10% is small: it asks too many questions, or buries the important finding under nits. The fix is a one-line edit, but three things get in the way.

- **The feedback is lost.** It is given in the moment, in a chat. Nothing collects it per skill or keeps the evidence.
- **The edit is lost.** Change a skill you installed, and the next update overwrites it. So people don't update, or don't edit.
- **Nothing remembers what was tried.** Which complaint led to which change, and did it work? Without that, a person repeats old mistakes, and a skill can never improve on its own.

And most people use more than one agent tool.

## 2. What meta-skill-loop is

A **record for every skill**, and the few operations that keep it true. Every skill, whoever wrote it, is three things:

```
  base            the published version, untouched            (your own skill: its first version)
  your changes    a short ordered list; each has a reason     c1 "ask at most 5 questions"   held
                  and a status                                c2 "findings before nits"      offered
  the record      feedback → problems → the change that
                  tried to fix each → how that went
```

The user says five things. Each is one `msl` command; the agent adds the judgment.

| The user says | What happens |
|---|---|
| "that was wrong" | A feedback entry is written, with evidence. If the skill is new to meta-skill-loop, it is tracked from then on. |
| "make it better" | The agent reads the record, proposes the smallest edit, and after approval keeps it as a change with its reason. |
| "undo that" | The latest change, an earlier one, or an update is taken back. What it had fixed is open again. |
| "update my skills" | The author's new version comes in, and the user's changes are put back on it one by one. |
| "share it" | A change or a problem report goes to the skill's author, after the user approves the exact text. |

**One rule for when to ask:** before a judgment changes what a skill does, and before anything leaves the machine. Everything else is mechanical and can be undone, so it is done and reported in a line.

Owning a skill is not a kind. It only changes where "share" goes: a pull request to your own repository instead of an issue on someone else's.

It is **not** a skill authoring tool, an installer, or a place to host skills. It holds only its own data, and a skill never needs it to run.

## 3. Simple outside, open inside

Two audiences, two surfaces.

- **For the user: almost nothing to learn.** No setup, no "add" step, no modes. Five sentences, one status view. `msl` prints the next step after every command, so the agent doesn't have to know the model either.
- **For other tools: a published contract.** The container is opinionated: where things are stored and in what form ([format.md](format.md)). What is done with it is not. Every read command has `--json`; writes go through a few commands; hooks fire after new feedback and new versions; unknown fields are kept; and `msl remove` leaves the skill exactly as it runs. A different refining loop, an evaluation runner, or a dashboard plugs in without touching `msl`, and nobody is tied to the loop that ships here.

The loop itself (read the record, propose, keep) is three small text files in the skill. It is the part most likely to be replaced, so it holds no state of its own.

## 4. Constraints that shaped it (verified 2026-09 to 2026-12)

| | Cursor | Codex | Claude Code |
|---|---|---|---|
| User skill folders | `~/.agents/skills`, `~/.cursor/skills` (+ reads `~/.claude/skills`, `~/.codex/skills`) | `~/.agents/skills` | `~/.claude/skills` |
| Nested discovery | recursive | per directory | one level only |
| Symlinked skills | unreliable (known issue) | followed | followed |
| Shared frontmatter | `name`, `description` | `name`, `description` | `name`, `description` |

Hence:
- Skills are **managed in place**, never moved. A skill installed for several tools is one real folder (preferably in `~/.agents/skills`); other tool folders link to it, the layout the `skills` CLI itself produces.
- Metadata lives outside `SKILL.md`.
- Nothing depends on hooks in the tools or on Claude-only features.
- Everything mechanical is one bash 3.2 script with no dependencies but git; the agent only does judgment.

## 5. The model

### One git repository per skill

```
~/.meta-skill-loop/skills/<skill>/
  git/         versions (a git dir whose work tree is the skill's own folder)
  feedback/    one Markdown file per entry
  changes/     one per change
  problems/    one per named problem
```

```
  upstream:  U1 ─────────────────── U2            published versions only
               \                      \
  mine:         v1 ── v2 ── v3 ──────── v4         what the tools load
                     (c1)  (c2)      (U2 + c1' + c2')
```

- The git dir sits in the workspace with its work tree pointing at the live folder, so the folder **is** the working tree of `mine`. Tools never see a `.git`, and an installer can overwrite files without destroying history.
- Every commit on `mine` is a version (`v1`, `v2`, …). Each names the published version it is built on (a `Base:` line), so "what is my base" never depends on the shape of the history. That is what lets an update be undone, and redone, exactly.
- A skill of your own that lives in a git repository of yours changes there: a new commit in that repository that touches the skill (yours, or pulled) becomes the next version here on its own, named after the commit. Text not committed yet is live edits; keep those with `msl keep` before committing, so the reason is on record. `msl` only reads a repository of yours: it never commits there.
- Edits in the folder that aren't a version yet are *live edits*. `msl` saves them whenever it is about to act on the skill (status, feedback, refine, keep, discard, update), so nothing unversioned is lost; `msl restore` brings the last save back.
- One `msl` command at a time for the whole workspace (a lock folder; a dead holder is taken over).

### A change is a first-class thing

`msl keep` makes the live edits a version **and** a change record: a title, the reason, the feedback it fixes, and the commit that applies it to the current base. The invariant:

> your version = the base + the changes that are still yours (local, trial, offered), in order

Everything else follows from it.

- **Undo one change** reverts its commit; the others stay.
- **How it went** is computed, never stored: *held* (no complaint since), *regressed* (a later entry names it, or reopens what it fixed), *undone*, *adopted* (the author's version now has it), *folded* (carried inside a later change).
- **A problem** is a named group of entries. Its state is computed the same way: open, fixed, regressed.

This is the persistent layer: what was complained about, what was tried, what worked. `msl refine` hands all of it to whoever proposes the next change, in one call.

### Update by replay

A merge treats "your version" as one blob, and prose merges badly. Replay uses the changes instead: take the new published version, and apply each change to it in order. Each one ends one of three ways.

| Result | Meaning | Who decides |
|---|---|---|
| kept | applies as it is | nobody |
| already there | applies to nothing: the author's version has it | nobody; the change becomes *adopted* |
| does not fit | the text it edited has changed | the agent rewrites it **from its recorded reason**, and the user reviews the result |

When every change carried over as it was, the update applies at once and is reported in a line. When one was rewritten, given up, or judged to be covered by the new text, it waits for the user (`--apply`), and the live skill is untouched until then. Either way `msl undo` takes the whole update back.

A skill paragraph is one line, so two edits to the same paragraph always "don't fit". That is why the reason is stored with the change: rewriting from intent is the normal path, not the exception. One blind spot remains, and a merge has it too: a change that applies cleanly can duplicate a rule the author added elsewhere in other words.

Edits from before changes were recorded (0.3 workspaces, hand edits kept without a reason) travel as one block and are replayed the same way.

### Where a skill comes from

| kind | Source | How a new version arrives |
|---|---|---|
| `skills-cli` | the `skills` CLI: installed for the user, or for one project (`skills-lock.json`) | `msl update` runs `npx skills update` for it |
| `git` | any git repository, named with `msl source <name> <url> --path <dir>` | `msl update` fetches it (a shallow clone; nothing else is needed) |
| `plugin` | a Claude Code plugin | the plugin updates itself; msl follows the skill to the version Claude Code has installed (else the highest version folder) |
| `local` | you | never: every edit is yours |

A plugin's folder is replaced on every plugin update and old ones are deleted, so msl keeps feedback and shares reports for plugin skills but won't keep changes inside them. A skill inside your own git repository is `local` on purpose: git owns that folder's history.

Two skills with the same name (say, in two projects) are tracked under different names with `msl add <path> --as <name>`.

### Sharing, both ways

msl itself never uses the network for sharing. `msl share <name>` says what could go back: each change as a patch that applies in the author's repository, and open feedback as problem reports. The agent drafts the issue or pull request, the user approves the exact text, the agent posts it, and `msl share --sent <url>` writes down where it went (a change becomes *offered*).

- If the author takes an offered change, the next update finds it "already there" and drops it: the loop closes without anyone tracking it.
- Reports end with one fixed comment line, so an author can find them. An author who uses meta-skill-loop pulls them into their own record with `msl feedback add --from <url>` (each address once), and refines from there like any other feedback.
- Entries, conversation copies and private details never leave: a report is written fresh, in the agent's words, and shown first.

### Doing more unasked

Off by default, set per workspace or per skill with `msl auto`:

| Level | What happens when a skill is worth refining |
|---|---|
| `off` | nothing |
| `notice` | the agent says so |
| `propose` | the agent drafts the change and shows the diff |
| `try` | a small wording fix is kept **on trial** and reported at once |

"Worth refining" is computed from the record (a P0 or P1 entry, a problem with two open entries, a fix that didn't hold, three ungrouped entries) and is in the JSON as `ready`. At `try`, one complaint just logged is reason enough: the user asked for small fixes to be made, and a trial is cheap to take back. A trial is narrow by construction: text files only, 30 changed lines at most, one per skill at a time, and it is undone automatically by the first complaint that names it. "It works" (`msl confirm`) makes it an ordinary change.

This is the self-refining path, in three steps the user opts into. What msl contributes is the evidence and the safety rails; the judgment stays replaceable (§3).

## 6. Flows

- **First feedback.** `msl feedback add` on a skill msl has never seen tracks it (v1 = what is installed, plus `upstream` if it has a source) and logs the entry. A conversation msl can identify for certain is copied to `sessions/`; otherwise the agent writes the relevant exchange into the entry.
- **Refine.** `msl refine <name>` prints open feedback, problems with their state, and past changes with how each went. The agent groups entries into problems, proposes the smallest edit, applies it after approval, and runs `msl keep -m … --why … --fixes …`.
- **Where things stand.** `msl status <name>` lists every entry of the skill: open (and, when a fix was there and is gone, which change that was), fixed and by which change (and whether the author's version has it now), declined. It is worked out from the entries and the changes each time, so an undo or an update can't leave it stale.
- **Undo.** `msl undo <name>` takes back the latest version (a change or an update); `msl undo <name> cN` one earlier change; `msl rollback <name> vN` a whole version. Always a new version; the feedback the undone change fixed is open again.
- **Update.** `msl update` for everything, or one skill. A skill with live edits is skipped and named. If an installer was run directly instead (`npx skills update -g`), the author's version is live until the next `msl update`, which puts the user's changes back; status says so.
- **Share.** `references/share.md`: route by whether the user can push to the source; an issue by default, a pull request on request.
- **Stop.** `msl remove <name>` archives the record; `--forget` deletes it (after `--yes`), with the conversation copies only it used. The skill is untouched.

## 7. Decisions and accepted limits

- **Skills stay in place (no central store).** Moving skills into the workspace and deploying copies was rejected: two copies of everything, and edits made in a tool's own UI would be overwritten.
- **Capture is explicit by default.** Feedback is logged when the user asks. Unasked offers were noise in testing; `msl auto` is the opt-in.
- **Tracking is implicit.** Logging feedback on a skill starts tracking it. An "add" step the user had to remember was the most common first failure.
- **Replay, not merge** (§5). The cost: a change must stay small and carry its reason. `msl keep` asks for `--why`, and edits kept without one still work as an unnamed block.
- **Updates apply without asking when every change carried over as it was.** The agent still reports what happened, and `msl undo` takes it back. `--review` makes one wait anyway.
- **Outcomes are computed, not stored.** A stored "this worked" goes stale; a count of complaints since doesn't.
- **One skill, three reference files.** `SKILL.md` routes to `references/feedback.md`, `refine.md` and `share.md`.
- **Bash, for now.** The commands, the files and the JSON are the contract, so a port would be invisible.
- **Accepted limits:**
  - Rewriting a change is a judgment: the agent proposes, the user validates.
  - Change detection happens at `msl` calls, not when a skill is used.
  - A live edit applies to every session at once.
  - When the `skills` CLI can't reach a source it still exits successfully, so an update can report "up to date" from the last version it saw.
  - Plugin skills: feedback and reports only. The plugin folder layout is taken from the Claude Code documentation, not yet from a live plugin install.
  - A moved skill folder must be added again.
  - Conversation copies are kept whole and can be large.
- **Designed for, not built:** syncing a workspace between machines (each skill's git dir can be pushed as it is); pooling feedback across a team beyond issues; evaluations built from entries (`asked`, `observed`, `expected` are already separate sections in the JSON, and `hooks/version` is where a runner attaches).

## 7a. Distribution and releases

- **One package format.** This repository is a standard Agent Skills package: `skills/<name>/SKILL.md`. The only install is the README's `npx skills@latest add …` command. meta-skill-loop is an ordinary skill: no special kind.
- **Self-contained.** `msl` ships inside the skill (`scripts/msl`). First use runs `msl init`, which writes `~/.meta-skill-loop/bin/msl`, a launcher into the installed skill: updating the skill updates `msl`.
- **Versions.** Semver in `MSL_VERSION`; the data format has its own number (`format: 1`). A release is a tag `vX.Y.Z` on a commit on `main` (see [maintaining.md](maintaining.md)).
- **Tests.** End-to-end (`tests/run.sh`, bash 5 and macOS bash 3.2), a skills lint, a real `skills` CLI install: all three in CI on every push. Real-agent tests are manual.

## 8. What comes next

Built in 0.4: the five-sentence surface, the open contract, the record, update by replay, sharing both ways, git / project / plugin sources, and the three opt-in levels. Not built, in rough order of value:

1. **Evaluations from the record.** Turn entries into cases (what was asked, what happened, what was wanted) and run them on every new version through `hooks/version`. This is what would let `try` go beyond small wording changes.
2. **A team's pooled record.** Today the route is issues and `--from`. A shared remote for entries would let a skill's owner see everyone's feedback without anyone filing anything.
3. **Capture without being asked.** Offering to log when the user corrects a skill. It needs a per-tool mechanism (a hook, or a broader description), which is why it is last.

## 9. Prior art (2026-09)

| Project | Overlap | Gap |
|---|---|---|
| [Task Observer](https://github.com/rebelytics/one-skill-to-rule-them-all) | observes sessions, logs corrections, proposes skill improvements | Claude-centric; no source tracking, update, or contribution back |
| [claude-reflect](https://github.com/BayramAnnakov/claude-reflect) | captures corrections via hooks; `/reflect` applies them | Claude only; writes to CLAUDE.md, not per skill |
| [claude-reflect-system](https://github.com/haddock-development/claude-reflect-system), [singularity-claude](https://github.com/Shmayro/singularity-claude) | edit skills in place from corrections or scores | Claude only; no upstream story |
| [retro-skill](https://github.com/netresearch/retro-skill) | PRs learnings to the skill's source repo | Claude only; no per-skill store or update |
| [Hermes Agent](https://github.com/nousresearch/hermes-agent) | self-editing skills with a hash lock | locally edited skills skip updates forever |
| [`skills` CLI](https://github.com/vercel-labs/skills), openskills, skillkit | install/update across many agents | update overwrites local edits |
| [Anthropic skill-creator](https://github.com/anthropics/skills/blob/main/skills/skill-creator/SKILL.md) | eval → feedback → improve loop | authoring time, not in-use feedback |

Capture and in-place refinement are well covered, mostly for Claude Code only. Keeping a user's changes alive across upstream updates, remembering what each change was for and how it went, and sending evidence back to the source are essentially unaddressed. That is where meta-skill-loop aims to be useful, across all three tools.
