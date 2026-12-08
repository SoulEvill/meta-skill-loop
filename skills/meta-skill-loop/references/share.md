# Share with a skill's author

Offer the user's changes to a skill back to where it came from, report a problem to its author, or, for a skill the user publishes, take in the reports others sent. Nothing leaves the machine until the user approves the exact text. Run `msl` as SKILL.md says.

## Sending

1. **See what there is.** Run `msl share <name>`. It names the source, lists the user's changes not offered yet (each with why it exists) and the open feedback not reported yet. A change listed as on trial isn't ready to offer: once the user says it works, `msl confirm <name> <cN>`.
   - If it says the skill is the user's own with no source, or lives in their own git repository, tell them what it says and stop: there is nothing to send from here. In their own repository a change is an edit there, kept with `msl keep` first; then they commit and push it with git. No branch or pull request unless they ask for one.
   - If it says a newer upstream is not in the user's version yet, update first (Update, in SKILL.md), so what is sent fits the author's current text.

2. **Decide with the user what to send.**
   - **A change:** `msl share <name> --patch <cN>` is that one change as a patch, with its reason. Send one change per pull request or issue, so the author can take one and leave another. (`msl diff <name> --upstream` is all of them at once, a change on trial included.)
   - **A report:** a problem the user has not fixed themselves. Write it from the entry (`msl feedback list <name>`).

3. **Find the route.** `<owner>/<repo>` comes from the source line.
   - **The user can push there** (`gh api repos/<owner>/<repo> --jq .permissions.push` prints `true`): it is their own skill, or their team's. Make a branch in that repository and open a pull request from it; no fork. A report is an issue there.
   - **They can't:** recommend an issue unless the user asked for a pull request. An issue needs no fork, and many authors prefer to make the change themselves. A pull request needs the GitHub CLI (`gh auth status` succeeds).
   - **Not on GitHub, or sent by hand** (a team chat, an email): give the user the report text, or the patch exactly as `msl` printed it. Never shorten or retype a patch: it has to apply.

4. **Draft it, and show it.**
   - **Title:** the problem, in one line.
   - **Body:** what went wrong, written as the user ("I found…", never "the user"), with an example that has nothing from their project in it; for a change, why it helps and the patch in a `diff` block. If the patch has binary files (`GIT binary patch`), prefer a pull request, or have the user attach those files.
   - End a report with the line `msl share` printed (`<!-- meta-skill-loop report · … -->`), as it is and not in a code span, so the author can find reports like it.
   - Never paste feedback entries or conversation copies, and leave out anything private: names, paths, company or customer details. The repository may be public.
   - Show the exact title and body, and where it goes. Post only after the user approves them.

5. **Post it.**
   - **Issue, with `gh`:** `gh issue create --repo <owner>/<repo> --title "<title>" --body-file <file>`.
   - **Issue, without `gh`:** give the user a link to open and submit: `https://github.com/<owner>/<repo>/issues/new?title=<title>&body=<body>`, both URL-encoded. If the link would be over about 6,000 characters, leave the patch out of the link and give it to the user to paste.
   - **Pull request,** in a temporary folder:
     1. With push access: `gh repo clone <owner>/<repo>`, go into it, and `git switch -c <short-branch-name>` from the default branch. Without: `gh repo fork <owner>/<repo> --clone`, go into the clone, and start from upstream, not from the fork (which may carry unrelated commits): `base="$(gh repo view <owner>/<repo> --json defaultBranchRef -q .defaultBranchRef.name)"`, `git fetch upstream "$base"`, `git switch -c <short-branch-name> "upstream/$base"`.
     2. Save the patch to a file and apply it with the command from its header (`git apply --directory=<folder> <file>`). If it doesn't apply, stop and offer an issue instead.
     3. Commit with the title as the message. Before pushing, check that the pull request would carry exactly this change: the log since the base shows only your commit, and the diff touches only the skill's folder. If not, stop and tell the user.
     4. `git push -u origin <short-branch-name>`, then `gh pr create --repo <owner>/<repo> --title "<title>" --body-file <file>` (from a fork, add `--head "$(gh api user -q .login):<short-branch-name>"`).

6. **Record it, and report the link.**

   ```sh
   ~/.meta-skill-loop/bin/msl share pr-review --sent https://github.com/acme/skills/pull/7 --changes c2
   ~/.meta-skill-loop/bin/msl share pr-review --sent https://github.com/acme/skills/issues/9 --feedback fb-k3x9a2-021
   ```

   Sent by hand: say where in a few words instead of a link, `--sent "posted in the team chat" --changes c2`.

   The user's skill doesn't change. When the author takes a change, the next update drops the user's copy of it on its own.

## Receiving: "any reports on my skill?", "check the issues for pr-review"

For a skill the user publishes, reports from others arrive as issues in its repository, or are handed to the user directly (pasted, forwarded): log those the same way, with a few words on where it came from as `--from` when there is no link.

1. List the open ones: `gh issue list --repo <owner>/<repo> --state open --search "meta-skill-loop report" --json number,title,url,body`. (Any issue the user points at works the same way.)
2. For each one the user wants on the record, log it once, in your own summary of the problem:

   ```sh
   ~/.meta-skill-loop/bin/msl feedback add pr-review --from https://github.com/acme/skills/issues/9 \
     -t "Loops forever on an empty diff" --tool report <<'EOF'
   ## Observed
   …
   EOF
   ```

   msl refuses a report that is already logged. From there it is feedback like any other: refine as usual (`references/refine.md`).
