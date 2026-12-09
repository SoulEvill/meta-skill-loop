---
name: meta-skill-loop
description: Keeps the record of the user's agent skills (feedback, every change and why, versions, updates). Use it before editing any skill's files for the user, that is when they ask to change, fix, refine or improve a skill ("change commit-msg so it …", "the pr-review skill is too slow"). Also when they ask to log feedback on a skill, to undo a change to a skill, take one back out or go back, what changed in a skill, why, or whether it helped, to update installed skills ("update my skills", "is there an update?"), to send a change or report to a skill's author or team, or handle one sent to them, about skills' status, open feedback, recurring complaints, versions or sources, to fix small things in skills unasked or to stop that, what is stored about their skills, to delete it or stop tracking, or say "meta-skill-loop" or "msl". A remark about an answer that names no skill is not a reason to use it. Log feedback only when the user explicitly asks to; don't suggest logging feedback otherwise.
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
| "log feedback on pr-review: …", "feedback on pr-review: …", "that was wrong, log it" | Read `references/feedback.md` in this skill's folder and follow it. Log only: don't change the skill. |
| "make it better", "refine pr-review", "pr-review is too slow" | Read `references/refine.md` and follow it. |
| "change pr-review so it does X" | Change, below. |
| "undo that", "pr-review got worse" | Undo, below. |
| "update my skills", "is there an update?" | Update, below. |
| "share it", "send this to its author" | Read `references/share.md` and follow it. |

The reference files are in this skill's folder, usually `~/.agents/skills/meta-skill-loop/references/`.

**When to ask.** Ask the user before a judgment changes what a skill does (a refinement you propose, rewriting or giving up a change during an update, going back to an older version), and before anything leaves their machine (an issue, a pull request). Everything else is mechanical and can be undone: do it and report it in a line. `msl` says which case you are in: follow the next step it prints.

**How to answer.** In the user's words, in a few lines: what happened, and what they can say next ("undo that"). Leave out entry and change ids, version numbers, hashes, severity levels and commands unless the user asks for them or has to choose between them.

**How it works, in one paragraph.** A skill is the published version plus the user's changes, each with its reason. Edits in a skill's folder are *live edits* until `msl keep` makes them the next version (v2, v3, …) and records them as a change (c1, c2, …). An update puts the user's changes back on top of the new published version, one by one, instead of overwriting them.

## Change: "change pr-review so it lists bugs first", "make commit-msg stop asking about pushing"

Only when the user asks for the skill itself to be changed ("change …", "make it …", "fix it so …"). Naming the skill and the change is the approval.

"Feedback on pr-review: …" or "log that" asks for an entry, not a change, even when it says what should be different: follow `references/feedback.md` and leave the skill as it is.

1. `msl path <name>` gives its folder, and starts tracking a skill that wasn't tracked. If it says the skill comes with a plugin, follow `references/refine.md` instead.
2. Make the edit, as small as the request.
3. `msl keep <name> -m "<what changed>" --why "<what they wanted and why, for someone who can't see this conversation>"`, before anything is committed with git. Add `--fixes <ids>` when it settles feedback already logged (`msl feedback list <name>`).
4. Say in a line what the skill now does, and that "undo that" takes it back.

A complaint that doesn't say what to change ("it's too slow", "the reviews are useless") is a refinement: `references/refine.md`, which proposes before it edits.

## Status: "meta-skill-loop", "status", "which skills have feedback?", "any reports?", "what keeps coming back?"

Run `msl status` and summarize it in a few lines: which skills have open feedback, and anything that needs doing (`v3*` in the table means live edits on top of v3). Every note under the table names the command that deals with it: offer it, and run it when the user agrees.
- **Live edits** (`changed`): show `msl diff <name>` and ask whether to keep or discard them (`msl keep <name> -m "<what changed>" --why "<why>"`, or `msl discard <name>`; `msl restore <name>` brings discarded edits back).
- **Where one skill's feedback stands** ("what's fixed and what's left in pr-review?"): `msl status <name>` lists every entry: open (and whether a fix was there and is gone), fixed and by which change, declined. Answer in that order, by what each entry says, not by id.
- **What was said about a skill:** `msl feedback list <name>` (open entries in full) and `msl problem list <name>` (complaints grouped; `regressed` means one came back after its fix). Report them as what people found, not as a table of ids.
- **A report someone sent** (a pasted issue, a forwarded message) about a skill the user publishes: `references/share.md`, Receiving.

## Undo: "undo that", "go back", "it was better before"

- **The latest change, or the update just taken:** `msl undo <name>`.
- **One earlier change:** `msl changes <name>` lists them with how each went; then `msl undo <name> <cN>`. Everything else stays.
- **Back to a whole version:** `msl history <name>`, confirm which, then `msl rollback <name> <vN>` (if it asks, rerun with `--yes` only when the user agrees).

The result is always a new version, and the feedback the undone change had fixed is open again. If the user says why it was worse, log that as feedback with `--change <cN>` (see `references/feedback.md`) and say that you did, so the next refinement doesn't repeat it. Take a change out with `msl undo`, never by editing the skill back by hand: only then is it on record that it was tried.

## Update: "update my skills", "update grilling", "is there an update?"

- **Everything:** `msl update`. **One skill:** `msl update <name>`. **Only look:** add `--check`.
- msl fetches the new version and puts each of the user's changes back on it. Usually it applies at once: tell the user in a line or two what the author changed and what happened to their own changes (kept, or dropped because the author's version now has them). If msl says open feedback predates the new version, close the entries the new text settles, as it says, and tell the user which.
- **It stopped at a change** ("does not fit the new text"): msl says why that change exists and which files in `~/.meta-skill-loop/skills/<name>/merge/` to edit. Rewrite the change there so the new text does what the change was for; don't just pick a side. Then `msl update <name> --continue`. If the new text already does it: `--covered`. If the user no longer wants the change: `--skip`, after asking.
- **Ready for review** (a change was rewritten, called covered, or given up): show what the skill would become (`msl diff <name> --merge`) in plain words. After the user agrees: `msl update <name> --apply`. Not now: `--abort`. The live skill is untouched until then.
- **Skipped, it has live edits:** deal with them (Status), then update that skill.
- **Run it exactly as published instead:** `msl update <name> --take-upstream` lists what of theirs that drops. Ask, then add `--yes`.
- A skill copied by hand has no source to update from. If the user knows the repository it came from: `msl source <name> <git-url> --path <folder in it>`. From then on it updates like the others.

## Versions and changes: "what changed?", "show versions", "compare v2 and v4"

- `msl changes <name>`: the user's changes, why each was made, and how each went (`msl changes <name> <cN>` for one in full).
- `msl history <name>`: every version, with the feedback it fixed and the feedback logged against it.
- `msl diff <name> v2 v4`, `msl diff <name> v2` (against the live folder), `msl diff <name> --upstream` (the user's changes against the published version).

## Doing more unasked: "tell me when a skill needs work", "just fix small things yourself", "stop doing that"

Off by default. The user's words set the level, for every skill or one (`msl auto [<name>] <level>`; `msl auto` shows them):

- "tell me when a skill needs work": `notice`. "Suggest the fix": `propose`. "Just fix small things": `try`.
- "stop", "don't change my skills on your own": `msl auto off`. Do this whenever they object to something done unasked.

From then on `msl` may end with "… is worth refining now". That note is the user's own standing request, made when they chose the level: do what it says, no more, without asking again. A change kept as a trial is reported to the user at once, with "undo that" as the way back; when they say it works, `msl confirm <name> <cN>`.

## What is kept, deleting it, leaving: "what do you store?", "delete what you know about X", "get rid of this"

- **What and where:** everything is in `~/.meta-skill-loop/` on this machine. Per skill: its versions, the changes with their reasons, the feedback, and with each feedback entry logged in Claude Code a copy of that whole conversation. Nothing is sent anywhere unless the user asks to share.
- **Stop tracking a skill:** `msl remove <name>` archives its record. **Delete what is kept about it:** `msl remove <name> --forget` says what would go (the conversations saved for it too). It can't be undone: ask, then add `--yes`.
- **Leave:** remove this skill with what installed it (`npx skills@latest remove meta-skill-loop -g`). The records stay in `~/.meta-skill-loop/` until the user deletes that folder; offer it, don't do it unasked.
- The user's skills keep working as they are, changes included. Never delete or edit a skill's folder or an installer's lock file to "remove" something.

## Rules

- Never edit a skill without the user's approval (a change they asked for is approved; the one other exception is a trial, at the level the user chose), and never without recording it with `msl keep`. Never move, delete, or rename a skill folder.
- Feedback is logged when the user asks. Two things count as asking: a report they hand you about a skill they publish, and their reason for undoing a change.
- Don't search the disk for skills: `msl add` lists them (`new` = not tracked yet), and `msl path <name>` gives a skill's folder.
- Never edit files in `~/.meta-skill-loop/` by hand. Use `msl`. The one exception is rewriting a change in `…/merge/` during an update.
- `~/.meta-skill-loop` holds private work: feedback and copies of conversations. Never copy it anywhere public.
- For scripts and other tools that read or add to the record: `msl … --json` and `docs/format.md` in github.com/SoulEvill/meta-skill-loop. Don't guess the layout.
- If `msl` can't write (for example, a sandbox blocks writes outside the project), show the command you would have run and ask the user to allow it or run it themselves. In Codex, the user can allow it once in `~/.codex/config.toml`: `writable_roots = ["<their home>/.meta-skill-loop"]` under `[sandbox_workspace_write]`.
