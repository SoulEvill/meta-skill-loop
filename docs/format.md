# The record format

meta-skill-loop keeps one record per skill: the feedback on it, the changes made to it and why, and its versions. The record is plain text and git, on the user's machine, and this page is its contract. Anything that reads or writes it the way this page says keeps working with `msl` and with every other tool that does the same: an evaluation runner, a dashboard, a different refining loop.

The container is fixed (where things are stored, and in what form). What you do with it is not: nothing here assumes the loop that ships with meta-skill-loop.

`format: 1` in `workspace.yaml` names this version of the format. Rules for change are at the end.

## Three ways in

1. **Read with `--json`.** `msl status`, `refine`, `changes`, `problem list`, `feedback list`, `history` and `share` print one JSON object each. This is the easiest way and the one to prefer.
2. **Write with `msl`.** `feedback add`, `problem add`, `keep`, `undo`, `update`, `share --sent`. They take the workspace lock, validate, and raise hook events.
3. **Read the files.** Everything below. Write files directly only where this page says you may.

Every JSON object starts with `"msl": "<version>", "format": 1`. Values are strings, except the few numbers, booleans and lists shown. Text is passed through as stored, not re-encoded: an entry that is not valid UTF-8 gives JSON that isn't either. (One-line values have control characters turned into spaces when they are written.)

Exit status: `0` done; `1` refused, failed, or (for `update`) a skill was skipped, and the output says why, an error as one `msl: …` line on standard error; `2` a command that doesn't exist. Fields can be added in later versions: ignore the ones you don't know. `workspace.yaml` carries the same `format`; an `msl` that meets a greater one stops and asks to be updated, and a reader of the files should do the same.

## Layout

```
~/.meta-skill-loop/                  (or $MSL_HOME)
  workspace.yaml                     format, id (used in feedback ids), created, auto
  skills/<skill>/
    skill.yaml                       where the skill is and where it comes from
    git/                             its versions (a git dir whose work tree is the skill's folder)
    feedback/fb-<ws>-<n>.md          one entry each
    changes/c<n>.md                  one change each
    problems/p<n>.md                 one named problem each
    merge/, replay, replay.conflicts an update in progress (internal; don't rely on them)
  sessions/                          copies of conversations (private)
  hooks/feedback, hooks/version      optional programs
  bin/msl                            the launcher: runs the msl inside the installed skill
  lock/                              there only while an msl command is working
  archive/                           records of skills no longer tracked (archive/copies/: folders `msl link` replaced)
```

Folders under your home are written as `~/…` in the files (`path`, `links`, `lock`, `session`). In JSON, `path` and `links` are whole paths; `session` stays as written.

A workspace belongs to one home on one machine: its `id` numbers the entries. It can be moved or restored from a backup (paths are kept relative to the home). Used from two machines at once, both would give out the same ids: start the second one fresh instead.

`<skill>` is the name msl knows the skill by: its own name, or the one given with `msl add <path> --as <name>` when two skills share a name. It is the `skill` in every file and JSON object.

## skill.yaml

Plain `key: value` lines; `links:` is a list and comes last.

| Field | Meaning |
|---|---|
| `name` | the skill's name here: the `<skill>` above |
| `installed_as` | the name it is installed under, when that differs |
| `kind` | `local` (your own), `skills-cli` (installed by the `skills` CLI), `git` (a folder in a git repository, set with `msl source`), `plugin` (comes with a Claude Code plugin) |
| `source_url`, `source_path`, `source_ref` | the repository it comes from, the folder in it, and a branch or tag if one was named |
| `source_commit` | for `skills-cli` skills: the commit it was installed from when it was first tracked, if the installer wrote one down. The first update compares the folder with it, so an edit made before tracking counts as the user's |
| `lock` | for `skills-cli` skills installed in a project: that project's `skills-lock.json`. Absent: the user's own lock, `~/.agents/.skill-lock.json` |
| `plugin`, `plugin_path` | for `plugin` skills: `<marketplace>/<plugin>`, and the folder inside a plugin version. msl reads a plugin's folder and never writes there |
| `path` | the one real folder the skill is loaded from |
| `links` | other tool folders that load it |
| `auto` | `off`, `notice`, `propose` or `try`, when set for this skill |
| `added` | date |

## Records: entries, changes, problems

All three are Markdown files with a header of `key: value` lines between two `---` lines, then free text. In JSON each is an object with every header field as a string, plus `body` (the text) and `sections` (each `## Heading` in the text, keyed by the heading with A–Z in lowercase and `_` for spaces and punctuation (letters of other scripts are kept as written); the same heading twice is one section; a `## ` line inside a fenced code block is text, not a heading).

One entry is on one change's `fixes` at a time: a later change kept with `--fixes` for the same entry takes it over. When a change that was undone comes back (an undo is undone), the entries it fixed are `applied` again.

### A feedback entry: `feedback/fb-<ws>-<n>.md`

| Field | Meaning |
|---|---|
| `id` | `fb-<workspace id>-<number>`, unique across the workspace |
| `skill`, `title`, `at` | which skill, one line, UTC time |
| `version` | the version it is about: `v3`, or `v3+edits` when live edits were present |
| `tool` | where it was logged: `cursor`, `codex`, `claude-code`, `report`, or any name |
| `severity` | `P0` harmful, `P1` wrong result, `P2` worked badly (default), `P3` friction, `nit` |
| `status` | `open`, `applied` (fixed; see `fixed_in`), `declined` |
| `fixed_in` | the version that fixed it |
| `base` | the published revision the skill was built on at the time |
| `problem` | the problem it belongs to (`p2`) |
| `change` | the change it complains about (`c3`) |
| `from` | the address of the report it was taken from (logged once per address) |
| `sent_to` | the address it was reported to (the latest, if it was sent more than once) |
| `session` | a private copy of the conversation |

The text is free. The shipped loop uses the sections `Asked`, `Observed`, `Expected`, `User said`, `Evidence`, `Conversation`; an evaluation can be built from `asked`, `observed` and `expected` in `sections`.

**Your own fields.** `msl feedback add … --field key=value` adds a header field (lowercase letters, digits, `_`). msl keeps fields it doesn't know through every operation. Names starting with `x_` will never be used by msl; prefer them for anything of your own.

### A change: `changes/c<n>.md`

One per change kept with `msl keep`. The text is the reason: the behavior wanted, and why.

| Field | Meaning |
|---|---|
| `id`, `skill`, `title`, `at` | `c<n>`, numbered per skill |
| `version` | the version that made it |
| `status` | part of your version: `local`, `trial` (kept unasked, undone by a complaint that names it), `offered` (sent to the author; see `sent_to`). Not part of it any more: `adopted` (the published version has it; `adopted_in` is that published revision), `undone`, `folded` (carried inside a later change; `folded_into`) |
| `was`, `ended` | the status before it ended, and the version (`vN`) that ended it |
| `fixes` | the feedback it fixed: comma-separated in the file (`none` for a change that fixed nothing), always a list in JSON (`[]` for none). `msl feedback mark <id> applied --fixed-in vN` puts the entry on the list of the change that version made; marking it open or declined takes it off |
| `commit` | the commit that applies this change on the published version your skill is built on now |
| `sent_to` | where it was offered (the latest address) |

Lines named `commit.<revision>` are msl's bookkeeping for going back across updates; they are not in the JSON, and not part of this contract.

`status` is what msl stores; JSON adds what it works out from the rest of the record, and that is the one to read for "how did it go": `outcome` is `held` (no complaint since), `regressed` (an open entry names it, or reopens a problem it fixed), `trial`, `undone`, `adopted` or `folded`; `outcome_detail` is a sentence. An entry that names a change and also sits in a problem that change fixed counts once.

**Where an entry stands** is read from both records, never stored a second time: an `applied` entry was fixed by the change whose `fixes` names it (and still is, if that change is `adopted`: the published version has the fix). A change that ends (`undone` by hand, or given up at an update) reopens what it fixed and keeps its list, so an `open` entry on the list of an `undone` change is one whose fix was there and is gone. `msl status <skill>` prints exactly this, one line per entry.

### A problem: `problems/p<n>.md`

A named group of entries: one complaint seen more than once. The text is the behavior wanted instead. Fields: `id`, `skill`, `title`, `at`. Which entries belong to it is on the entries (`problem: p1`), never stored twice.

JSON adds `state`: `open`, `fixed`, `regressed` (open again after a fix), `declined`, `empty`; and the counts `open`, `applied`, `declined`.

## Versions: the git dir

`skills/<skill>/git` is an ordinary git directory whose work tree is the skill's folder. `msl` keeps that setting in step with `path` in `skill.yaml`, so a workspace copied to another home, or a skill folder that moved (`msl add <its new folder> --as <skill>`), keeps its record. Read it with any git: `git --git-dir ~/.meta-skill-loop/skills/<skill>/git log mine` (or `msl git <skill> …`).

- **`mine`**: what the tools load. Every commit is a version, tagged `v1`, `v2`, …; the subject is `vN: <what changed>`.
- **`upstream`**: the published versions, for skills that have a source. Each commit has a line `Upstream-Rev: <revision>` in its message.
- A version's message has a line `Base: <commit on upstream>`: the published version it is built on. Versions from before 0.4 lack it, and so does the `v1` of a skill that had a source when it was first tracked; for them it is the last upstream commit in their history. A version that took an update has `upstream` as its second parent and an `Upstream-Rev:` line.
- `refs/msl/changes/c<n>` points at each change's current commit (the `commit` in its record). `refs/msl/kept/…` and `refs/msl/base/…` are msl's own, like the `commit.<revision>` lines.
- A `Base:` is normally a commit on `upstream`. Two cases name a published text found later: a source given to a hand copy (`msl source` looks the copy up in the source's history and makes that the first `upstream` commit), and a `skills-cli` skill that was edited before it was tracked (`refs/msl/base/installed`: what the installer wrote).
- A `local` skill whose folder is in a git repository of the user's gets a version when a new commit there changes it (`vN: from its repository (<commit>: <subject>)`); when that brings back the text of an earlier version, the changes made after that version are marked undone, as a rollback does. Text not committed is live edits, and so is committed text put back by a checkout. `msl` only reads that repository.

Your version is always "the base, plus the changes whose status is local, trial or offered, in order". `msl update` relies on that: it applies those commits to the new published version one by one.

Don't commit to these branches yourself. Use `msl keep`, `msl undo`, `msl update`.

## JSON, command by command

| Command | Object |
|---|---|
| `msl status [skill] --json` | `skills`: a list of `skill`, `installed_as`, `kind`, `version`, `live_edits` (bool), `state` (`clean`, `changed`, `upstream`, `missing`), `open`, `fixed`, `declined` (numbers of entries), `path`, `links` (list), `source_url`, `source_path`, `base`, `behind` (bool: a newer published version is recorded and not taken), `update_pending` (bool), `update_stopped_at` (a change id, or `rest` for edits never recorded as a change; empty when not stopped), `auto`, `ready` (list of reasons it is worth refining now) |
| `msl refine <skill> --json` | `skill`, `version`, `state`, `behind`, `update_pending`, `update_stopped_at`, `path`, `auto`, `ready`, and the lists `feedback` (open entries), `problems`, `changes` |
| `msl feedback list [skill] [--all] --json` | `feedback`: entries (open ones, or all) |
| `msl changes <skill> --json` | `skill`, `changes` |
| `msl changes <skill> <cN> --json` | `skill`, `change`: that one change |
| `msl problem list <skill> --json` | `skill`, `problems` |
| `msl history <skill> --json` | `skill`, `versions`: a list of `version`, `date`, `change`, `live` (bool), `feedback` (number logged against it), `fixes` (list), `took_upstream` |
| `msl share <skill> --json` | `skill`, `version`, `base`, `behind`, `report_line` (the line a report ends with), `source_url`, `source_path`, `changes` (local, trial, offered), `feedback` (open, not sent). For a skill of your own, `base`, `report_line` and `source_url` are empty |

## Writing

| To do this | Run |
|---|---|
| log an entry (tracks the skill if new) | `msl feedback add <skill> -t <title> [--severity …] [--tool …] [--problem pN] [--change cN] [--from <url>] [--field k=v]… < text` |
| close or reopen an entry | `msl feedback mark <id> open\|applied\|declined [--fixed-in vN]` |
| name a problem, add entries to it | `msl problem add <skill> -t <title> [--want <behavior>] [--entries ids]`, `msl problem assign <skill> <pN> <ids>` |
| make the live edits a version and a change | `msl keep <skill> -m <summary> --why <reason> [--fixes ids] [--trial]` |
| take a change back | `msl undo <skill> [cN]` |
| record what was sent to the author | `msl share <skill> --sent <url> [--changes ids] [--feedback ids]` |

`--why` may be left out of `keep`, except with `--trial`; `--trial` is refused unless the skill's level is `try` (`msl auto`). `msl update <skill> --take-upstream` needs `--yes` when it would drop changes. `msl path <skill>` prints the folder alone on standard output, and tracks the skill if it wasn't. `--field` is on `feedback add` only.

You may also write these files directly: a new entry file (with a fresh id from the same numbering), or a header field of your own on an existing record. Hold the workspace lock while you do, the way `msl` does: `mkdir ~/.meta-skill-loop/lock && echo $$ > ~/.meta-skill-loop/lock/pid`, write, then remove the `lock` folder. If `mkdir` fails, a command is running: wait and try again. (`msl` takes over a lock whose process is gone.) Leave msl's own fields, the git dir, and an update in progress to `msl`.

**Results of your own** (an evaluation's score for a version, a label, a link to a run) have two places. As a finding, log an entry: `msl feedback add <skill> -t … --tool <your tool> --field x_score=0.82`. As data, keep files of your own under `skills/<skill>/` in a folder whose name starts with `x_` (for example `x_eval/v3.json`): msl never reads, changes or deletes what is in there, except that `msl remove` moves the whole record and `--forget` deletes it.

**States, in full.** A skill's `state`: `clean` (the folder holds your current version), `changed` (it holds edits that are not a version yet), `upstream` (an installer put a published version there that is not yours; yours is safe, and `msl update` takes it from there), `missing` (the folder is gone). A problem's `state` is `regressed` when it has an open entry logged at or after the version that first fixed one of its entries (`fixed_in`); closing an entry by hand without `--fixed-in` counts as fixed at the version then current.

## Hooks

An executable `~/.meta-skill-loop/hooks/feedback` runs after an entry is logged, with the arguments `feedback <skill> <fb-id>`; `hooks/version` runs after a new version, with `version <skill> <vN>` (v1 included). They run after the command has finished and released the workspace, may call `msl`, and can't make a command fail. They run in the foreground: the command returns when the hook does, and what the hook prints is shown with the command's output, so start long work in the background. `MSL_IN_HOOK=1` is set for the hook and inherited by what it starts; unset it in a process you leave running, or its `msl` calls raise no events either. There is no event for a status change, an undo of nothing, or a removal: read `--json` for those. `msl` itself handles text as bytes (`LC_ALL=C`); a hook gets back the locale `msl` was started in. What a hook does through `msl` raises no further events: a version made by a hook does not run `hooks/version` again. This is where another loop plugs in: run an evaluation on every new version, mirror entries elsewhere, open a refinement when `ready` is not empty.

## Leaving

Nothing is tied to this tool. `msl remove <skill>` archives the record (in `archive/<skill>-<time>/`) and leaves the skill exactly as it is, your changes included. To go on with an archived record, move that folder back to `skills/<skill>/` while no command runs; `msl add` alone starts a new record at v1. `msl remove <skill> --forget` says what it would delete and, with `--yes`, deletes the record instead, with earlier archives of it and the conversation copies only its entries pointed to. The versions are a normal git repository, the rest is Markdown. A skill never needs meta-skill-loop to run.

## Stability

- Within `format: 1`, fields and commands are only added. A field keeps its meaning; a status or state value may be added, so treat unknown values as "something else", not as an error.
- A change that would break a reader gets `format: 2`, and `msl` will migrate a workspace when it first runs.
- Unknown header fields are always preserved.
