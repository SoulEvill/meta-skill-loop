# Refine a skill

Turn what has been logged about a skill into a small, approved change, recorded with its reason and the feedback it fixes. Run `msl` as SKILL.md says.

## Steps

1. **Get the whole picture in one call.** Run `msl refine <name>`. It prints the skill's state, the problems already named, the open feedback, the changes made so far with how each went, and what to do next.
   - If the skill isn't tracked yet, `msl add <name>` first. If nothing is logged and the user just made a complaint, that complaint is the brief: propose from it (step 3), and put it in `--why` when you keep the change. Don't log it unless they ask.
   - If it starts with "Deal with this first" (live edits, a waiting update), do that first.
   - If it says the skill comes with a plugin, don't edit it: its folder is replaced with every plugin version. Offer what msl prints instead: report the problem to the author, or refine a copy of the user's own.
   - An entry's `session` is a copy of the conversation it came from. Read it only when the entry itself isn't enough.
   - Read the live skill: its folder is on the `folder:` line.

2. **Name the problems.** Group open entries that are the same complaint, and give the group a name and the behavior wanted instead:

   ```sh
   ~/.meta-skill-loop/bin/msl problem add pr-review -t "Correctness buried under style nits" \
     --want "Report correctness issues first; style only when asked" --entries fb-k3x9a2-012,fb-k3x9a2-015
   ```

   One more case of a problem already named: `msl problem assign <name> <pN> <fb-ids>`. Then show the user a short brief: each problem in a line of plain words, how often it came up, and the behavior wanted.

   A single entry is a data point, not a pattern. Propose a change for it only if it's `P0` or `P1`, or the user asks. If nothing qualifies, show the brief and ask what to act on.

3. **Propose the smallest edit per problem.** Show a diff, or before and after, of exactly what would change. Keep the skill's voice and structure. Sharpen existing instructions rather than adding sections, and never rewrite the whole skill.
   - Look at "Changes so far" first. Don't propose again what was undone or marked `regressed`: it was tried and it drew a complaint. A problem marked `regressed` came back after its fix, so the fix needs a different idea, not more of the same.
   - If the user has a skill-authoring skill (for example, a skill creator), you may hand it the brief and let it draft the edit. Either way, show the proposal before changing anything.
   - If the feedback suggests the skill is fundamentally wrong for the job, say so and let the user decide.

4. **Apply only after approval, one problem at a time.** Edit the files in the skill's folder for one problem. Run `msl diff <name>` to confirm the change, then:

   ```sh
   ~/.meta-skill-loop/bin/msl keep pr-review -m "Correctness first" \
     --why "Reviews buried real bugs under style nits; correctness goes first, style only when asked" \
     --fixes fb-k3x9a2-012,fb-k3x9a2-015
   ```

   - `--why` is the behavior wanted and the reason, in a sentence. A later update uses it to carry the change onto the author's new text, so write it for someone who can't see this conversation.
   - `keep` takes every live edit, so keep one problem's change before starting the next. Each change then maps cleanly to its reason and its feedback.
   - The user wants to try it before deciding: leave it as a live edit. Later, keep it or `msl discard <name>`.
   - Feedback the user decides not to act on: `msl feedback mark <id> declined`.

5. **Close out.** Say what the skill now does differently and what is still open, in a few lines of plain words. If the skill has a source (the `source:` line), add that updates will carry this change along, and that it can be offered to the author ("share it").

## Rules

- Never change a skill before the user approves the proposed edit. Two exceptions. The user asked for one specific change: that is the approval (SKILL.md, Change). Or msl printed a note that says to make a small change on trial: the user chose that with `msl auto`, so act on it. Keep it with `--trial`, and tell the user at once what changed and that "undo that" takes it back.
- Don't paste raw feedback or conversation copies into anything that leaves the machine.
- If the user regrets a change: `msl undo <name> <cN>` undoes just that change and reopens the feedback it fixed.
