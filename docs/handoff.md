# Handoff

Rewritten at the end of every working session, so the next session (human or agent, local or cloud) can pick up. It's a snapshot, not a history: git log has the history. For the design, see [design.md](design.md). The code is the source of truth.

_Last updated: 2026-12-07: PR #5 (send upstream) is merged, so `main` is the full 0.3.0. A design direction for what comes next was proposed and tested, not decided (see "Under discussion")._

## Where things stand

- **0.3.0 is on `main`** (PR #4: one skill, explicit capture, a shorter README; before it, PR #1 and PR #3). **PR #5** ("send upstream") is merged too. Never tagged yet.
- **Install** follows the other Wendao skills (`SoulEvill/wendao-skills`): `npx skills@latest add SoulEvill/meta-skill-loop --skill meta-skill-loop --agent cursor claude-code codex -g`. The skills CLI's default mode keeps one real folder in `~/.agents/skills` and links Claude Code's, which is meta-skill-loop's one-folder model; `--copy` is no longer recommended.
- **One skill** (decided with the user): `SKILL.md` routes to `references/feedback.md` and `references/refine.md`, like Anthropic's skill-creator. It was three skills; an old install keeps `meta-skill-feedback` and `meta-skill-refine` after a reinstall or `npx skills update -g -y` (verified), and their old descriptions keep offering to log feedback, so `msl status` shows the command to remove them and the README's "Upgrading from 0.2" also covers the rules line 0.2 suggested.
- **Capture is explicit** (decided with the user): feedback is logged only when the user asks. The agent doesn't log or suggest it on its own. Real Claude Code runs: with the old wording, a plain correction got an offer to log in 3 of 3; with the new, no skill call and no offer in 3 of 3. Automatic capture is a later opt-in setting (design.md §8, phase 3). No setup, rules lines, or hooks.
- **README** is short: install, the loop (log feedback, refine, go back), a few facts.
- **Send upstream** (decided with the user; PR #5, merged): "send this upstream" offers a skills-cli skill's refinements to its source as a GitHub issue (default) or a PR (on request, via `gh`), after the user approves the exact text. `msl diff --upstream` names the source repo, folder, and apply command; msl stays offline. Skills in the user's own git repos are out of scope for now.
- **Stays its own repo**, separate from wendao-skills: it's a tool with its own code, tests, and releases, while wendao-skills holds prose skills. Decided with the user.
- **The core model** (design.md §5):
  - one real folder per skill; other tool folders link to it (`msl link`, with approval; copies are set aside, never deleted);
  - two kinds: `skills-cli` (installed by the `skills` CLI; reviewed upstream updates) and `local` (everything else, including skills inside a git repo);
  - four states: `clean`, `changed`, `upstream`, `missing`;
  - one workspace lock: one msl command at a time.
- **Formats** (settled before release): feedback entries (title, version, tool, conversation copy, severity `P0`–`P3`/`nit`, status `open`/`applied`/`declined`, `fixed_in`; free-form body), `workspace.yaml` with `format: 1` and a 6-character id, `skill.yaml` with `path` and `links`.
- **Tests:** `tests/run.sh` (205, bash 5 and 3.2, always with a space in `$HOME`, `TZ=UTC`), skills lint (including that the frontmatter parses as YAML: the skills CLI silently skips a skill whose description contains `: `), a real `skills` CLI install (one skill, with its references; the default layout), and a real Claude Code agent test: explicit feedback logs; with no skill named it logs on the skill used in the conversation (a repeat is logged too, citing the earlier entry) or asks which; a plain correction logs nothing, suggests nothing, and doesn't load the skill; refine proposes, changes nothing until approved, then keeps v2 with its feedback applied. Each run keeps every tool call in `transcripts/N.txt.jsonl`. Run from a Claude Code cloud session, every child `claude` run reports the parent's session id, so the test can't tell conversations apart by id (its checks are content-based) and the conversation copy it produces isn't representative. CI runs the first three on Ubuntu and macOS.

## Why the core changed (after review round 1)

The independent review found 11 issues; all were fixed with regression tests (see the PR threads). Looking across every bug found so far, most came from two features: msl syncing several physical copies of a skill between tool folders (4 bugs, 2 of them data loss), and a `git` kind that ran msl's version control on top of the user's own git repo (3 bugs). Rather than keep hardening them, both were removed:
- copies became links to one folder (the layout the `skills` CLI itself produces on update), so msl never copies files between folders;
- skills inside a git repo became ordinary `local` skills: git owns pulls and merges; what a pull brings shows up as live edits.
The per-skill locks and workspace-wide id reservation added during the review were replaced by one workspace lock.

## Decided

- Skills stay in place; meta-skill-loop never edits a skill except to apply an approved change. Replacing a separate copy with a link happens only with the user's approval.
- Versions are git commits on `mine`, created only by keep, revert, rollback, or a taken/merged update.
- Which feedback a version fixed lives only in the feedback files (`fixed_in`).
- Conversations are copied only when identified for certain (Claude Code's session id, or `--session FILE`); copies are kept whole.
- Stay on bash for now; the CLI and data formats are the contract, so a later port (Node) would be invisible to users.
- Teams: individual workspaces for now. Next is `publish` (design.md §8, phase 2), not a team repo. Evals / golden dataset: later, not designed yet.
- Docs live in `docs/`; the Wiki was rejected because cloud sessions can't push to wikis.

## Not verified yet

- Real-agent runs of revert, rollback, and update (Claude Code covers log, status, versions, refine, and keep).
- Real Cursor and Codex runs (no keys here): triggering from descriptions, following `references/feedback.md` from the skill's folder, not suggesting feedback unasked, Cursor's approval prompts, Codex's `writable_roots`, and how Codex identifies the current conversation.
- That Cursor loads a skill through a link in `~/.claude/skills` or `~/.cursor/skills` isn't needed: the real folder is in `~/.agents/skills`, which Cursor reads directly.
- Windows: WSL or Git Bash only.

## Next steps

1. Tag `v0.3.0` on `main` (the release workflow checks it matches `MSL_VERSION`).
2. The user configures repo protection from `docs/maintaining.md`.
3. The user tries it in Cursor with the README's install command: add, feedback, refine, keep, update.
4. Link meta-skill-loop from the wendao-skills README once that repo is public.
5. Then the direction in "Under discussion", once the user has made its three calls. It replaces "phase 2 (`publish`)" as the plan if accepted.

## Under discussion (2026-12-07; nothing decided, no code changed)

The user asked for an end-to-end design review. What they want, in their words: a generic layer for any skill; the less the user has to know, the better (a simple interface over a deep module); the persistent record (what was complained about, what was tried, what worked) is the missing piece for self-improving skills; the storage container can be opinionated, but access to it must be structured and open, so that someone can plug in a different improvement loop without being tied to ours.

**Proposed model** (shown to the user as a private page, "One record per skill"): every skill is a *base* (the published version, untouched), *your changes* (a short ordered list, each with a reason and a status: local only, offered, adopted), and a *record* (feedback grouped into problems, linked to the change that tried to fix each and how it went). Owner or not is not a kind: it only changes where "share" goes. The user says five things (that was wrong, make it better, undo that, update my skills, share it); msl asks only before a judgment changes a skill's behavior or before anything leaves the machine.

**Tested this session** (0.3.0, the real `skills` CLI, real GitHub skills, a throwaway `$HOME`):
- A plain `npx skills update -g` overwrites a refined skill; the change is gone from the live folder until `msl update <name>`. Status flags it. The README recommends that exact command to update meta-skill-loop; it should name the skill (`npx skills@latest update meta-skill-loop -g`).
- `msl feedback add` refuses an unmanaged skill, so first feedback is status, add, feedback add (plus the failed launcher call and `init` on a new machine).
- A project-level install (`npx skills add` without `-g`) writes `skills-lock.json` in the project with `source`, `commit`, and `skillPath`; msl treats that skill as `local`. The global lock now has `commit` too; msl reads only the folder hash.
- Two skills with the same name (two projects) can't both be managed: the workspace is keyed by name.
- A Claude Code plugin skill isn't found by name (`msl add <path>` works). Per the Claude Code docs, each plugin update gets a new versioned folder under `~/.claude/plugins/cache/<marketplace>/<plugin>/<version>/` and the old one is deleted after 14 days, so edits there don't survive.
- Eight parallel `feedback add` calls all succeeded with unique ids. 43 managed skills: `msl status` 2.5 s, one `feedback add` 0.06 s.
- Open-contract checks: an unknown header field in an entry survives `feedback mark`; `msl remove` leaves the skill as kept; plain `git --git-dir` reads a skill's history. Missing: any JSON output, a feedback list across skills, a way for a writer to add its own fields (`feedback add` rejects unknown options), a stable skill id.
- Replay prototype in plain git (cherry-pick each change onto the new upstream, `-n`, then check for an empty diff): three changes came back as kept, conflict, and already there, where `git merge` gave one conflict. Limits: a skill paragraph is one line, so two edits to one paragraph always conflict (rewriting a change from its recorded reason would be the normal path, not the exception); and a change that applies cleanly can still duplicate a rule the author added elsewhere in other words (merge has the same blind spot).
- Not tested: `gh repo fork` on a repo the user owns (the PR route always forks).

**Proposed order:** (1) simple surface: one msl command per user sentence, `feedback add` adds the skill itself, `update` for all skills, the README fix; (2) open contract: `--json`, writer identity and custom fields, a stable skill id, a format spec page; (3) the record: named changes with reason, status, outcome, and persisted problems; (4) update by replay; (5) share both ways: feedback as an issue, an owner route, importing reports; (6) more sources: the project lock, any git source, plugins; (7) the autonomy levels (it notices, it proposes, it tries).

**Waiting on the user:** apply updates without asking when no change had to be rewritten (the agent still reads and reports the result); replay instead of merge; letting approved problem reports leave the machine.
