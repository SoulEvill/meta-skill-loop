---
name: meta-skill-loop
description: Feedback, version history and updates for agent skills. Use when the user asks to log or record feedback on a skill ("log feedback on pr-review", "that was wrong, record it for the skill"), to refine or improve a skill ("make grill-me better"), to undo a change to a skill or go back to a version, to take the new version of skills they installed ("update my skills", "get the latest grilling", "is there an update?"), to share a change or a report with a skill's author ("send this upstream", "open an issue for its author"), to see their skills' status, open feedback, versions or changes, to say where a skill comes from, to add or stop tracking skills, or says "meta-skill-loop" or "msl". Log feedback only when the user explicitly asks to; don't suggest logging feedback otherwise.
---

# meta-skill-loop

meta-skill-loop keeps a record for each of the user's skills: the feedback on it, every change made to it and why, and how each change went. Skills stay where their tools load them, and meta-skill-loop **never edits a skill except to apply a change the user approved**. Its own data lives in `~/.meta-skill-loop/`.

All bookkeeping goes through one script, `msl`. Run it as `~/.meta-skill-loop/bin/msl <command>`, exactly like that (not through `bash`), so one approval in the tool covers every call. Just run it: don't check for files first.

Only if it fails because that file doesn't exist (the very first use), set it up once by trying these in order until one works, then run your command again:

```sh
bash ~/.agents/skills/meta-skill-loop/scripts/msl init
bash ~/.claude/skills/meta-skill-loop/scripts/msl init
bash ~/.cursor/skills/meta-skill-loop/scripts/msl init
```

If none works, use the folder your tool loaded this skill from: `bash <that folder>/scripts/msl init`. If `init` fails because it can't write (a sandbox), don't try the others: see the last rule below.

## What the user says, and what you do

| The user says | You do |
|---|---|
| "that was wrong", "log feedback on pr-review: …" | Read `references/feedback.md` in this skill's folder and follow it. |
| "make it better", "refine pr-review" | Read `references/refine.md` and follow it. |
| "undo that", "pr-review got worse" | Undo, below. |
| "update my skills", "is there an update?" | Update, below. |
| "share it", "send this to its author" | Read `references/share.md` and follow it. |

The reference files are in this skill's folder, usually `~/.agents/skills/meta-skill-loop/references/`.

**When to ask.** Ask the user before a judgment changes what a skill does (a refinement, rewriting or giving up a change during an update, going back to an older version), and before anything leaves their machine (an issue, a pull request). Everything else is mechanical and can be undone: do it and report it in a line. `msl` says which case you are in: follow the next step it prints.

**How it works, in one paragraph.** A skill is the published version plus the user's changes, each with its reason. Edits in a skill's folder are *live edits* until `msl keep` makes them the next version (v2, v3, …) and records them as a change (c1, c2, …). An update puts the user's changes back on top of the new published version, one by one, instead of overwriting them.

## Status: "meta-skill-loop", "status", "which skills have feedback?"

Run `msl status` and summarize it in a few lines: each skill's version (`v3*` means v3 plus live edits), open feedback, and state. Every note under the table names the command that deals with it: offer it, and run it when the user agrees.
- **Live edits** (`changed`): show `msl diff <name>` and ask whether to keep or discard them (`msl keep <name> -m "<what changed>" --why "<why>"`, or `msl discard <name>`; `msl restore <name>` brings discarded edits back).
- A skill doesn't have to be added first: logging feedback on it starts tracking it. `msl add` lists what is installed (`new` = not tracked yet).

## Undo: "undo that", "go back", "it was better before"

- **The latest change, or the update just taken:** `msl undo <name>`.
- **One earlier change:** `msl changes <name>` lists them with how each went; then `msl undo <name> <cN>`. Everything else stays.
- **Back to a whole version:** `msl history <name>`, confirm which, then `msl rollback <name> <vN>` (if it asks, rerun with `--yes` only when the user agrees).

The result is always a new version, and the feedback the undone change had fixed is open again. If the user says why it was worse, log that as feedback with `--change <cN>` (see `references/feedback.md`), so the next refinement doesn't repeat it.

## Update: "update my skills", "update grilling", "is there an update?"

- **Everything:** `msl update`. **One skill:** `msl update <name>`. **Only look:** add `--check`.
- msl fetches the new version and puts each of the user's changes back on it. Usually it applies at once: tell the user in a line what happened to their changes (kept, or dropped because the author's version now has them).
- **It stopped at a change** ("does not fit the new text"): msl says why that change exists and which files in `~/.meta-skill-loop/skills/<name>/merge/` to edit. Rewrite the change there so the new text does what the change was for; don't just pick a side. Then `msl update <name> --continue`. If the new text already does it: `--covered`. If the user no longer wants the change: `--skip`, after asking.
- **Ready for review** (a change was rewritten, called covered, or given up): show what the skill would become (`msl diff <name> --merge`) in plain words. After the user agrees: `msl update <name> --apply`. Not now: `--abort`. The live skill is untouched until then.
- **Skipped, it has live edits:** deal with them (Status), then update that skill.
- **Run it exactly as published instead:** `msl update <name> --take-upstream` lists the changes of theirs this drops. Ask, then add `--yes` (they stay in the history).
- A skill copied by hand has no source to update from. If the user knows the repository it came from: `msl source <name> <git-url> --path <folder in it>`. From then on it updates like the others.

## Versions and changes: "what changed?", "show versions", "compare v2 and v4"

- `msl changes <name>`: the user's changes, why each was made, and how each went (`msl changes <name> <cN>` for one in full).
- `msl history <name>`: every version, with the feedback it fixed and the feedback logged against it.
- `msl diff <name> v2 v4`, `msl diff <name> v2` (against the live folder), `msl diff <name> --upstream` (the user's changes against the published version).

## Doing more unasked: "tell me when a skill needs work", "just fix small things"

Off by default. `msl auto [<name>] notice|propose|try|off` sets it for every skill or one; `msl auto` shows the levels. When `msl` then prints "… is worth refining now", do what that note says for its level, no more. A change kept as a trial is reported to the user at once, with "undo that" as the way back; when they say it works, `msl confirm <name> <cN>`.

## Stop tracking: "remove grill-me from meta-skill-loop"

`msl remove <name>` archives its record; `msl remove <name> --forget` deletes it, with the conversations saved for it. The skill itself is untouched either way.

## Rules

- Never edit a skill without the user's approval (the one exception is a trial, at the level the user chose). Never move, delete, or rename a skill folder.
- Don't search the disk for skills: `msl add` lists them, and `msl path <name>` gives a tracked skill's folder.
- Never edit files in `~/.meta-skill-loop/` by hand. Use `msl`. The one exception is rewriting a change in `…/merge/` during an update.
- `~/.meta-skill-loop` holds private work: feedback and copies of conversations. Never copy it anywhere public.
- If `msl` can't write (for example, a sandbox blocks writes outside the project), show the command you would have run and ask the user to allow it or run it themselves. In Codex, the user can allow it once in `~/.codex/config.toml`: `writable_roots = ["<their home>/.meta-skill-loop"]` under `[sandbox_workspace_write]`.
