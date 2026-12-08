# meta-skill-loop

Your agent skills get better as you use them, and your changes survive updates.

When a skill gets something wrong, say so, and meta-skill-loop saves it as feedback. When
you're ready, ask to refine the skill: your agent proposes a small edit based on that
feedback and applies it only if you approve. Each change is kept with its reason, so it
can be undone, carried over when the skill's author publishes a new version, or sent to
the author.

Works in Cursor, Claude Code, and Codex, for any skill: your own or someone else's.

## Install

```sh
npx skills@latest add SoulEvill/meta-skill-loop --skill meta-skill-loop \
  --agent cursor claude-code codex -g
```

This installs it for all three tools, in every project. For Cursor only, use
`--agent cursor`. It needs Node.js, Git, and bash (macOS, Linux, or WSL on Windows).

There is nothing else to set up, and nothing to add your skills to. The first few times,
your tool may ask before running `msl`, the script it uses; allow it.

## Use

Five things to say. Your agent does the rest.

| Say | What happens |
| --- | --- |
| "log feedback on pr-review: it buried the real bug under style nits" | Saved as feedback on that skill, with what happened. Logged only when you ask. |
| "refine pr-review" | Your agent shows the edit it would make. Approve it, and it becomes the skill's next version. |
| "undo that" | The last change is taken back. Also: "undo the change about nits", "go back to v2". |
| "update my skills" | Takes the authors' new versions and puts your changes back on top. You review anything that had to be rewritten. |
| "share it" | Offers your change, or a problem report, to the skill's author as a GitHub issue or pull request. You approve the exact text first. |

To look around: "meta-skill-loop status", "what changed in pr-review?", "show versions of
pr-review".

## Good to know

- **Your skills stay where they are.** Nothing about what a skill does changes without
  your approval.
- **Nothing leaves your machine unless you approve the exact text.** The record lives in
  `~/.meta-skill-loop`. In Claude Code, each logged entry also keeps a copy of the
  conversation it was logged in, so keep that folder private. "Delete what you know about
  pr-review" removes a skill's record.
- **Update your skills by asking** ("update my skills"), so your changes are kept. A plain
  `npx skills update -g` can put an author's version back in a skill's folder; your
  changes are safe, and asking puts them back.
- **Update meta-skill-loop itself:** `npx skills@latest update meta-skill-loop -g`.
- **Want more to happen on its own?** "Tell me when a skill needs work", or "just fix small
  things and tell me". Off unless you ask.
- **Nothing is locked in.** The record is plain Markdown and git, with JSON output and
  hooks for other tools: [docs/format.md](docs/format.md).
- **Uninstall:** `npx skills@latest remove meta-skill-loop -g`. Your skills keep working
  as they are; the record stays in `~/.meta-skill-loop` until you delete it.
- **Upgrading from 0.2** (three skills): remove the two old ones,
  `npx skills@latest remove meta-skill-feedback meta-skill-refine -g`, and, if you added
  it, the line that mentions meta-skill-feedback from your agent's rules.

How it works: [docs/design.md](docs/design.md). Contributing: [AGENTS.md](AGENTS.md).

[MIT](LICENSE).
