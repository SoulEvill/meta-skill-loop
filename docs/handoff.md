# Handoff

Rewritten at the end of every working session, so the next session (human or agent, local or cloud) can pick up. It's a snapshot, not a history: git log has the history. For the design, see [design.md](design.md); for the record's format, [format.md](format.md). The code is the source of truth.

_Last updated: 2026-12-08. 0.4.0 is built on the branch `claude/exciting-feynman-a88nnt`: the design the user approved ("one record per skill") in all seven steps. Not merged, not tagged; no pull request is open._

## Where things stand

- **`main` is 0.3.0** (never tagged). **The branch is 0.4.0**: `MSL_VERSION="0.4.0"`, data `format: 1` (0.3 workspaces keep working; nothing is migrated).
- **What 0.4 is**, in the order it was built (the user approved the order and asked for all of it):
  1. **Simple surface.** Five things a user says, one `msl` command each: `feedback add` (tracks a skill the first time), `refine`, `undo`, `update` (one skill or all), `share`. One rule for when to ask: before a judgment changes what a skill does, or before anything leaves the machine. `msl` prints the next step after every command.
  2. **Open contract.** `--json` on every read command, `--field` for a writer's own header fields (`x_` is reserved for others), `hooks/feedback` and `hooks/version`, unknown fields preserved, `msl add <path> --as <name>` for two skills of one name. Published in `docs/format.md`.
  3. **The record.** `msl keep --why` makes a version and a change (`changes/cN.md`: reason, status, what it fixed, its commit). Problems (`problems/pN.md`) group entries. How a change went and a problem's state are computed, never stored.
  4. **Update by replay.** Each change is cherry-picked onto the new published version: kept, already there (adopted), or does not fit (the agent rewrites it from its reason; the user reviews; `--apply`). Applies at once when every change carried over as it was; a change that was rewritten, given up (`--skip`) or called covered (`--covered`) makes the result wait for `--apply`. Every version names its base (`Base:` line), so an update can be undone and redone.
  5. **Share both ways.** `msl share` lists what could go to the author, `--patch cN` gives one change as a patch, `--sent <url>` records where it went. `feedback add --from <url>` takes a report in, once per address.
  6. **More sources.** Project installs (`skills-lock.json`), any git repository (`msl source`), Claude Code plugins (read only: feedback and reports; msl never writes into a plugin's folder).
  7. **Doing more unasked**, off by default: `msl auto [<name>] notice|propose|try`. `try` keeps a small wording change on trial; a complaint that names it takes it back.
- **After the persona walks (2026-12-08)**, see the section below: a Change path in the skill, a late-named source finds its base, edits from before tracking are found, a skill in the user's own git repository is versioned from its commits, moved folders and copied workspaces keep their record, `msl remove --forget`, `--take-upstream --yes`.
- **Skill texts:** `SKILL.md` (a table of the sentences, change, status, undo, update, versions, auto, what is kept) and `references/feedback.md`, `refine.md`, `share.md` (`contribute.md` was renamed).
- **Docs:** `design.md` rewritten for 0.4; `format.md` is new and is a contract; the README is the five sentences.

## Reviewed and tested

- **`tests/run.sh`: 754 checks**, bash 5 here (also run with a BSD-style `awk` and with the temp folder behind a link). `tests/lint-skills.sh`, `shellcheck`, and `tests/package.sh` (real `skills` CLI) pass.
- **Seven independent reviews** (the seventh on the persona-walk changes: 18 findings, all fixed with tests except the ones listed under "Known limits") (steps 1–2, 3–4, 5–7, texts/docs with the round-4 fixes, the whole of it once more, then the fixes of that round). Each found real bugs; every finding is fixed with a regression test (sections "review round 3" to "review round 5", and the replay sections in `tests/run.sh`). The findings are in the commit messages.
- **CI runs on every push to the branch**, macOS with bash 3.2 included; all jobs are green on `e2fe486` (754 checks on both systems). Look at it after each push (`gh api "repos/SoulEvill/meta-skill-loop/actions/runs?branch=<branch>"`): the macOS job failed for several pushes in this session before anyone looked. The causes were macOS-only: `/var` is a link (paths compared as written), and macOS `awk` stops on part of a UTF-8 character. `msl` now takes `$HOME` where it really is and handles text as bytes (`LC_ALL=C`).
- **Real-agent test** (`tests/agent/run.sh claude-code`, run from a cloud session without a key: the `claude` CLI is logged in there): log, status, versions, no unasked logging, refine with approval, the change recorded with its reason, share draft, "undo that", and an update where a change has to be rewritten, shown, then applied. See the last run's result in "Not verified yet" if it is listed there.
- **Walked by hand** with the real `skills` CLI and a real GitHub skill (`vercel-labs/agent-skills`): user-level install, first feedback, keep, a plain `npx skills update -g`, `msl update`, share, a project install of the same skill.

## What the persona walks found and changed (2026-12-08)

Five kinds of user were walked through about 170 real Claude Code conversations in throwaway homes: a newcomer, a person who mostly uses other people's skills, a skill author with their own repository, a team sharing one skill, and someone building another loop on the record. What changed because of it:

- **Plain sentences went around the tool.** "Change X so it does Y" edited a skill with no record; a complaint that named a skill got a silent edit. Now the description says to use the skill before editing any skill's files, `SKILL.md` has a Change path (an asked-for change is approved: edit, `msl keep --why`, say "undo that" takes it back), and a complaint is proposed first. Measured with `tests/agent/sentences.sh` (18 sentences, each in a new conversation): the skill loaded for 11 and 12 of 18 before, 18 of 18 in five runs after; edits without a record went from 2 per run to 0; ids, versions and commands in answers fell by about two thirds.
- **False "up to date".** `msl source` on an old hand copy now finds the published text it was copied from (the source's last 300 commits) and reports it as behind. A `skills-cli` skill edited before it was tracked is found at the first update (`source_commit` from the lock, `pristine_check`); checked against a real install of `vercel-labs/agent-skills`.
- **The author's seat.** A `local` skill in a git repository of the user's: a new commit that touches it becomes a version on its own (`follow_repo`); a linked-only skill is found by name; a moved folder is followed through its link or `msl add <folder> --as <name>`.
- **Robustness.** A copied workspace works (git's work tree follows `path`), stale git locks and an empty `lock/pid` no longer block, `--apply` works from inside `merge/`, no raw `fatal:` from git on a missing folder.
- **Update.** An edit at review that removes a change is that change given up; a published version equal to the user's applies at once; `--take-upstream` lists what it drops and needs `--yes`; after an update msl says how to see what the author changed and that older open feedback may be settled.
- **Leaving.** `msl remove --forget --yes` deletes a record with the conversation copies only it used; the skill says what is stored (a copy of the whole conversation per entry in Claude Code) and how to leave.
- **For builders.** `format.md` now covers exit status, the lock to hold for direct writes, where results of their own go (`x_` folders, `--field`), states in full, hooks in the foreground, restoring an archive.

- **Where each entry stands (2026-12-09, the user's question: "I log 10 feedback, some get fixed, how would I know? And after an update with a conflict?").** Tried for real: ten entries, three changes, then an update where the author took one change and another no longer fit and was given up. The record had every fact (an entry's `status` and `fixed_in`, a change's `fixes` and `ended`) and no place that said it: status showed a count of open entries, `feedback list` printed whole records, and nothing told a reopened entry from one never fixed. Now `msl status <name>` ends with one line per entry: open (since when; or open again, naming the change that fixed it and whether it was undone or given up at an update), fixed (by which change; "the author's version has it now" when adopted), declined; the latest 10 of a long list of fixes. A change that does not fit at an update says what it fixed and that `--skip` reopens it; applying says which entries are open again and that the other open ones predate the new text. `status --json` has `fixed` and `declined` beside `open`. Nothing new is stored: it is worked out from the entries and the changes, so undo and update can't leave it stale. A real agent asked "what's fixed and what's left in review?" answered it correctly from that one command.

The harness that ran the walks was in the session's scratch folder and is gone; `tests/agent/sentences.sh` is the part that was kept.

## Decided (with the user, 2026-12-07)

- The model: base + your changes + the record. Owner or not only changes where "share" goes.
- Replay instead of merge. Updates apply without asking when nothing was rewritten.
- Approved problem reports and changes may leave the machine, after the user sees the exact text. Entries and conversation copies never do.
- The container (where and in what form things are stored) is opinionated; access is open and documented, so another loop can replace ours. Nothing ties a skill to this tool.
- Earlier decisions still hold: skills stay in place; one skill; capture only when asked; bash for now; this repo stays separate from wendao-skills.

## Waiting for the user's word

Done on judgment in the walks session; each is one line to turn back:

- **An asked-for change is applied without a proposal** ("change X so it does Y"), then recorded. Complaints still get a proposal first.
- **A skill in the user's own git repository is versioned from its commits** without asking.
- **At `try`, one complaint is enough for a trial** (the other levels still wait for a pattern).
- **A full copy of the conversation is stored with every entry** (Claude Code). It is now disclosed and deletable; whether it should be the default is open.
- `SKILL.md` grew from about 1,350 to about 2,000 words. The two rare sections (doing more unasked; what is kept and leaving) could move to a reference file; that needs a re-run of `sentences.sh`.

## Not verified yet

- **macOS by hand.** CI runs the suite there with bash 3.2 (see above for its state); nobody has used 0.4 on a Mac in a real tool yet.
- **Claude Code plugins on a real install.** The cache layout (`<cache>/<marketplace>/<plugin>/<version>/skills/<name>`), `installed_plugins.json` (`plugins["<plugin>@<marketplace>"][].installPath`) and the `.orphaned_at` marker come from documentation.
- **Cursor and Codex** real runs (no keys here).
- **`gh` flows in `references/share.md`**: the commands are checked for form, never posted for real. `gh repo fork` on a repository the user owns is untested.
- A `skills` CLI update that brings a real new version through `msl update` (the tests use a stand-in `npx`; the walk had no newer upstream to take). The git-source path was exercised with a real fetch.

## Known limits (accepted)

- From the seventh review, left as they are: `msl keep`, `undo` and `mark` are not atomic if the process is killed between the version and its record; the same workspace used from two machines gives out the same ids; hooks have no timeout.
- A team: feedback one person logged is not closed when someone else's fix arrives through an update; msl says so after the update and the agent closes what the new text settles.
- Whether the author's new text settles an entry that was open before the update is a judgment msl leaves to the agent: after an update it says how many open entries predate the new text, and the agent closes the ones it settles and tells the user which.
- An owner who also has an installed copy of their own skill is treated as a user of it (share goes through an issue or pull request).

- A skill paragraph is one line, so two edits to one paragraph never fit: rewriting a change from its reason is the normal path.
- A change that applies cleanly can still duplicate a rule the author added in other words.
- There is no command to remove a source once set (`msl source` can point it elsewhere).
- `msl update --check` on a `skills-cli` skill runs the CLI's update (the only way to see a new version), then puts your version back.
- In a project that has its own install of a skill also installed for the user, feedback by name is refused and asks for the folder.

## Next steps

0. Get the user's word on "Waiting for the user's word" above.
1. **Open a pull request** for the branch when the user wants it (not asked yet). Then merge and tag `v0.4.0` (see `maintaining.md`; the release workflow checks the tag against `MSL_VERSION`).
2. The user tries it in Cursor: feedback, refine, undo, update, share.
3. Verify the plugin layout on a machine with a real Claude Code plugin.
4. Then, from design.md §8: evaluations from the record (through `hooks/version`), a team's pooled record, capture without being asked.
