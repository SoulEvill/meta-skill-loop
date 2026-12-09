#!/usr/bin/env bash
# End-to-end tests for msl, run in a throwaway $HOME.
# TEST_BASH picks the interpreter under test (CI uses /bin/bash 3.2 on macOS).
set -euo pipefail
export TZ=UTC   # history dates are compared with `date -u`

REPO="$(cd "$(dirname "$0")/.." && pwd -P)"
SH="${TEST_BASH:-bash}"
pass=0
fail=0

ok() { pass=$((pass + 1)); printf '  ok   %s\n' "$1"; }
bad() { fail=$((fail + 1)); printf '  FAIL %s\n' "$1"; [ -z "${2:-}" ] || printf '%s\n' "$2" | sed 's/^/       /'; }
check() { # description, command...
  local d="$1" out
  shift
  if out="$("$@" 2>&1)"; then ok "$d"; else bad "$d" "$out"; fi
}
has() { # description, haystack, needle
  if grep -qF -- "$3" <<<"$2"; then ok "$1"; else bad "$1" "$2"; fi
}
lacks() {
  if grep -qF -- "$3" <<<"$2"; then bad "$1" "$2"; else ok "$1"; fi
}
fails() { ! "$@" >/dev/null 2>&1; }                  # command...
fails_on() { local in="$1"; shift; ! printf '%s' "$in" | "$@" >/dev/null 2>&1; }  # stdin, command...
msl() { "$SH" "$HOME/.meta-skill-loop/bin/msl" "$@"; }

HOMES=""
cleanup() { # the throwaway homes made here, and nothing else
  local h
  cd /
  printf '%s\n' "$HOMES" | while IFS= read -r h; do
    case "$h" in */"msl home."??????) rm -rf "$h"; [ ! -L "$h.link" ] || rm -f "$h.link" ;; esac
  done
}
trap cleanup EXIT
new_home() {
  # A space in the path on purpose: macOS user names and folders often have one.
  HOME="$(mktemp -d "${TMPDIR:-/tmp}"/"msl home.XXXXXX")"
  HOME="$(cd "$HOME" && pwd -P)"   # where it really is (macOS: /var is a link), as msl prints it
  HOMES="$HOMES
$HOME"
  export HOME
  unset MSL_HOME CLAUDE_CODE_SESSION_ID CLAUDECODE
  export MSL_BASH="$SH"   # the launcher runs msl with the bash under test
  cd "$HOME"
}

skill() { # dir name [body]
  mkdir -p "$1"
  printf -- '---\nname: %s\ndescription: test skill %s\n---\n\n# %s\n%s\n' "$2" "$2" "$2" "${3:-Do the thing.}" > "$1/SKILL.md"
}

state_of() { msl status "$1" | awk -v n="$1" '$1 == n { print $5 }'; }
version_of() { msl status "$1" | awk -v n="$1" '$1 == n { print $3 }'; }
open_trial_of() { grep -l '^status: trial$' "$HOME/.meta-skill-loop/skills/$1/changes/"c*.md | sed 's#.*/##; s#\.md$##'; }
fb() { printf 'fb-%s-%s' "$(awk '/^id: /{ print $2 }' "$HOME/.meta-skill-loop/workspace.yaml")" "$1"; }

lock() { # name rev
  mkdir -p "$HOME/.agents"
  printf '{"version":3,"skills":{"%s":{"source":"acme/skills","sourceUrl":"https://github.com/acme/skills.git","skillPath":"skills/%s/SKILL.md","skillFolderHash":"%s"}}}' \
    "$1" "$1" "$2" > "$HOME/.agents/.skill-lock.json"
}

echo "install and first use"
new_home
skill "$HOME/.cursor/skills/grill-me" grill-me "Ask hard questions."
# Two separate copies (a --copy install, or by hand); the launcher tests below rely on it.
for t in "$HOME/.agents/skills" "$HOME/.claude/skills"; do mkdir -p "$t" && cp -R "$REPO"/skills/* "$t/"; done
"$SH" "$HOME/.agents/skills/meta-skill-loop/scripts/msl" init >/dev/null
check "first use installs the msl launcher" test -x "$HOME/.meta-skill-loop/bin/msl"
check "launcher runs the installed skill, not the clone" fails grep -qF "$REPO" "$HOME/.meta-skill-loop/bin/msl"
check "workspace has a format version" grep -q '^format: 1$' "$HOME/.meta-skill-loop/workspace.yaml"
check "workspace has a 6-character id" grep -Eq '^id: [a-z0-9]{6}$' "$HOME/.meta-skill-loop/workspace.yaml"
check "first use manages nothing by itself" test -z "$(ls "$HOME/.meta-skill-loop/skills")"
has "meta-skill-loop's own skills are not nagged as unmanaged" "$(msl status)" "1 installed skill folder(s) not tracked yet"
lacks "no leftover note on a clean install" "$(msl status)" "left over"
skill "$HOME/.agents/skills/meta-skill-feedback" meta-skill-feedback "Log feedback (0.2)."
skill "$HOME/.agents/skills/meta-skill-refine" meta-skill-refine "Refine (0.2)."
out="$(msl status)"
has "a user-level leftover from 0.2 gets the -g command to remove it" "$out" "Remove it: npx skills@latest remove meta-skill-feedback -g"
has "each leftover gets its own note" "$out" "Remove it: npx skills@latest remove meta-skill-refine -g"
has "the note also covers the old rules line" "$out" "the line mentioning meta-skill-feedback from your agent rules"
has "they aren't counted as unmanaged" "$out" "1 installed skill folder(s) not tracked yet"
out="$(msl add)"
lacks "add doesn't list meta-skill-feedback" "$out" "new      meta-skill-feedback"
lacks "add doesn't list meta-skill-refine" "$out" "new      meta-skill-refine"
lacks "add doesn't list meta-skill-loop itself" "$out" "new      meta-skill-loop"
has "add shows the leftover note too" "$out" "left over from meta-skill-loop 0.2"
has "one folder is counted in the singular" "$out" "1 skill folder found, 1 not tracked yet"
rm -rf "$HOME/.agents/skills/meta-skill-feedback" "$HOME/.agents/skills/meta-skill-refine"
mkdir -p "$HOME/proj02" && git -C "$HOME/proj02" init -q
skill "$HOME/proj02/.cursor/skills/meta-skill-refine" meta-skill-refine "Refine (0.2)."
out="$(cd "$HOME/proj02" && msl status)"
has "a leftover in a project says to delete that folder" "$out" "Delete that folder"
lacks "and doesn't suggest the -g command for it" "$out" "remove meta-skill-refine -g"
rm -rf "$HOME/proj02"
# A user-level link to a folder outside the skill folders: only the link is to go.
skill "$HOME/src/skills/meta-skill-feedback" meta-skill-feedback "Log feedback (0.2)."
ln -s "$HOME/src/skills/meta-skill-feedback" "$HOME/.claude/skills/meta-skill-feedback"
out="$(msl status)"
has "a linked leftover: remove just the link" "$out" "Remove just the link: rm ~/.claude/skills/meta-skill-feedback."
has "and its source is said to be kept" "$out" "/src/skills/meta-skill-feedback itself is kept"
lacks "never tells the user to delete the link's source" "$out" "Delete that folder"
lacks "nor the -g command, which isn't about this link" "$out" "remove meta-skill-feedback -g"
rm "$HOME/.claude/skills/meta-skill-feedback" && rm -rf "$HOME/src"
# The skills CLI's own layout: a real folder, and a Claude Code link to it. One note, for the real one.
skill "$HOME/.agents/skills/meta-skill-refine" meta-skill-refine "Refine (0.2)."
ln -s "$HOME/.agents/skills/meta-skill-refine" "$HOME/.claude/skills/meta-skill-refine"
out="$(msl status)"
has "the CLI's layout gets the -g command" "$out" "Remove it: npx skills@latest remove meta-skill-refine -g"
lacks "and no separate note for its link" "$out" "Remove just the link"
rm "$HOME/.claude/skills/meta-skill-refine" && rm -rf "$HOME/.agents/skills/meta-skill-refine"
lacks "the note goes away once they're removed" "$(msl status)" "left over"

echo "add"
has "add with no name lists unmanaged skills" "$(msl add)" "new      grill-me"
before="$(cat "$HOME/.cursor/skills/grill-me/SKILL.md")"
has "add a plain folder as local" "$(msl add grill-me)" "added grill-me (local) as v1"
check "add leaves the skill file untouched" test "$(cat "$HOME/.cursor/skills/grill-me/SKILL.md")" = "$before"
check "no .git inside the skill folder" test ! -e "$HOME/.cursor/skills/grill-me/.git"
check "adding twice fails" fails msl add grill-me
check "add unknown skill fails" fails msl add nope
check "status of unmanaged skill fails" fails msl status nope
has "state clean after add" "$(state_of grill-me)" "clean"

echo "feedback"
printf '## Asked\ngrill me\n\n## Observed\n14 questions\n' | msl feedback add grill-me -t "Too many questions" --tool cursor --severity P1 >/dev/null
f1="$HOME/.meta-skill-loop/skills/grill-me/feedback/$(fb 001).md"
check "entry id is workspace id + sequence" test -f "$f1"
check "entry is open" grep -q '^status: open$' "$f1"
check "entry records the title" grep -q '^title: Too many questions$' "$f1"
check "entry records the version" grep -q '^version: v1$' "$f1"
check "entry records the tool" grep -q '^tool: cursor$' "$f1"
check "entry records the severity" grep -q '^severity: P1$' "$f1"
check "entry keeps the body as written" grep -q '^## Observed$' "$f1"
echo x | msl feedback add grill-me -t second >/dev/null
f2="$HOME/.meta-skill-loop/skills/grill-me/feedback/$(fb 002).md"
check "severity defaults to P2" grep -q '^severity: P2$' "$f2"
check "a title is required" fails_on x msl feedback add grill-me
check "empty body rejected" fails_on "" msl feedback add grill-me -t t
check "bad severity rejected" fails_on x msl feedback add grill-me -t t --severity huge
check "feedback on a skill that isn't installed is rejected" fails_on x msl feedback add nope -t t
has "and says how to list the installed ones" "$(echo x | msl feedback add nope -t t 2>&1 || true)" "List the installed ones: msl add"
check "feedback --version rejects an unknown version" fails_on x msl feedback add grill-me -t t --version v9
msl feedback mark "$(fb 002)" declined >/dev/null
check "mark sets the status" grep -q '^status: declined$' "$f2"
lacks "list shows open entries only" "$(msl feedback list grill-me)" "title: second"
has "list --all shows every entry" "$(msl feedback list grill-me --all)" "title: second"
check "mark rejects an unknown status" fails msl feedback mark "$(fb 002)" candidate

echo "conversation copies"
mkdir -p "$HOME/.claude/projects/some-project"
echo '{"turn":"record this"}' > "$HOME/.claude/projects/some-project/cur-id.jsonl"
sleep 1; echo '{"turn":"another chat"}' > "$HOME/.claude/projects/some-project/other-chat.jsonl"
out="$(echo x | CLAUDE_CODE_SESSION_ID=cur-id msl feedback add grill-me -t s1)"
has "claude code: the current conversation is copied" "$out" "-cur-id.jsonl"
copied() { find "$HOME/.meta-skill-loop/sessions" -name "*-$1" 2>/dev/null; }
check "the copy is kept in the workspace" grep -q 'record this' "$(copied cur-id.jsonl)"
check "the entry points to the copy" grep -q '^session: ~/.meta-skill-loop/sessions/[0-9a-f]*-cur-id.jsonl$' "$HOME/.meta-skill-loop/skills/grill-me/feedback/$(fb 003).md"
check "inside claude code the tool is detected" grep -q '^tool: claude-code$' "$HOME/.meta-skill-loop/skills/grill-me/feedback/$(fb 003).md"
check "a newer, unrelated conversation is not taken" test -z "$(copied other-chat.jsonl)"
mkdir -p "$HOME/.codex/sessions/2026/09/28" && echo '{"turn":"codex chat"}' > "$HOME/.codex/sessions/2026/09/28/rollout-1.jsonl"
has "without a known current session nothing is guessed" "$(echo x | msl feedback add grill-me -t s2 --tool codex)" "no conversation copied"
check "so no unrelated conversation is stored" test -z "$(copied rollout-1.jsonl)"
has "an explicit --session file is copied" "$(echo x | msl feedback add grill-me -t s3 --tool codex --session "$HOME/.codex/sessions/2026/09/28/rollout-1.jsonl")" "-rollout-1.jsonl"
has "cursor: says nothing was copied" "$(echo x | msl feedback add grill-me -t s4 --tool cursor)" "no conversation copied"
lacks "--session none skips the copy" "$(echo x | CLAUDE_CODE_SESSION_ID=cur-id msl feedback add grill-me -t s5 --session none)" "conversation saved"
for n in 003 004 005 006 007; do msl feedback mark "$(fb $n)" declined >/dev/null; done

echo "edit, keep, discard, restore"
echo "Ask at most 5 questions per round." >> "$HOME/.cursor/skills/grill-me/SKILL.md"
has "edit shows as changed" "$(state_of grill-me)" "changed"
has "version marked as having edits" "$(version_of grill-me)" "v1*"
has "diff shows the edit" "$(msl diff grill-me)" "+Ask at most 5 questions per round."
printf -- '- x\n' | msl feedback add grill-me -t x >/dev/null
check "feedback during edits records +edits" grep -q '^version: v1+edits$' "$HOME/.meta-skill-loop/skills/grill-me/feedback/$(fb 008).md"
msl feedback mark "$(fb 008)" declined >/dev/null
has "keep creates v2" "$(msl keep grill-me -m "cap questions" --fixes "$(fb 001)")" "v2 kept"
check "keep marks feedback applied" grep -q '^status: applied$' "$f1"
check "keep records the fixing version" grep -q '^fixed_in: v2$' "$f1"
has "clean after keep" "$(state_of grill-me)" "clean"
check "keep with nothing to keep fails" fails msl keep grill-me -m x
echo "bad edit" >> "$HOME/.cursor/skills/grill-me/SKILL.md"
msl discard grill-me >/dev/null
lacks "discard throws the edit away" "$(cat "$HOME/.cursor/skills/grill-me/SKILL.md")" "bad edit"
msl restore grill-me >/dev/null
has "restore brings it back" "$(cat "$HOME/.cursor/skills/grill-me/SKILL.md")" "bad edit"
msl discard grill-me >/dev/null
mkdir -p "$HOME/.cursor/skills/grill-me/references"
echo "extra" > "$HOME/.cursor/skills/grill-me/references/new.md"
msl discard grill-me >/dev/null
check "discard removes new files too" test ! -e "$HOME/.cursor/skills/grill-me/references/new.md"
echo "Try this edit." >> "$HOME/.cursor/skills/grill-me/SKILL.md"
msl diff grill-me >/dev/null
msl git grill-me show mine:SKILL.md > "$HOME/x" && mv "$HOME/x" "$HOME/.cursor/skills/grill-me/SKILL.md"
has "edits wiped by a reinstall are reported" "$(msl status grill-me)" "your last live edits"
has "diff --saved previews what restore brings back" "$(msl diff grill-me --saved)" "+Try this edit."
msl restore grill-me >/dev/null
has "restore recovers wiped edits" "$(cat "$HOME/.cursor/skills/grill-me/SKILL.md")" "Try this edit."
msl discard grill-me >/dev/null
lacks "discarded edits are not reported as lost" "$(msl status grill-me)" "your last live edits"

echo "history and rollback"
out="$(msl history grill-me)"
has "history lists versions" "$out" "cap questions [fixes $(fb 001)]"
has "history marks live version" "$out" "* v2"
vid="$(printf -- '- about v1\n' | msl feedback add grill-me -t old --version v1 | awk 'NR == 1 { print $1 }')"
check "feedback can name the version it's about" grep -q '^version: v1$' "$HOME/.meta-skill-loop/skills/grill-me/feedback/$vid.md"
msl feedback mark "$vid" declined >/dev/null
out="$(msl history grill-me)"
has "history counts feedback per version" "$out" "v1     $(date -u +%Y-%m-%d) 9"
has "diff between versions" "$(msl diff grill-me v1 v2)" "+Ask at most 5 questions per round."
msl rollback grill-me v1 >/dev/null
lacks "rollback restores old content" "$(cat "$HOME/.cursor/skills/grill-me/SKILL.md")" "Ask at most 5"
has "rollback is a new version" "$(version_of grill-me)" "v3"
check "rollback reopens feedback the undone versions fixed" grep -q '^status: open$' "$f1"
check "reopened feedback is no longer linked to a version" fails grep -q '^fixed_in:' "$f1"
sed 's/^# grill-me$/# Grill me (A)/' "$HOME/.cursor/skills/grill-me/SKILL.md" > "$HOME/x" && mv "$HOME/x" "$HOME/.cursor/skills/grill-me/SKILL.md"
msl keep grill-me -m "retitle A" >/dev/null
echo "Line B." >> "$HOME/.cursor/skills/grill-me/SKILL.md"; msl keep grill-me -m "add B" >/dev/null
msl revert grill-me v4 >/dev/null
out="$(cat "$HOME/.cursor/skills/grill-me/SKILL.md")"
if grep -qF -- "Line B." <<<"$out" && ! grep -qF -- "(A)" <<<"$out"; then ok "revert undoes just that version"; else bad "revert undoes just that version" "$out"; fi
echo "dirty" >> "$HOME/.cursor/skills/grill-me/SKILL.md"
check "rollback refuses with live edits" fails msl rollback grill-me v1
check "revert refuses with live edits" fails msl revert grill-me v4
msl discard grill-me >/dev/null
lfid="$(printf -- '- z\n' | msl feedback add grill-me -t z | awk 'NR == 1 { print $1 }')"
sed 's/^Ask hard questions.$/Ask hard, specific questions./' "$HOME/.cursor/skills/grill-me/SKILL.md" > "$HOME/x" && mv "$HOME/x" "$HOME/.cursor/skills/grill-me/SKILL.md"
msl keep grill-me -m "late fix" >/dev/null
lv="$(version_of grill-me)"
lf="$HOME/.meta-skill-loop/skills/grill-me/feedback/$lfid.md"
msl feedback mark "$lfid" applied --fixed-in "$lv" >/dev/null
has "history shows feedback linked after the keep" "$(msl history grill-me)" "late fix [fixes $lfid]"
check "mark --fixed-in rejects an unknown version" fails msl feedback mark "$lfid" applied --fixed-in v99
msl revert grill-me "$lv" >/dev/null
check "revert reopens feedback linked after the keep" grep -q '^status: open$' "$lf"

echo "logging starts tracking"
skill "$HOME/.cursor/skills/fresh" fresh "Never tracked before."
out="$(echo x | msl feedback add fresh -t "first complaint")"
has "feedback on an installed, untracked skill is logged" "$out" "logged for fresh (v1)"
has "and says the skill is now tracked" "$out" "now tracking fresh (local) as v1"
has "and where it lives" "$out" "  ~/.cursor/skills/fresh"
has "the skill it started tracking is clean at v1" "$(state_of fresh)" "clean"
check "tracking never modifies the skill" grep -q '^Never tracked before.$' "$HOME/.cursor/skills/fresh/SKILL.md"
msl remove fresh >/dev/null && rm -rf "$HOME/.cursor/skills/fresh"

echo "refine and undo, one command each"
skill "$HOME/.cursor/skills/tidy" tidy "Tidy the file."
rfid="$(printf '## Observed\nReordered my imports.\n' | msl feedback add tidy -t "Touches imports" | awk 'NR == 1 { print $1 }')"
out="$(msl refine tidy)"
has "refine names the version, state, and open count" "$out" "# tidy: v1, clean, 1 open feedback"
has "refine gives the folder to edit" "$out" "folder: $HOME/.cursor/skills/tidy"
has "refine shows the open feedback in full" "$out" "Reordered my imports."
has "refine shows the versions so far" "$out" "added to meta-skill-loop"
has "refine ends with the command that keeps the change" "$out" "msl keep tidy -m"
check "refine changes nothing" test "$(state_of tidy)" = clean
echo "Leave imports alone." >> "$HOME/.cursor/skills/tidy/SKILL.md"
has "refine with live edits says to deal with them first" "$(msl refine tidy)" "## Deal with this first"
msl keep tidy -m "leave imports" --fixes "$rfid" >/dev/null
has "undo with no version undoes the latest change" "$(msl undo tidy)" 'v3: c1 ("leave imports") undone for tidy'
lacks "the change is gone from the skill" "$(cat "$HOME/.cursor/skills/tidy/SKILL.md")" "Leave imports alone."
check "undo reopens the feedback that change fixed" grep -q '^status: open$' "$HOME/.meta-skill-loop/skills/tidy/feedback/$rfid.md"
sed 's/^# tidy$/# Tidy (A)/' "$HOME/.cursor/skills/tidy/SKILL.md" > "$HOME/x" && mv "$HOME/x" "$HOME/.cursor/skills/tidy/SKILL.md"; msl keep tidy -m "retitle A" >/dev/null
echo "B." >> "$HOME/.cursor/skills/tidy/SKILL.md"; msl keep tidy -m "add B" >/dev/null
msl undo tidy v4 >/dev/null
out="$(cat "$HOME/.cursor/skills/tidy/SKILL.md")"
if grep -qF -- "B." <<<"$out" && ! grep -qF -- "(A)" <<<"$out"; then ok "undo with a version undoes just that one"; else bad "undo with a version undoes just that one" "$out"; fi
skill "$HOME/.cursor/skills/brandnew" brandnew
msl add brandnew >/dev/null
check "undo at v1 has nothing to undo" fails msl undo brandnew
msl remove tidy >/dev/null; msl remove brandnew >/dev/null; rm -rf "$HOME/.cursor/skills/tidy" "$HOME/.cursor/skills/brandnew"

echo "the open contract: fields, JSON, hooks"
json_ok() { # stdin is valid JSON? (checked with node or python3 when one is installed)
  if command -v node >/dev/null 2>&1; then node -e 'JSON.parse(require("fs").readFileSync(0, "utf8"))'
  elif command -v python3 >/dev/null 2>&1; then python3 -c 'import json, sys; json.load(sys.stdin)'
  else cat >/dev/null; fi
}
skill "$HOME/.cursor/skills/jsn" jsn "Emit things."
jid="$(printf '## Asked\n"quote" and back\\slash and\ttab\n\n## Observed\nline one\nline two\n' | msl feedback add jsn -t 'Says "hi" \ badly' --field origin=my-loop --field score=3 | awk 'NR == 1 { print $1 }')"
jf="$HOME/.meta-skill-loop/skills/jsn/feedback/$jid.md"
check "a writer can add its own fields" grep -q '^origin: my-loop$' "$jf"
check "more than one" grep -q '^score: 3$' "$jf"
check "but not the fields msl sets" fails_on x msl feedback add jsn -t t --field status=applied
check "a field needs a key and a value" fails_on x msl feedback add jsn -t t --field novalue
check "a field key is lowercase letters, digits and _" fails_on x msl feedback add jsn -t t --field Bad-Key=1
msl feedback mark "$jid" declined >/dev/null; msl feedback mark "$jid" open >/dev/null
check "a writer's fields survive msl's own edits" grep -q '^origin: my-loop$' "$jf"
out="$(msl feedback list jsn --json)"
check "feedback list --json is valid JSON" json_ok <<<"$out"
has "it carries the format version" "$out" '"format":1'
has "quotes and backslashes are escaped" "$out" '"title":"Says \"hi\" \\ badly"'
has "a writer's fields are included" "$out" '"origin":"my-loop"'
has "the body keeps its line breaks" "$out" 'line one\nline two'
has "sections are split out by heading" "$out" '"observed":"line one\nline two"'
out="$(msl feedback list --json)"
check "feedback list --json with no name is valid JSON" json_ok <<<"$out"
has "and covers every skill" "$out" '"skill":"grill-me"'
has "feedback list with no name lists every skill's open entries" "$(msl feedback list)" "skill: jsn"
out="$(msl status --json)"
check "status --json is valid JSON" json_ok <<<"$out"
has "status --json has the state" "$out" '"skill":"jsn","installed_as":"jsn","kind":"local","version":"v1","live_edits":false,"state":"clean","open":1'
check "status --json for one skill is valid JSON" json_ok <<<"$(msl status jsn --json)"
echo "More." >> "$HOME/.cursor/skills/jsn/SKILL.md"; msl keep jsn -m 'second "version"' --fixes "$jid" >/dev/null
out="$(msl history jsn --json)"
check "history --json is valid JSON" json_ok <<<"$out"
has "history --json lists versions with what each fixed" "$out" "\"version\":\"v2\",\"date\":\"$(date -u +%Y-%m-%d)\",\"change\":\"second \\\"version\\\"\",\"live\":true,\"feedback\":0,\"fixes\":[\"$jid\"]"
mkdir -p "$HOME/.meta-skill-loop/hooks"
# shellcheck disable=SC2016  # the hook scripts expand these when they run
printf '#!/bin/sh\necho "$@" >> "$HOME/hook.log"\n' > "$HOME/.meta-skill-loop/hooks/feedback"
# shellcheck disable=SC2016
printf '#!/bin/sh\necho "$@" >> "$HOME/hook.log"\n"$HOME/.meta-skill-loop/bin/msl" status "$2" >> "$HOME/hook.log"\nexit 3\n' > "$HOME/.meta-skill-loop/hooks/version"
chmod +x "$HOME/.meta-skill-loop/hooks/feedback" "$HOME/.meta-skill-loop/hooks/version"
hid="$(echo x | msl feedback add jsn -t hooked | awk 'NR == 1 { print $1 }')"
has "a feedback hook runs with the skill and the entry id" "$(cat "$HOME/hook.log")" "feedback jsn $hid"
echo "Again." >> "$HOME/.cursor/skills/jsn/SKILL.md"
has "a failing hook doesn't fail the command" "$(msl keep jsn -m third 2>/dev/null)" "v3 kept"
has "a version hook runs with the skill and the version" "$(cat "$HOME/hook.log")" "version jsn v3"
has "a hook can call msl" "$(cat "$HOME/hook.log")" "jsn                      local      v3"
check "no lock is left behind" test ! -e "$HOME/.meta-skill-loop/lock"
rm -rf "$HOME/.meta-skill-loop/hooks" "$HOME/hook.log"
msl remove jsn >/dev/null; rm -rf "$HOME/.cursor/skills/jsn"

echo "the record: changes and problems"
skill "$HOME/.cursor/skills/rev" rev "List every issue, style first.

Close with next steps."
r1="$(echo "buried the bug" | msl feedback add rev -t "Nits first" | awk 'NR == 1 { print $1 }')"
r2="$(echo "again" | msl feedback add rev -t "Nits again" | awk 'NR == 1 { print $1 }')"
has "a problem groups entries" "$(msl problem add rev -t "Correctness buried under nits" --want "Correctness first; style only when asked." --entries "$r1,$r2")" "p1 recorded for rev"
check "each entry points at its problem" grep -q '^problem: p1$' "$HOME/.meta-skill-loop/skills/rev/feedback/$r1.md"
has "problem list shows it open, with what is wanted" "$(msl problem list rev)" "[open: 2 open, 0 fixed, 0 declined]"
has "and the behavior wanted" "$(msl problem list rev)" "wanted: Correctness first; style only when asked."
check "a problem needs a title" fails msl problem add rev --want x
check "a problem only takes this skill's entries" fails msl problem add rev -t x --entries "$(fb 001)"
check "assign rejects an unknown problem" fails msl problem assign rev p9 "$r1"
sed 's/List every issue, style first./List correctness issues first./' "$HOME/.cursor/skills/rev/SKILL.md" > "$HOME/x" && mv "$HOME/x" "$HOME/.cursor/skills/rev/SKILL.md"
out="$(msl keep rev -m "Correctness first" --why "Reviews buried real bugs under style nits." --fixes "$r1,$r2")"
has "keep records the change" "$out" "recorded as change c1"
cf="$HOME/.meta-skill-loop/skills/rev/changes/c1.md"
check "the change records its title" grep -q '^title: Correctness first$' "$cf"
check "the version that made it" grep -q '^version: v2$' "$cf"
check "and the reason, as its body" grep -q '^Reviews buried real bugs under style nits.$' "$cf"
has "the problem is now fixed" "$(msl problem list rev)" "[fixed: 0 open, 2 fixed, 0 declined]"
has "changes lists it as held" "$(msl changes rev)" "c1    v2     local     Correctness first (no complaint since)"
has "one change in full shows its reason and what it fixed" "$(msl changes rev c1)" "# feedback it fixed: \"Nits first\" ($r1), \"Nits again\" ($r2)"
r3="$(echo "still nits" | msl feedback add rev -t "Still nits" --problem p1 | awk 'NR == 1 { print $1 }')"
has "the same complaint after the fix is a regression" "$(msl problem list rev)" "[regressed: 1 open, 2 fixed, 0 declined]"
has "and counts against the change that fixed it" "$(msl changes rev)" "1 open complaint(s) since"
check "feedback --problem rejects an unknown problem" fails_on x msl feedback add rev -t t --problem p9
check "feedback --change rejects an unknown change" fails_on x msl feedback add rev -t t --change c9
r4="$(echo "worse now" | msl feedback add rev -t "Change made it worse" --change c1 | awk 'NR == 1 { print $1 }')"
has "an entry can name the change it complains about" "$(msl changes rev)" "2 open complaint(s) since"
msl feedback mark "$r4" declined >/dev/null
out="$(msl refine rev)"
has "refine shows the problems" "$out" "p1  Correctness buried under nits  [regressed"
has "refine shows the changes so far" "$out" "c1    v2     local     Correctness first"
has "refine asks for the reason when keeping" "$out" '--why "<the behavior wanted, and why>"'
out="$(msl refine rev --json)"
check "refine --json is valid JSON" json_ok <<<"$out"
has "refine --json says the state of each problem, in the problem" "$out" '"title":"Correctness buried under nits"' 
has "with its counts" "$out" '"state":"regressed","open":1,"applied":2,"declined":0'
has "refine --json says how each change went, in the change" "$out" '"outcome":"regressed","outcome_detail":"1 open complaint(s) since"'
has "refine --json has the open feedback" "$out" "\"id\":\"$r3\""
check "changes --json is valid JSON" json_ok <<<"$(msl changes rev --json)"
check "problem list --json is valid JSON" json_ok <<<"$(msl problem list rev --json)"
has "undo by change id" "$(msl undo rev c1)" 'v3: c1 ("Correctness first") undone for rev'
has "the change is marked undone" "$(msl changes rev)" "c1    v2     undone    Correctness first (undone in v3)"
check "undoing it twice is refused" fails msl undo rev c1
check "and so is undoing its version again" fails msl undo rev v2
has "undoing the undo brings the change back" "$(msl undo rev && msl changes rev)" "c1    v2     local"
echo "Second change." >> "$HOME/.cursor/skills/rev/SKILL.md"
has "a keep without a reason says to give one" "$(msl keep rev -m "second")" 'add --why "<reason>" next time'
msl rollback rev v1 >/dev/null
out="$(msl changes rev)"
if grep -qF -- "c1    v2     undone" <<<"$out" && grep -qF -- "c2    v5     undone" <<<"$out"; then ok "rollback marks the changes made after that version undone"; else bad "rollback marks the changes made after that version undone" "$out"; fi
msl rollback rev v5 >/dev/null
out="$(msl changes rev)"
if grep -qF -- "c1    v2     local" <<<"$out" && grep -qF -- "c2    v5     local" <<<"$out"; then ok "going forward again brings them back"; else bad "going forward again brings them back" "$out"; fi
msl remove rev >/dev/null; rm -rf "$HOME/.cursor/skills/rev"

echo "one folder per skill"
skill "$HOME/.agents/skills/multi" multi
skill "$HOME/.claude/skills/multi" multi
echo "SECRET=1" > "$HOME/.claude/skills/multi/.env"
out="$(msl add multi)"
has "the real folder is the one in ~/.agents/skills" "$out" "  ~/.agents/skills/multi"
has "an identical copy in another tool folder is offered a link" "$out" "msl link multi"
check "adding never touches the copy" test -f "$HOME/.claude/skills/multi/.env"
has "status points out the separate copy" "$(msl status multi)" "is a separate copy, not a link"
has "link replaces the copy with a link" "$(msl link multi)" "linked ~/.claude/skills/multi"
check "the tool folder now links to the one folder" test -L "$HOME/.claude/skills/multi"
has "the copy is set aside, not deleted" "$(find "$HOME/.meta-skill-loop/archive/copies" -name .env)" "multi-"
has "linking again has nothing to do" "$(msl link multi)" "already loads"
echo "edited through Claude Code" >> "$HOME/.claude/skills/multi/SKILL.md"
has "an edit through any tool's folder is a live edit" "$(state_of multi)" "changed"
msl keep multi -m "tool edit" >/dev/null
check "every tool loads the kept version" grep -q "edited through Claude Code" "$HOME/.agents/skills/multi/SKILL.md"
lacks "nothing to flag once linked" "$(msl status multi)" "separate copy"
rm "$HOME/.claude/skills/multi" && cp -R "$HOME/.agents/skills/multi" "$HOME/.claude/skills/multi"
has "a copy that replaced the link (a reinstall) is flagged" "$(msl status multi)" "is a separate copy, not a link"
msl link multi >/dev/null
check "and linked again" test -L "$HOME/.claude/skills/multi"
rm "$HOME/.claude/skills/multi"
has "a removed link doesn't matter" "$(state_of multi)" "clean"
rm -rf "$HOME/.agents/skills/multi"
has "the folder deleted is missing" "$(state_of multi)" "missing"

echo "same name, different skills"
mkdir -p "$HOME/team/.cursor/skills" && (cd "$HOME/team" && git init -q)
skill "$HOME/.cursor/skills/pr-review" pr-review "My personal rules."
skill "$HOME/team/.cursor/skills/pr-review" pr-review "The team's rules."
out="$(cd "$HOME/team" && msl add pr-review)"
has "a different skill with the same name is not grouped" "$out" "is a different skill with the same name"
echo "Tweak." >> "$HOME/.cursor/skills/pr-review/SKILL.md"
(cd "$HOME/team" && msl keep pr-review -m tweak >/dev/null)
lacks "keeping one never overwrites the other" "$(cat "$HOME/team/.cursor/skills/pr-review/SKILL.md")" "Tweak."
has "the second one is offered its own name" "$out" "msl add ~/team/.cursor/skills/pr-review --as <name>"
has "adding it by path without a name says how" "$(msl add "$HOME/team/.cursor/skills/pr-review" 2>&1 || true)" "give it its own name here"
has "--as tracks a second skill with the same name" "$(msl add "$HOME/team/.cursor/skills/pr-review" --as team-pr-review)" "added team-pr-review (local) as v1"
check "its record keeps the name it is installed under" grep -q '^installed_as: pr-review$' "$HOME/.meta-skill-loop/skills/team-pr-review/skill.yaml"
has "both are tracked, each from its own folder" "$(msl status team-pr-review)" "/team/.cursor/skills/pr-review"
has "add lists it under the name it is tracked as" "$(cd "$HOME/team" && msl add)" "tracked  pr-review (as team-pr-review)"
echo x | msl feedback add team-pr-review -t "team one" >/dev/null
has "feedback goes to the one named" "$(msl feedback list team-pr-review)" "skill: team-pr-review"
lacks "and not to the other" "$(msl feedback list pr-review)" "team one"
check "a name with a slash is rejected" fails msl add "$HOME/team/.cursor/skills/pr-review" --as a/b
msl remove pr-review >/dev/null; msl remove team-pr-review >/dev/null

echo "skills CLI upstream: update, review, conflicts"
skill "$HOME/.agents/skills/grilling" grilling "Ask the whole frontier in one round.
Keep going until done."
lock grilling aaaaaaaaaaaa
has "add detects the skills CLI" "$(msl add grilling)" "(skills-cli, from https://github.com/acme/skills.git (skills/grilling))"
check "source is recorded as url and path" grep -q '^source_path: skills/grilling$' "$HOME/.meta-skill-loop/skills/grilling/skill.yaml"
bid="$(echo x | msl feedback add grilling -t "about the published text" | awk 'NR == 1 { print $1 }')"
check "an entry records the published version it was about" grep -q '^base: aaaaaaaaaaaa$' "$HOME/.meta-skill-loop/skills/grilling/feedback/$bid.md"
msl feedback mark "$bid" declined >/dev/null
sed 's/Ask the whole frontier in one round./Ask at most 3 questions per round./' "$HOME/.agents/skills/grilling/SKILL.md" > "$HOME/x" && mv "$HOME/x" "$HOME/.agents/skills/grilling/SKILL.md"
msl keep grilling -m "3 questions" >/dev/null
out="$(msl diff grilling --upstream)"
has "diff --upstream names the source and where to apply" "$out" "# source: https://github.com/acme/skills.git, folder skills/grilling (apply there with: git apply --directory=skills/grilling)"
# Sending it upstream: the output, header included, applies to the source repo's layout.
mkdir -p "$HOME/acme/skills/grilling" && git -C "$HOME/acme" init -q
printf -- '---\nname: grilling\ndescription: test skill grilling\n---\n\n# grilling\nAsk the whole frontier in one round.\nKeep going until done.\n' > "$HOME/acme/skills/grilling/SKILL.md"
printf '%s\n' "$out" > "$HOME/change.patch"
check "the change applies upstream with the printed command" git -C "$HOME/acme" apply --directory=skills/grilling "$HOME/change.patch"
has "and it is exactly the refinement" "$(cat "$HOME/acme/skills/grilling/SKILL.md")" "Ask at most 3 questions per round."
rm -rf "$HOME/acme" "$HOME/change.patch"
# The skills CLI installs a new upstream version over the live folder.
skill "$HOME/.agents/skills/grilling" grilling "Ask the whole frontier in one round.
Keep going until done.
Summarize at the end."
lock grilling bbbbbbbbbbbb
has "direct installer update detected" "$(state_of grilling)" "upstream"
check "keep refuses an upstream version" fails msl keep grilling -m x
out="$(msl update grilling --no-fetch --review)"
has "update records upstream and replays your change on it" "$out" 'c1 ("3 questions"): kept'
has "--review waits instead of applying" "$out" "Ready for review; the live skill is unchanged"
has "live folder is back on your version during review" "$(cat "$HOME/.agents/skills/grilling/SKILL.md")" "Ask at most 3 questions per round."
lacks "live folder does not yet have upstream" "$(cat "$HOME/.agents/skills/grilling/SKILL.md")" "Summarize at the end."
has "diff --merge shows what would change" "$(msl diff grilling --merge)" "+Summarize at the end."
has "a second update says one is waiting" "$(msl update grilling --no-fetch 2>&1 || true)" "It is ready for review: msl diff grilling --merge"
has "status says so too" "$(msl status grilling)" "an upstream update is waiting. It is ready for review"
upf="$(echo x | msl feedback add grilling -t "no summary" | awk 'NR == 1 { print $1 }')"
has "apply makes the next version" "$(msl update grilling --apply --fixes "$upf")" "v3: grilling now runs upstream bbbbbbbbbbbb with your changes (kept c1)"
check "feedback fixed by the update is applied in it" grep -q '^fixed_in: v3$' "$HOME/.meta-skill-loop/skills/grilling/feedback/$upf.md"
out="$(cat "$HOME/.agents/skills/grilling/SKILL.md")"
if grep -qF -- "Ask at most 3" <<<"$out" && grep -qF -- "Summarize at the end." <<<"$out"; then ok "merged skill has upstream change and your refinement"; else bad "merged skill has upstream change and your refinement" "$out"; fi
has "history shows the upstream merge" "$(msl history grilling)" "took upstream bbbbbbbbbbbb"
has "up to date afterwards" "$(msl update grilling --no-fetch)" "up to date"
# Reinstalling the same upstream version wipes your refinements from the folder.
skill "$HOME/.agents/skills/grilling" grilling "Ask the whole frontier in one round.
Keep going until done.
Summarize at the end."
has "known upstream put back is detected" "$(state_of grilling)" "upstream"
msl update grilling --no-fetch >/dev/null
has "update restores your version" "$(cat "$HOME/.agents/skills/grilling/SKILL.md")" "Ask at most 3 questions per round."
# Conflicting upstream change.
skill "$HOME/.agents/skills/grilling" grilling "Ask exactly one question per round.
Keep going until done.
Summarize at the end."
lock grilling cccccccccccc
out="$(msl update grilling --no-fetch)"
has "a change that no longer fits stops the update" "$out" 'c1 ("3 questions"): does not fit the new text'
has "and says how to go on" "$out" "msl update grilling --continue"
has "the live skill keeps your version meanwhile" "$(cat "$HOME/.agents/skills/grilling/SKILL.md")" "Ask at most 3 questions per round."
has "apply refuses an unfinished update" "$(msl update grilling --apply 2>&1 || true)" "It stopped at c1"
has "continue refuses unresolved sections" "$(msl update grilling --continue 2>&1 || true)" "unresolved <<<<<<< / >>>>>>> sections"
has "status says where it stopped" "$(msl status grilling)" "It stopped at c1"
has "abort drops the update" "$(msl update grilling --abort)" "dropped the pending update"
has "upstream not taken yet is reported" "$(msl status grilling)" "is recorded but not in your version yet"
out="$(msl update grilling --take-upstream --no-fetch || true)"
has "take-upstream first says which changes it drops" "$out" 'c1 "3 questions"'
has "and changes nothing until told to" "$out" "Nothing was changed."
has "take-upstream replaces your version" "$(msl update grilling --take-upstream --yes)" "as published"
has "live is now plain upstream" "$(cat "$HOME/.agents/skills/grilling/SKILL.md")" "Ask exactly one question per round."
has "and the change is recorded as undone" "$(msl changes grilling)" "undone in v4"

echo "fast-forward when you have no refinements"
skill "$HOME/.agents/skills/plain" plain "v one"
lock plain 111111111111
msl add plain >/dev/null
skill "$HOME/.agents/skills/plain" plain "v two"
lock plain 222222222222
has "update without changes of yours applies directly" "$(msl update plain --no-fetch)" "no changes of yours on record to carry over"
has "fast-forwarded content is live" "$(cat "$HOME/.agents/skills/plain/SKILL.md")" "v two"
skill "$HOME/.agents/skills/plain" plain "v two and a half"
lock plain 252525252525
out="$(msl update plain --no-fetch --check)"
has "update --check reports without applying" "$out" "Nothing was changed"
has "update --check shows what upstream changed" "$out" "+v two and a half"
has "check leaves your version live" "$(cat "$HOME/.agents/skills/plain/SKILL.md")" "v two"
lacks "check does not apply upstream" "$(cat "$HOME/.agents/skills/plain/SKILL.md")" "half"
skill "$HOME/.agents/skills/plain" plain "v three"
lock plain 333333333333
has "a second update without changes of yours also applies directly" "$(msl update plain --no-fetch)" "no changes of yours on record to carry over"
has "second fast-forward is live" "$(cat "$HOME/.agents/skills/plain/SKILL.md")" "v three"
check "own skills have no upstream" fails msl update grill-me

echo "update every skill at once"
lock2() { # name rev name rev: a lock file with two skills
  printf '{"version":3,"skills":{"%s":{"sourceUrl":"https://github.com/acme/skills.git","skillPath":"skills/%s/SKILL.md","skillFolderHash":"%s"},"%s":{"sourceUrl":"https://github.com/acme/skills.git","skillPath":"skills/%s/SKILL.md","skillFolderHash":"%s"}}}' \
    "$1" "$1" "$2" "$3" "$3" "$4" > "$HOME/.agents/.skill-lock.json"
}
skill "$HOME/.agents/skills/alpha" alpha "alpha one"
skill "$HOME/.agents/skills/beta" beta "beta one"
lock2 alpha a1a1a1a1a1a1 beta b1b1b1b1b1b1
msl add alpha >/dev/null; msl add beta >/dev/null
skill "$HOME/.agents/skills/alpha" alpha "alpha two"
skill "$HOME/.agents/skills/beta" beta "beta two"
lock2 alpha a2a2a2a2a2a2 beta b2b2b2b2b2b2
out="$(msl update --no-fetch --check 2>&1)"
has "update --check with no name reports on every skill" "$out" "upstream b2b2b2b2b2b2 is available for beta"
has "and on the others" "$out" "upstream a2a2a2a2a2a2 is available for alpha"
out="$(msl update --no-fetch 2>&1 || true)"
has "update with no name updates every skill" "$out" "alpha updated to upstream a2a2a2a2a2a2"
has "all of them, in one call" "$out" "beta updated to upstream b2b2b2b2b2b2"
has "both are live" "$(cat "$HOME/.agents/skills/alpha/SKILL.md" "$HOME/.agents/skills/beta/SKILL.md")" "beta two"
check "update with no name rejects per-skill options" fails msl update --apply
# One of them is refined: its change is carried over without a question.
echo "Mine." >> "$HOME/.agents/skills/alpha/SKILL.md"; msl keep alpha -m "my line" --why "I need it" >/dev/null
printf -- '---\nname: alpha\ndescription: test skill alpha\n---\n\n# alpha, retitled\nalpha two\n' > "$HOME/.agents/skills/alpha/SKILL.md"
skill "$HOME/.agents/skills/beta" beta "beta three"
lock2 alpha a3a3a3a3a3a3 beta b3b3b3b3b3b3
out="$(msl update --no-fetch 2>&1 || true)"
has "a refined skill is updated with its change replayed" "$out" "alpha now runs upstream a3a3a3a3a3a3 with your changes (kept c1)"
has "next to one with no changes" "$out" "beta updated to upstream b3b3b3b3b3b3"
out="$(cat "$HOME/.agents/skills/alpha/SKILL.md")"
if grep -qF -- "# alpha, retitled" <<<"$out" && grep -qF -- "Mine." <<<"$out"; then ok "it has the new upstream and your change"; else bad "it has the new upstream and your change" "$out"; fi
msl remove alpha >/dev/null; msl remove beta >/dev/null; rm -rf "$HOME/.agents/skills/alpha" "$HOME/.agents/skills/beta"

echo "update by replay: kept, already there, rewritten"
# Three changes of yours; the new upstream has one of them, breaks one, leaves one alone.
rp="$HOME/.agents/skills/replay"
rbody() { # title-line rule-line tail-line...
  printf -- '---\nname: replay\ndescription: test skill replay\n---\n\n%s\n\nIntro.\n\n## Rules\n\n%s\n\n## Steps\n\nStep one.\n\n## Output\n\n%s\n' "$1" "$2" "$3" > "$rp/SKILL.md"
}
mkdir -p "$rp"; rbody "# replay" "Be brief." "Plain text."
lock replay r1r1r1r1r1r1
msl add replay >/dev/null
rbody "# replay (mine)" "Be brief." "Plain text."
msl keep replay -m "my title" --why "I search for it by this name" >/dev/null
rbody "# replay (mine)" "Be brief, three lines at most." "Plain text."
msl keep replay -m "three lines" --why "Answers ran long" >/dev/null
rbody "# replay (mine)" "Be brief, three lines at most." "Plain text, no tables."
msl keep replay -m "no tables" --why "Tables break in my terminal" >/dev/null
# upstream: adopts "no tables" word for word, rewrites the rule line, leaves the title.
rbody "# replay" "Be short and direct." "Plain text, no tables."
lock replay r2r2r2r2r2r2
out="$(msl update replay --no-fetch)"
has "a change that still applies is kept" "$out" 'c1 ("my title"): kept'
has "a change the text moved under stops the replay" "$out" 'c2 ("three lines"): does not fit the new text'
has "with the reason it exists" "$out" "Why it exists: Answers ran long"
has "and the file to rewrite" "$out" "  SKILL.md"
lacks "later changes wait their turn" "$out" "c3"
has "the live skill is your version meanwhile" "$(cat "$rp/SKILL.md")" "Be brief, three lines at most."
# The agent rewrites the change for the new text.
mw="$HOME/.meta-skill-loop/skills/replay/merge"
awk '/^<<<<<<< /{skip=1; next} /^=======/{next} /^>>>>>>> /{skip=0; print "Be short and direct, three lines at most."; next} !skip' "$mw/SKILL.md" > "$HOME/x" && mv "$HOME/x" "$mw/SKILL.md"
out="$(msl update replay --continue)"
has "continue records the rewrite" "$out" 'c2 ("three lines"): rewritten'
has "a change upstream already has is dropped" "$out" 'c3 ("no tables"): no longer needed, the new upstream already has it'
has "a rewrite waits for review" "$out" "Ready for review"
has "the review shows the rewrite" "$(msl diff replay --merge)" "+Be short and direct, three lines at most."
out="$(msl update replay --apply)"
has "apply sums up what happened to each change" "$out" "v5: replay now runs upstream r2r2r2r2r2r2 with your changes (kept c1; rewrote c2; dropped c3 (the author's version already has it))"
out="$(cat "$rp/SKILL.md")"
if grep -qF -- "# replay (mine)" <<<"$out" && grep -qF -- "Be short and direct, three lines at most." <<<"$out" && grep -qF -- "Plain text, no tables." <<<"$out"; then ok "the result has upstream and your changes"; else bad "the result has upstream and your changes" "$out"; fi
out="$(msl changes replay)"
has "the adopted change says so" "$out" "the published version has it since upstream r2r2r2r2r2r2"
check "adopted changes are no longer yours to carry" grep -q '^status: adopted$' "$HOME/.meta-skill-loop/skills/replay/changes/c3.md"
has "your version differs from upstream by your changes only" "$(msl diff replay --upstream)" "+Be short and direct, three lines at most."
lacks "and not by what upstream took" "$(msl diff replay --upstream)" "no tables"
# The next update replays the same changes again, cleanly, with nothing to ask.
rbody "# replay" "Be short and direct." "Plain text, no tables.
Never use emoji."
lock replay r3r3r3r3r3r3
out="$(msl update replay --no-fetch)"
has "the next update applies without a question" "$out" "v6: replay now runs upstream r3r3r3r3r3r3 with your changes (kept c1, c2)"
has "and the result is live" "$(cat "$rp/SKILL.md")" "Never use emoji."
has "with the rewritten change still in" "$(cat "$rp/SKILL.md")" "Be short and direct, three lines at most."
# One change can still be undone after updates.
has "a change is undone on its own after updates" "$(msl undo replay c1)" 'c1 ("my title") undone'
has "its text is back to upstream's" "$(cat "$rp/SKILL.md")" "# replay"
lacks "without the change" "$(cat "$rp/SKILL.md")" "(mine)"
has "the others stay" "$(cat "$rp/SKILL.md")" "three lines at most."
# Giving a change up during an update.
rbody "# replay" "Keep answers under five lines." "Plain text, no tables.
Never use emoji."
lock replay r4r4r4r4r4r4
out="$(msl update replay --no-fetch)"
has "a broken change stops again" "$out" 'c2 ("three lines"): does not fit the new text'
out="$(msl update replay --skip)"
has "skip gives the change up" "$out" 'c2 ("three lines"): given up'
has "and the result waits for review: giving a change up is a judgment" "$out" "Ready for review; the live skill is unchanged"
has "the live skill still has the change meanwhile" "$(cat "$rp/SKILL.md")" "three lines at most."
has "applying it says what was given up" "$(msl update replay --apply)" "(gave up c2)"
has "the live skill is upstream's text there" "$(cat "$rp/SKILL.md")" "Keep answers under five lines."
check "the given-up change is recorded as undone" grep -q '^status: undone$' "$HOME/.meta-skill-loop/skills/replay/changes/c2.md"
# Undoing an update goes back to the version before it, and brings the change back.
has "undo takes the update back" "$(msl undo replay)" "now has the content of v7"
check "and the change it gave up is yours again" grep -q '^status: local$' "$HOME/.meta-skill-loop/skills/replay/changes/c2.md"
has "with its text" "$(cat "$rp/SKILL.md")" "Be short and direct, three lines at most."

echo "share: what to send upstream, and what was sent"
sh="$HOME/.agents/skills/shr"
shbody() { printf -- '---\nname: shr\ndescription: test skill shr\n---\n\n# shr\n\n%s\n\n## Steps\n\nStep one.\n\n## Output\n\n%s\n' "$1" "$2" > "$sh/SKILL.md"; }
mkdir -p "$sh"; shbody "Be brief." "Plain text."
lock shr h1h1h1h1h1h1
msl add shr >/dev/null
shbody "Be brief." "Plain text, no tables."
msl keep shr -m "no tables" --why "Tables break in my terminal" >/dev/null
sfb="$(printf '## What happened\nIt asked ten questions.\n' | msl feedback add shr -t "Too many questions" | awk 'NR == 1 { print $1 }')"
out="$(msl share shr)"
has "share names the source and the base" "$out" "shr v2, built on upstream h1h1h1h1h1h1"
has "lists changes not offered yet, with why" "$out" "why: Tables break in my terminal"
has "lists open feedback not reported yet" "$out" "$sfb  P2  Too many questions"
has "gives the line a report ends with" "$out" "<!-- meta-skill-loop report · skill shr · upstream h1h1h1h1h1h1 -->"
has "and says to ask before sending" "$out" "Send it only once they agree."
check "share --json is valid JSON" json_ok <<<"$(msl share shr --json)"
has "share --json has the changes and the entries" "$(msl share shr --json)" '"source_url":"https://github.com/acme/skills.git","source_path":"skills/shr","changes":[{"id":"c1"'
# One change as a patch that applies in the source repository.
mkdir -p "$HOME/acme2/skills/shr" && git -C "$HOME/acme2" init -q
( sh="$HOME/acme2/skills/shr"; shbody "Be brief." "Plain text." )
msl share shr --patch c1 > "$HOME/c1.patch"
has "a change's patch says what it is for" "$(cat "$HOME/c1.patch")" "# why: Tables break in my terminal"
check "and applies in the source repository" git -C "$HOME/acme2" apply --directory=skills/shr "$HOME/c1.patch"
has "as exactly that change" "$(cat "$HOME/acme2/skills/shr/SKILL.md")" "Plain text, no tables."
rm -rf "$HOME/acme2" "$HOME/c1.patch"
# Recording what was sent.
check "sent needs to know what was sent" fails msl share shr --sent https://github.com/acme/skills/pull/7
out="$(msl share shr --sent https://github.com/acme/skills/pull/7 --changes c1 --feedback "$sfb")"
has "a sent change is recorded as offered" "$out" "c1 offered: https://github.com/acme/skills/pull/7"
has "a sent report is recorded on the entry" "$out" "$sfb reported: https://github.com/acme/skills/pull/7"
check "the entry carries where it was reported" grep -q '^sent_to: https://github.com/acme/skills/pull/7$' "$HOME/.meta-skill-loop/skills/shr/feedback/$sfb.md"
out="$(msl share shr)"
has "share then lists it as offered" "$out" "c1   no tables  https://github.com/acme/skills/pull/7"
has "and has nothing new" "$out" "Nothing new to share"
has "the list of changes says it was offered" "$(msl changes shr)" "offered to the author"
# The author takes it: the next update drops your copy without a question.
shbody "Be brief and kind." "Plain text, no tables."
lock shr h2h2h2h2h2h2
out="$(msl update shr --no-fetch)"
has "an offered change the author took is dropped by the update" "$out" "dropped c1 (the author's version already has it)"
check "and recorded as adopted" grep -q '^status: adopted$' "$HOME/.meta-skill-loop/skills/shr/changes/c1.md"
lacks "your version no longer differs from upstream" "$(msl diff shr --upstream | grep '^[+-][^+-]' || true)" "tables"
# Reports coming in: logged once.
out="$(echo "It loops." | msl feedback add shr -t "Loops forever" --from https://github.com/acme/skills/issues/9)"
has "a report from elsewhere is logged" "$out" "logged for shr"
has "a second time it is refused" "$(echo "It loops." | msl feedback add shr -t "Loops forever" --from https://github.com/acme/skills/issues/9 2>&1 || true)" "already logged, as fb-"
lacks "incoming reports are not offered back" "$(msl share shr)" "Loops forever"
has "your own skill has nowhere to send" "$(msl share grill-me)" "is your own skill"

echo "more sources: a git repository, a project install, a plugin"
gc() { git -c user.name=t -c user.email=t@t "$@"; }
# A skill copied by hand gets a source, and from then on updates like an installed one.
src="$HOME/srcrepo"
hbody() { printf -- '---\nname: handy\ndescription: test skill handy\n---\n\n# handy\n\n%s\n\n## Steps\n\nStep one.\n\n## Output\n\n%s\n' "$2" "$3" > "$1/SKILL.md"; }
mkdir -p "$src/skills/handy" && git -C "$src" init -q
hbody "$src/skills/handy" "Be brief." "Plain text."
gc -C "$src" add -A && gc -C "$src" commit -qm one
mkdir -p "$HOME/.claude/skills/handy"; hbody "$HOME/.claude/skills/handy" "Be brief." "Plain text, my way."
msl add handy >/dev/null
has "a skill with no source says how to give it one" "$(msl source handy)" "has no source on record"
has "update says so too" "$(msl update handy 2>&1 || true)" "msl source handy <git-url>"
check "a folder without a skill is refused" fails msl source handy "$src" --path nowhere
has "and the skill stays your own" "$(msl source handy)" "has no source on record"
out="$(msl source handy "$src" --path skills/handy)"
has "source records the repository and the folder" "$out" "v2: handy now has a source: $src (skills/handy), upstream"
has "what the copy differs in counts as your changes" "$out" "Your copy differs from it in 1 file(s)"
has "status --json shows the kind and the base" "$(msl status handy --json)" '"kind":"git"'
has "its difference is a patch for the source" "$(msl diff handy --upstream)" "+Plain text, my way."
has "nothing new upstream: up to date" "$(msl update handy)" "handy is up to date"
hbody "$src/skills/handy" "Be brief and kind." "Plain text."
gc -C "$src" add -A && gc -C "$src" commit -qm two
out="$(msl update handy)"
has "update fetches the repository" "$out" "fetching $src (skills/handy)"
has "and replays your edits on the new version" "$out" "handy now runs upstream"
out="$(cat "$HOME/.claude/skills/handy/SKILL.md")"
if grep -qF -- "Be brief and kind." <<<"$out" && grep -qF -- "Plain text, my way." <<<"$out"; then ok "the result has both"; else bad "the result has both" "$out"; fi
hbody "$src/skills/handy" "Be brief, kind and clear." "Plain text."
gc -C "$src" add -A && gc -C "$src" commit -qm three
out="$(msl update 2>&1 || true)"
has "updating everything fetches git sources too" "$out" "handy now runs upstream"
has "share knows where it goes" "$(msl share handy)" "source: $src, folder skills/handy"
# A skill the skills CLI installed in a project is described by that project's lock file.
proj="$HOME/proj2"; mkdir -p "$proj" && git -C "$proj" init -q
skill "$proj/.agents/skills/pskill" pskill "Project one."
plock() { printf '{"version":2,"skills":{"pskill":{"source":"acme/skills","sourceType":"github","skillPath":"skills/pskill/SKILL.md","computedHash":"%s"}}}' "$1" > "$proj/skills-lock.json"; }
plock p1p1p1p1p1p1aaaa
has "a project install is recognized from the project's lock file" "$(cd "$proj" && msl add pskill)" "added pskill (skills-cli, from https://github.com/acme/skills.git (skills/pskill))"
check "its record names the lock file" grep -q '^lock: ~/proj2/skills-lock.json$' "$HOME/.meta-skill-loop/skills/pskill/skill.yaml"
skill "$proj/.agents/skills/pskill" pskill "Project two."
plock p2p2p2p2p2p2bbbb
has "an update in the project is seen" "$(state_of pskill)" "upstream"
has "and taken" "$(msl update pskill --no-fetch)" "pskill updated to upstream p2p2p2p2p2p2"
# A skill that came with a Claude Code plugin.
pc="$HOME/.claude/plugins/cache/mkt/toolkit"
skill "$pc/1.0.0/skills/plug" plug "Plugin one."
printf '{"mkt":{"source":{"source":"github","repo":"acme/toolkit"}}}' > "$HOME/.claude/plugins/known_marketplaces.json"
has "plugin skills are listed" "$(msl add)" "plug "
out="$(echo "It did the wrong thing." | msl feedback add plug -t "Wrong thing")"
has "feedback on a plugin skill starts tracking it" "$out" "now tracking plug (plugin, from https://github.com/acme/toolkit.git) as v1"
has "and says what a plugin skill is" "$out" "it belongs to the plugin mkt/toolkit"
has "and how to change it for yourself" "$out" "msl add ~/.claude/skills/plug --as plug-mine"
echo "Refreshed in place." >> "$pc/1.0.0/skills/plug/SKILL.md"
out="$(msl keep plug -m tweak 2>&1 || true)"
has "a change inside a plugin is not kept" "$out" "would not last"
has "and the way out names the copy to track" "$out" "msl add ~/.claude/skills/plug --as plug-mine"
has "what is in a plugin's folder is the plugin's" "$(state_of plug)" "upstream"
has "msl never writes into a plugin's folder: no discard" "$(msl discard plug 2>&1 || true)" "never writes into a plugin's folder"
has "content that changed in place is recorded as published" "$(msl update plug)" "plug updated to upstream 1.0.0"
has "the plugin's text was left as it was" "$(cat "$pc/1.0.0/skills/plug/SKILL.md")" "Refreshed in place."
has "share points at the plugin's source" "$(msl share plug)" "source: https://github.com/acme/toolkit.git"
out="$(msl refine plug)"
has "refine on a plugin skill says not to edit its folder" "$out" "do not edit its folder"
has "and offers a copy of the user's own" "$out" "--as plug-mine"
lacks "it does not say to keep an edit there" "$out" "msl keep plug"
# A copy of it made to change it is a skill of its own, and the plugin's folder is never linked away.
cp -R "$pc/1.0.0/skills/plug" "$HOME/.claude/skills/plug"
out="$(msl add "$HOME/.claude/skills/plug" --as plug-mine)"
has "the copy is tracked under its own name" "$out" "added plug-mine (local) as v1"
lacks "and the plugin's folder is not taken for a copy of it" "$out" "msl link"
lacks "status offers no link either" "$(msl status)" "msl link plug"
out="$(msl refine plug)"
has "refine on the plugin skill points at the copy once it is there" "$out" "tracked as plug-mine: msl refine plug-mine"
lacks "and does not say to copy it again" "$out" "cp -R"
msl link plug-mine >/dev/null; msl link plug >/dev/null
check "the plugin's folder is still a folder" test ! -L "$pc/1.0.0/skills/plug"
check "and so is the copy" test ! -L "$HOME/.claude/skills/plug"
skill "$pc/1.1.0/skills/plug" plug "Plugin two."
touch -t 202001010000 "$pc/1.0.0"
has "a new plugin version is noticed" "$(msl status plug)" "its plugin changed it (now 1.1.0)"
has "the skill is followed to its new folder" "$(msl path plug)" "/toolkit/1.1.0/skills/plug"
has "and update records it" "$(msl update plug)" "plug updated to upstream 1.1.0"
has "the plugin's folder holds the plugin's text" "$(cat "$pc/1.1.0/skills/plug/SKILL.md")" "Plugin two."
has "feedback survives the plugin update" "$(msl feedback list plug)" "Wrong thing"
has "going back would mean writing the plugin's folder: refused" "$(msl undo plug 2>&1 || true)" "never writes into a plugin's folder"
has "the newer text is untouched" "$(cat "$pc/1.1.0/skills/plug/SKILL.md")" "Plugin two."
# The current version is the highest one, whatever was touched last; one Claude Code set aside doesn't count.
skill "$pc/1.10.0/skills/plug" plug "Plugin ten."
touch "$pc/1.1.0/later-file"
has "versions are compared as versions (1.10 after 1.1)" "$(msl path plug)" "/toolkit/1.10.0/skills/plug"
msl update plug >/dev/null
touch "$pc/1.10.0/.orphaned_at"
has "a version set aside is not the current one" "$(msl path plug)" "/toolkit/1.1.0/skills/plug"
rm "$pc/1.10.0/.orphaned_at"
mkdir -p "$pc/2.0.0/skills/other"; skill "$pc/2.0.0/skills/other" other "Another skill."
has "a plugin version without the skill is said" "$(msl status plug)" "the current version of its plugin (2.0.0) no longer has this skill"
rm -rf "$pc/2.0.0"
if command -v node >/dev/null 2>&1; then
  printf '{"version":2,"plugins":{"toolkit@mkt":[{"scope":"user","installPath":"%s","version":"1.1.0"}]}}' "$pc/1.1.0" > "$HOME/.claude/plugins/installed_plugins.json"
  has "what Claude Code says is installed wins" "$(msl path plug)" "/toolkit/1.1.0/skills/plug"
  rm "$HOME/.claude/plugins/installed_plugins.json"
fi

echo "doing more unasked: notice, propose, try"
au="$HOME/.cursor/skills/aut"
skill "$au" aut "Answer the question.
Then stop."
a1="$(echo x | msl feedback add aut -t "Too long" | awk 'NR == 1 { print $1 }')"
a2="$(echo x | msl feedback add aut -t "Rambles" | awk 'NR == 1 { print $1 }')"
msl problem add aut -t "Answers run long" --want "Three lines at most" --entries "$a1,$a2" >/dev/null
has "nothing is said unasked by default" "$(msl auto)" "every skill: off"
lacks "an entry logs quietly when auto is off" "$(echo x | msl feedback add aut -t "Long again" --problem p1)" "worth refining"
has "a level can be set for one skill" "$(msl auto aut notice)" "aut: notice"
out="$(echo x | msl feedback add aut -t "And again" --problem p1)"
has "notice says when a skill is worth refining" "$out" "aut is worth refining now:"
has "with the reason" "$out" 'p1 ("Answers run long") has 4 open entries'
has "and leaves the decision to the user" "$out" "Tell the user. If they want it refined: msl refine aut"
has "status says so too" "$(msl status aut)" "aut: worth refining now (1 reason(s))"
out="$(msl status aut --json)"
check "status --json stays valid" json_ok <<<"$out"
has "status --json has the level and the reasons" "$out" '"auto":"notice","ready":["p1 (\"Answers run long\") has 4 open entries"]'
has "refine --json has them too" "$(msl refine aut --json)" '"auto":"notice","ready":["p1 '
has "refine lists what calls for a change" "$(msl refine aut)" "What calls for a change now:"
has "an urgent entry is a reason by itself" "$(echo x | msl feedback add aut -t "Deleted my file" --severity P1)" "is P1: Deleted my file"
msl auto aut propose >/dev/null
has "propose asks for a draft, not an edit" "$(echo x | msl feedback add aut -t "Long once more" --problem p1)" "Edit nothing until they agree."
# try: a small wording change may be kept on trial.
echo "Three lines at most." >> "$au/SKILL.md"
has "a trial is refused unless the level is try" "$(msl keep aut -m "three lines" --why "ran long" --trial 2>&1 || true)" "trials are off for aut"
msl auto aut try >/dev/null
has "a trial needs its reason" "$(msl keep aut -m "three lines" --trial 2>&1 || true)" "a trial needs its reason"
out="$(msl keep aut -m "three lines" --why "Answers ran long" --fixes "$a1,$a2" --trial)"
has "try keeps a small wording change on trial" "$out" "c1 is on trial"
check "the change is recorded as a trial" grep -q '^status: trial$' "$HOME/.meta-skill-loop/skills/aut/changes/c1.md"
has "status names the trial" "$(msl status aut)" 'c1 ("three lines") is on trial since'
echo "More." >> "$au/SKILL.md"
has "one trial at a time" "$(msl keep aut -m more --why x --trial 2>&1 || true)" "is still on trial for aut"
msl discard aut >/dev/null
# A complaint that names the trial undoes it.
out="$(echo "Now it cuts answers off." | msl feedback add aut -t "Cuts off" --change c1)"
has "a complaint about a trial undoes it" "$out" 'c1 ("three lines") undone for aut'
lacks "the wording is gone" "$(cat "$au/SKILL.md")" "Three lines at most."
has "and what it fixed is open again" "$out" "reopened $a1"
check "the trial is recorded as undone" grep -q '^status: undone$' "$HOME/.meta-skill-loop/skills/aut/changes/c1.md"
# What a trial may not be.
echo "x" > "$au/run.sh"
has "a trial may not touch scripts" "$(msl keep aut -m script --why x --trial 2>&1 || true)" "a trial may only reword text files"
msl discard aut >/dev/null
i=0; while [ "$i" -lt 31 ]; do echo "line $i" >> "$au/SKILL.md"; i=$((i + 1)); done
has "nor be large" "$(msl keep aut -m big --why x --trial 2>&1 || true)" "30 changed lines at most"
msl discard aut >/dev/null
# A trial that works stays.
echo "Keep it to three lines." >> "$au/SKILL.md"
msl keep aut -m "three lines, softer" --why "Answers ran long" --trial >/dev/null
has "confirm makes a trial stay" "$(msl confirm aut c2)" 'c2 ("three lines, softer") stays in aut'
check "as an ordinary change" grep -q '^status: local$' "$HOME/.meta-skill-loop/skills/aut/changes/c2.md"
has "the default can be raised for every skill" "$(msl auto notice)" "every skill: notice"
has "and one skill keeps its own level" "$(msl auto)" "aut: try"
msl auto off >/dev/null

echo "update by replay: files in the way, going back, recovery"
rb="$HOME/.agents/skills/rb"
rbfiles() { # rule-line notes-line
  printf -- '---\nname: rb\ndescription: test skill rb\n---\n\n# rb\n\n%s\n\n## Steps\n\nStep one.\n\n## Sample\n\n<<<<<<< HEAD\nshown on purpose\n>>>>>>> branch\n' "$1" > "$rb/SKILL.md"
  [ -z "${2:-}" ] || printf '%s\n' "$2" > "$rb/notes.md"
}
mkdir -p "$rb"; rbfiles "Be brief." "Notes one."
lock rb b1b1b1b1b1b1
msl add rb >/dev/null
rf="$(echo x | msl feedback add rb -t "notes are noise" | awk 'NR == 1 { print $1 }')"
rm "$rb/notes.md"; msl keep rb -m "drop notes" --why "The notes file is noise" --fixes "$rf" >/dev/null
rbfiles "Be brief, always."; msl keep rb -m "always" --why "It forgot sometimes" >/dev/null
# upstream: edits the file one change deletes, and the line the other edits.
rbfiles "Be short." "Notes two."
lock rb b2b2b2b2b2b2
out="$(msl update rb --no-fetch)"
has "a deleted file upstream changed is named as such" "$out" "notes.md: your change deletes this file, and the new upstream changed it"
has "continuing with nothing carried over is refused" "$(msl update rb --continue 2>&1 || true)" "nothing of c1 (\"drop notes\") was carried over"
rm "$HOME/.meta-skill-loop/skills/rb/merge/notes.md"
out="$(msl update rb --continue)"
has "deleting it keeps the change" "$out" 'c1 ("drop notes"): rewritten'
has "the next change stops in turn" "$out" 'SKILL.md: both changed the same lines'
mw="$HOME/.meta-skill-loop/skills/rb/merge"
awk '/^<<<<<<< HEAD$/ && !done { skip = 1; next } skip && /^=======/ { next } skip && /^>>>>>>> / { skip = 0; done = 1; print "Be short, always."; next } !skip' "$mw/SKILL.md" > "$HOME/x" && mv "$HOME/x" "$mw/SKILL.md"
out="$(msl update rb --continue)"
has "marker lines the skill shows on purpose are not in the way" "$out" 'c2 ("always"): rewritten'
out="$(msl update rb --apply)"
has "the update applies" "$out" "v4: rb now runs upstream b2b2b2b2b2b2 with your changes (rewrote c1, c2)"
check "the deleted file stays deleted" test ! -f "$rb/notes.md"
has "the sample lines are still in the skill" "$(cat "$rb/SKILL.md")" "<<<<<<< HEAD"
# Going back across the update: the records go back with it.
msl undo rb >/dev/null
has "after undoing the update a change can still be undone on its own" "$(msl undo rb c2)" 'c2 ("always") undone'
has "its history line names the change" "$(msl history rb)" "undid c2: always"
has "which removes just that change" "$(cat "$rb/SKILL.md")" "Be brief."
msl undo rb >/dev/null   # bring c2 back
out="$(msl update rb --no-fetch)"
has "updating again replays the named changes, not one block" "$out" 'c1 ("drop notes"): does not fit the new text'
msl update rb --abort >/dev/null
# Undoing a rollback that crossed an update restores the base too.
msl update rb --no-fetch >/dev/null; rm "$mw/notes.md"; msl update rb --continue >/dev/null
awk '/^<<<<<<< HEAD$/ && !done { skip = 1; next } skip && /^=======/ { next } skip && /^>>>>>>> / { skip = 0; done = 1; print "Be short, always."; next } !skip' "$mw/SKILL.md" > "$HOME/x" && mv "$HOME/x" "$mw/SKILL.md"
msl update rb --continue >/dev/null; msl update rb --apply >/dev/null
rbv="$(version_of rb)"
msl rollback rb v3 --yes >/dev/null
has "after a rollback across the update the base is the old upstream" "$(msl status rb --json)" '"base":"b1b1b1b1b1b1"'
has "undoing that rollback" "$(msl undo rb)" "now has the content of $rbv"
has "restores the newer base" "$(msl status rb --json)" '"base":"b2b2b2b2b2b2"'
lacks "and nothing is reported as not taken" "$(msl status rb)" "not in your version yet"
# --covered: the new upstream does what the change was for. --skip: you no longer want it.
rbfiles "Always be short." "Notes two."
lock rb b3b3b3b3b3b3
msl update rb --no-fetch >/dev/null
out="$(msl update rb --covered 2>&1)"
has "covered records the change as taken by the author" "$out" 'c2 ("always"): no longer needed, the new upstream covers it'
has "and waits for review too" "$out" "Ready for review"
msl update rb --apply >/dev/null
check "as adopted" grep -q '^status: adopted$' "$HOME/.meta-skill-loop/skills/rb/changes/c2.md"
rbfiles "Always be short." "Notes three."
lock rb b4b4b4b4b4b4
msl update rb --no-fetch >/dev/null
msl update rb --skip >/dev/null
out="$(msl update rb --apply)"
has "skip gives a change up and reopens what it fixed" "$out" "reopened $rf"
check "the entry is open again" grep -q '^status: open$' "$HOME/.meta-skill-loop/skills/rb/feedback/$rf.md"
has "with nothing of yours left it says so plainly" "$out" "rb now runs upstream b4b4b4b4b4b4 (gave up c1)"
# Recovery: a deleted or half-prepared worktree is not in the way.
echo "Mine again." >> "$rb/SKILL.md"; msl keep rb -m "again" --why "needed" >/dev/null
rbfiles "Always be short!" "Notes three."
lock rb b5b5b5b5b5b5
msl update rb --no-fetch --review >/dev/null
rm -rf "$mw"
has "a worktree deleted by hand is not in the way" "$(msl update rb --no-fetch --review 2>&1)" "Ready for review"
sed '/^ready: /d' "$HOME/.meta-skill-loop/skills/rb/replay" > "$HOME/x" && mv "$HOME/x" "$HOME/.meta-skill-loop/skills/rb/replay"
lacks "a half-prepared update is not reported as waiting" "$(msl status rb)" "is waiting"
out="$(msl update rb --no-fetch -m "took the new tone" 2>&1)"
has "and the next update starts clean, with its summary kept" "$(msl history rb)" "took upstream b5b5b5b5b5b5; took the new tone"

echo "update by replay: edits from before changes were recorded"
lg="$HOME/.agents/skills/legacy"
skill "$lg" legacy "Line one.

Line two."
lock legacy l1l1l1l1l1l1
msl add legacy >/dev/null
sed 's/^Line one.$/Line one, mine./' "$lg/SKILL.md" > "$HOME/x" && mv "$HOME/x" "$lg/SKILL.md"
msl keep legacy -m "mine" >/dev/null
rm -rf "$HOME/.meta-skill-loop/skills/legacy/changes"   # as a 0.3 workspace: versions, no change records
skill "$lg" legacy "Line one.

Line two, upstream."
lock legacy l2l2l2l2l2l2
out="$(msl update legacy --no-fetch)"
has "earlier edits are carried as one block" "$out" "your earlier edits: kept"
has "and the update applies" "$out" "v3: legacy now runs upstream l2l2l2l2l2l2 with your changes (kept your earlier edits)"
out="$(cat "$lg/SKILL.md")"
if grep -qF -- "Line one, mine." <<<"$out" && grep -qF -- "Line two, upstream." <<<"$out"; then ok "nothing of yours is lost"; else bad "nothing of yours is lost" "$out"; fi
has "the block becomes a recorded change" "$(msl changes legacy)" "Earlier edits, carried as one block"
# A change whose record no longer matches the history: everything is carried as one block.
echo "More of mine." >> "$lg/SKILL.md"; msl keep legacy -m "more" --why "needed" >/dev/null
msl git legacy update-ref -d refs/msl/changes/c1 >/dev/null 2>&1 || true
sed 's/^commit: .*/commit: 0000000000000000000000000000000000000000/' "$HOME/.meta-skill-loop/skills/legacy/changes/c1.md" > "$HOME/x" && mv "$HOME/x" "$HOME/.meta-skill-loop/skills/legacy/changes/c1.md"
printf -- '---\nname: legacy\ndescription: test skill legacy, improved\n---\n\n# legacy\nLine one.\n\nLine two, upstream.\n' > "$lg/SKILL.md"
lock legacy l3l3l3l3l3l3
out="$(msl update legacy --no-fetch)"
has "records that don't add up fall back to one block" "$out" "your earlier edits: kept"
out="$(cat "$lg/SKILL.md")"
if grep -qF -- "Line one, mine." <<<"$out" && grep -qF -- "More of mine." <<<"$out" && grep -qF -- "test skill legacy, improved" <<<"$out"; then ok "and still nothing is lost"; else bad "and still nothing is lost" "$out"; fi
has "the changes it replaced say so" "$(msl changes legacy)" "carried on as part of a later change"
has "a folded change points at the block that carries it" "$(msl undo legacy c1 2>&1 || true)" "undo that one instead: msl undo legacy c3"
check "changes --json is valid with folded changes" json_ok <<<"$(msl changes legacy --json)"
has "and carries each outcome in the change" "$(msl changes legacy --json)" '"folded_into":"c3"' 

echo "send upstream: the patch carries binary files; a PR starts from upstream, not the fork"
skill "$HOME/.agents/skills/assets" assets "Use the logo."
lock assets 444444444444
msl add assets >/dev/null
printf 'PNG\000\001\002\377bytes' > "$HOME/.agents/skills/assets/logo.png"
echo "Put the logo first." >> "$HOME/.agents/skills/assets/SKILL.md"
msl keep assets -m "logo" >/dev/null
msl diff assets --upstream > "$HOME/change.patch"
has "a binary change is carried in full" "$(cat "$HOME/change.patch")" "GIT binary patch"
# The source repo, as published, and the user's existing fork with an unrelated commit on it.
up="$HOME/acme-up"; fork="$HOME/acme-fork"; gc() { git -c user.name=t -c user.email=t@t "$@"; }
mkdir -p "$up/skills/assets" && git -C "$up" init -q && git -C "$up" symbolic-ref HEAD refs/heads/main
printf -- '---\nname: assets\ndescription: test skill assets\n---\n\n# assets\nUse the logo.\n' > "$up/skills/assets/SKILL.md"
git -C "$up" add -A && gc -C "$up" commit -qm published
git clone -q "$up" "$fork" && git -C "$fork" remote rename origin upstream
echo "unrelated" > "$fork/NOTES.md" && git -C "$fork" add -A && gc -C "$fork" commit -qm "unrelated fork commit"
# contribute.md's PR steps, minus gh: branch from upstream's default branch, apply, commit.
git -C "$fork" fetch -q upstream main && git -C "$fork" switch -q -c msl-change upstream/main
check "the patch applies with the printed command" git -C "$fork" apply --directory=skills/assets "$HOME/change.patch"
git -C "$fork" add -A
gc -C "$fork" commit -qm "logo first" >/dev/null 2>&1 || true  # if nothing applied, the checks below report it
has "the PR branch carries only the change's commit" "$(git -C "$fork" log --oneline upstream/main..HEAD | wc -l | tr -d ' ')" "1"
lacks "and none of the fork's unrelated files" "$(git -C "$fork" diff --stat upstream/main..HEAD)" "NOTES.md"
check "the binary file arrives byte for byte" cmp "$HOME/.agents/skills/assets/logo.png" "$fork/skills/assets/logo.png"
has "with the text change too" "$(cat "$fork/skills/assets/SKILL.md")" "Put the logo first."
rm -rf "$up" "$fork" "$HOME/change.patch"

echo "skill inside a git repo"
mkdir -p "$HOME/work" && git -C "$HOME/work" init -q
skill "$HOME/work/.cursor/skills/deploy" deploy "Deploy carefully."
git -C "$HOME/work" add -A && git -C "$HOME/work" -c user.name=t -c user.email=t@t commit -qm init
has "a skill in a git repo is managed like your own" "$(cd "$HOME/work" && msl add deploy)" "added deploy (local)"
echo "Run the smoke test first." >> "$HOME/work/.cursor/skills/deploy/SKILL.md"
msl keep deploy -m "smoke test" >/dev/null
# A teammate's change arrives with git pull; git merges it with the uncommitted refinement.
git -C "$HOME/work" stash -q
sed 's/^# deploy$/# deploy (announce in the channel)/' "$HOME/work/.cursor/skills/deploy/SKILL.md" > "$HOME/x" && mv "$HOME/x" "$HOME/work/.cursor/skills/deploy/SKILL.md"
git -C "$HOME/work" -c user.name=t -c user.email=t@t commit -qam "team change"
git -C "$HOME/work" stash pop -q
has "what a pull brought is a live edit" "$(state_of deploy)" "changed"
has "whose diff shows it" "$(msl diff deploy)" "+# deploy (announce in the channel)"
msl keep deploy -m "team: announce in the channel" >/dev/null
out="$(cat "$HOME/work/.cursor/skills/deploy/SKILL.md")"
if grep -qF -- "smoke test" <<<"$out" && grep -qF -- "announce in the channel" <<<"$out"; then ok "kept with your refinement"; else bad "kept with your refinement" "$out"; fi
has "msl never commits in the repo" "$(git -C "$HOME/work" rev-list --count HEAD)" "2"
check "a repo skill has no upstream for msl to update" fails msl update deploy

echo "edge cases"
# The skills CLI without --copy links the Claude Code folder to ~/.agents/skills.
skill "$HOME/.agents/skills/linked" linked
ln -s "$HOME/.agents/skills/linked" "$HOME/.claude/skills/linked"
has "a symlinked install is recognized as a link" "$(msl add linked)" "also loaded from ~/.claude/skills/linked (a link to it)"
echo "via the link" >> "$HOME/.claude/skills/linked/SKILL.md"
has "an edit through the link is a live edit" "$(state_of linked)" "changed"
has "and can be kept" "$(msl keep linked -m link)" "v2 kept"
# Scripts inside a skill keep their executable bit through discard and rollback.
mkdir -p "$HOME/.agents/skills/tooling/scripts"
skill "$HOME/.agents/skills/tooling" tooling
printf '#!/bin/sh\necho hi\n' > "$HOME/.agents/skills/tooling/scripts/run.sh" && chmod +x "$HOME/.agents/skills/tooling/scripts/run.sh"
msl add tooling >/dev/null
echo "x" >> "$HOME/.agents/skills/tooling/scripts/run.sh"; msl discard tooling >/dev/null
check "discard keeps scripts executable" test -x "$HOME/.agents/skills/tooling/scripts/run.sh"
for i in 2 3 4 5 6 7 8 9 10 11; do echo "line $i" >> "$HOME/.agents/skills/tooling/SKILL.md"; msl keep tooling -m "step $i" >/dev/null; done
has "versions past v9 count up correctly" "$(version_of tooling)" "v11"
has "rollback to a two-digit version" "$(msl rollback tooling v10)" "v12: tooling now has the content of v10"
check "rollback keeps scripts executable" test -x "$HOME/.agents/skills/tooling/scripts/run.sh"
# Windows line endings and a name that differs from the folder name.
mkdir -p "$HOME/.agents/skills/folder-name"
printf -- '---\r\nname: real-name\r\ndescription: crlf\r\n---\r\nbody\r\n' > "$HOME/.agents/skills/folder-name/SKILL.md"
has "a skill is found by its frontmatter name, even with CRLF" "$(msl add real-name)" "added real-name (local) as v1"
# Parallel sessions logging feedback while another checks status.
for i in 1 2 3 4 5 6; do
  ( echo x | msl feedback add tooling -t "parallel $i" >/dev/null 2>&1 ) &
  ( msl status tooling >/dev/null 2>&1 ) &
done
wait
has "parallel feedback gets distinct ids" "$(find "$HOME/.meta-skill-loop/skills/tooling/feedback" -name "fb-*.md" | wc -l | tr -d ' ')" "6"
lacks "parallel calls don't see phantom edits" "$(cat "$HOME/.meta-skill-loop/skills/tooling/feedback"/*.md)" "+edits"
has "and the skill is still clean" "$(state_of tooling)" "clean"

# `npx skills update` has no --copy: it reinstalls the Claude Code copy as a link
# into ~/.agents/skills. The one folder stays the one folder.
skill "$HOME/.agents/skills/relinked" relinked "Base."
skill "$HOME/.claude/skills/relinked" relinked "Base."
lock relinked 111111111111
msl add relinked >/dev/null
msl link relinked >/dev/null
echo "Mine." >> "$HOME/.claude/skills/relinked/SKILL.md"
msl keep relinked -m mine >/dev/null
rm -rf "$HOME/.agents/skills/relinked" "$HOME/.claude/skills/relinked"
skill "$HOME/.agents/skills/relinked" relinked "Base, updated upstream."
ln -s ../../.agents/skills/relinked "$HOME/.claude/skills/relinked"
lock relinked 222222222222
has "an installer update is detected" "$(state_of relinked)" "upstream"
lacks "the installer's own link isn't flagged" "$(msl status relinked)" "separate copy"
msl update relinked --no-fetch >/dev/null
check "recording it leaves the skill in place, not empty" test -f "$HOME/.agents/skills/relinked/SKILL.md"
has "and your version stays live in every tool" "$(cat "$HOME/.claude/skills/relinked/SKILL.md")" "Mine."

echo "review fixes"
# A waiting update is applied only if nothing changed since it was prepared.
skill "$HOME/.agents/skills/pending" pending "Line one.

Line two."
lock pending 111111111111
msl add pending >/dev/null
sed 's/^Line one.$/Line one, refined./' "$HOME/.agents/skills/pending/SKILL.md" > "$HOME/x" && mv "$HOME/x" "$HOME/.agents/skills/pending/SKILL.md"
msl keep pending -m refined >/dev/null
skill "$HOME/.agents/skills/pending" pending "Line one.

Line two, upstream."
lock pending 222222222222
msl update pending --no-fetch --review >/dev/null
echo "Edited during the review." >> "$HOME/.agents/skills/pending/SKILL.md"
check "apply refuses when the skill changed during the review" fails msl update pending --apply
has "and the new edit is untouched" "$(cat "$HOME/.agents/skills/pending/SKILL.md")" "Edited during the review."
has "and no version was made" "$(version_of pending)" "v2"
msl update pending --abort >/dev/null
msl discard pending >/dev/null
msl update pending --no-fetch --review >/dev/null
echo "Added while reviewing." >> "$HOME/.meta-skill-loop/skills/pending/merge/SKILL.md"
has "a fresh review applies" "$(msl update pending --apply -m "review note")" "v3: pending now runs upstream 222222222222"
has "an edit made during the review is in the result" "$(cat "$HOME/.agents/skills/pending/SKILL.md")" "Added while reviewing."
has "and recorded as a change of its own" "$(msl changes pending)" "review note"

# A version is never claimed if git can't record it.
msl git tooling config commit.gpgsign true && msl git tooling config gpg.program false
echo "unsigned edit" >> "$HOME/.agents/skills/tooling/SKILL.md"
tfid="$(echo x | msl feedback add tooling -t signing | awk 'NR == 1 { print $1 }')"
check "keep fails when git can't commit" fails msl keep tooling -m signed --fixes "$tfid"
has "no version was claimed" "$(version_of tooling)" "v12*"
check "the feedback stays open" grep -q '^status: open$' "$HOME/.meta-skill-loop/skills/tooling/feedback/$tfid.md"
has "the edit is still live" "$(cat "$HOME/.agents/skills/tooling/SKILL.md")" "unsigned edit"
msl git tooling config --unset commit.gpgsign && msl git tooling config --unset gpg.program
msl discard tooling >/dev/null

# --fixes must name feedback on the skill being kept.
echo "B change" >> "$HOME/.agents/skills/linked/SKILL.md"
check "keep refuses feedback from another skill" fails msl keep linked -m x --fixes "$tfid"
has "and makes no version" "$(version_of linked)" "v2*"
msl discard linked >/dev/null

# One msl command at a time; a lock left by a crashed run is cleared.
for i in 1 2 3; do
  echo "par $i" >> "$HOME/.agents/skills/tooling/SKILL.md"
  ( msl keep tooling -m "par $i" >/dev/null 2>&1 ) &
  ( msl diff tooling v1 >/dev/null 2>&1 ) &
  wait
done
has "keeps racing with diffs record every edit" "$(msl git tooling show mine:SKILL.md)" "par 3"
has "and leave the skill clean" "$(state_of tooling)" "clean"
mkdir -p "$HOME/.meta-skill-loop/lock" && echo 999999 > "$HOME/.meta-skill-loop/lock/pid"
has "a stale lock doesn't block" "$(state_of tooling)" "clean"
check "and the lock is released after each command" test ! -e "$HOME/.meta-skill-loop/lock"

# Feedback ids are unique across skills, even when logged at the same moment.
for i in 1 2 3 4 5 6; do
  ( echo x | msl feedback add tooling -t "a$i" >/dev/null 2>&1 ) &
  ( echo x | msl feedback add linked -t "b$i" >/dev/null 2>&1 ) &
done
wait
check "parallel feedback on two skills gets distinct ids" test -z "$(find "$HOME/.meta-skill-loop/skills" -name 'fb-*.md' | sed 's#.*/##' | sort | uniq -d)"

# The skills CLI lock speaks only for folders the CLI installed.
skill "$HOME/.agents/skills/shared-name" shared-name "The public one."
lock shared-name 333333333333
mkdir -p "$HOME/team3/.cursor/skills" && git -C "$HOME/team3" init -q
skill "$HOME/team3/.cursor/skills/shared-name" shared-name "The team's own."
git -C "$HOME/team3" add -A && git -C "$HOME/team3" -c user.name=t -c user.email=t@t commit -qm init
has "a project skill sharing a name with a CLI install isn't taken for it" "$(msl add "$HOME/team3/.cursor/skills/shared-name")" "added shared-name (local)"

echo "review round 2"
# An installer release that changes only a dotfile is acknowledged, so a later edit is yours.
skill "$HOME/.agents/skills/dotrel" dotrel "Base."
lock dotrel 111111111111
msl add dotrel >/dev/null
echo "meta" > "$HOME/.agents/skills/dotrel/.skill-meta"
lock dotrel 222222222222
has "a dotfile-only release leaves the skill clean" "$(state_of dotrel)" "clean"
echo "My edit." >> "$HOME/.agents/skills/dotrel/SKILL.md"
has "a later edit is a live edit, not an installer update" "$(state_of dotrel)" "changed"
msl update dotrel --no-fetch --check >/dev/null 2>&1 || true
has "and checking for updates never takes it away" "$(cat "$HOME/.agents/skills/dotrel/SKILL.md")" "My edit."
has "it can be kept" "$(msl keep dotrel -m mine)" "v2 kept"

# The skill's own .gitignore doesn't change what msl versions.
skill "$HOME/.agents/skills/ignored" ignored
echo "notes" > "$HOME/.agents/skills/ignored/notes.txt"
msl add ignored >/dev/null
printf 'notes.txt\ndraft.md\n' > "$HOME/.agents/skills/ignored/.gitignore"
has "a new .gitignore doesn't make tracked files look deleted" "$(state_of ignored)" "clean"
lacks "and the diff shows nothing" "$(msl diff ignored)" "notes.txt"
echo "draft" > "$HOME/.agents/skills/ignored/draft.md"
has "a file the skill's .gitignore lists is still a skill file" "$(state_of ignored)" "changed"
msl keep ignored -m draft >/dev/null
has "keep leaves the skill clean" "$(state_of ignored)" "clean"
has "and the version has the file" "$(msl git ignored show mine:draft.md)" "draft"
echo "more" >> "$HOME/.agents/skills/ignored/notes.txt"; msl discard ignored >/dev/null
has "discard leaves it clean too" "$(state_of ignored)" "clean"

# Two conversation files with the same name never overwrite each other's copy.
mkdir -p "$HOME/chats/a" "$HOME/chats/b"
echo '{"chat":"A"}' > "$HOME/chats/a/session.jsonl"; echo '{"chat":"B"}' > "$HOME/chats/b/session.jsonl"
sa="$(echo x | msl feedback add ignored -t a --session "$HOME/chats/a/session.jsonl" | awk 'NR == 1 { print $1 }')"
echo x | msl feedback add ignored -t b --session "$HOME/chats/b/session.jsonl" >/dev/null
check "each feedback keeps its own conversation" grep -q '"A"' "$(msl feedback list ignored --all | awk -v id="$sa" '$0 == "id: " id { f = 1 } f && !d && /^session: / { print $2; d = 1 }' | sed "s#^~#$HOME#")"

# Taking upstream as published is a valid decision while a merge waits for review.
msl update pending --no-fetch >/dev/null 2>&1 || true
skill "$HOME/.agents/skills/pending" pending "Line one.

Line two, upstream again."
lock pending 444444444444
msl update pending --no-fetch >/dev/null
has "--take-upstream works with a merge waiting" "$(msl update pending --take-upstream --yes --no-fetch)" "as published"

echo "review round 3"
# A folder is tracked once, whatever name it is asked for by.
skill "$HOME/.cursor/skills/once" once "One folder."
msl add "$HOME/.cursor/skills/once" --as uno >/dev/null
out="$(echo x | msl feedback add once -t "by its installed name")"
has "feedback by the installed name goes to the skill tracked from that folder" "$out" "logged for uno"
lacks "and tracks nothing new" "$out" "now tracking"
check "the folder is not tracked a second time" test ! -d "$HOME/.meta-skill-loop/skills/once"
has "adding the folder again says what it is tracked as" "$(msl add "$HOME/.cursor/skills/once" 2>&1 || true)" "is already tracked, as 'uno'"
has "another command by the installed name names the key" "$(msl status once 2>&1 || true)" "tracked here as 'uno'"
has "feedback by path finds it too" "$(echo x | msl feedback add "$HOME/.cursor/skills/once" -t "by path")" "logged for uno"
# A command that fails its own checks leaves nothing behind.
skill "$HOME/.cursor/skills/untouched" untouched "Not yet."
check "feedback without a title fails" fails_on x msl feedback add untouched
check "and did not start tracking the skill" test ! -d "$HOME/.meta-skill-loop/skills/untouched"
has "an option without its value says so" "$(echo x | msl feedback add untouched -t t --field 2>&1 || true)" "--field needs a value"
out="$(echo x | msl feedback add "$HOME/.cursor/skills/untouched" -t "by path, untracked")"
has "feedback by path starts tracking" "$out" "now tracking untouched (local) as v1"
# Fields: the last one counts; msl's own names are refused.
uf="$(echo x | msl feedback add untouched -t dup --field run=1 --field run=2 | awk 'NR == 1 { print $1 }')"
has "a field given twice keeps the last value" "$(grep -c '^run: ' "$HOME/.meta-skill-loop/skills/untouched/feedback/$uf.md") $(grep '^run: ' "$HOME/.meta-skill-loop/skills/untouched/feedback/$uf.md")" "1 run: 2"
check "body is not a field name" fails_on x msl feedback add untouched -t t --field body=x
# JSON: text ending in a backslash-n, a heading used twice, a heading in another script.
printf '## Seen\nit printed a literal \\n\n\n## Seen\nagain\n\n## Qué pasó\nnada\n' | msl feedback add untouched -t "edge text" >/dev/null
out="$(msl feedback list untouched --json)"
check "feedback JSON stays valid with a trailing backslash-n" json_ok <<<"$out"
has "the same heading twice is one section" "$out" '"seen":"it printed a literal \\n\n\nagain"'
has "a heading in another language keeps its letters" "$out" '"qué_pasó":"nada"'
# The same under any locale, and text that is not valid UTF-8 stops nothing (macOS sed and awk would).
has "the same in a UTF-8 locale" "$(LC_ALL=en_US.UTF-8 msl feedback list untouched --json 2>&1)" '"qué_pasó":"nada"'
printf 'caf\351 au lait\n\n## R\351sum\351\nlatin-1 bytes\n' | LC_ALL=en_US.UTF-8 msl feedback add untouched -t "bytes $(printf '\351')" >/dev/null
# (the odd bytes are dropped before grep sees them: macOS grep stops on them too)
out="$(LC_ALL=en_US.UTF-8 msl feedback list untouched --json 2>&1 | LC_ALL=C tr -cd '\11\12\40-\176')"
has "an entry with bytes that are not UTF-8 is logged and listed" "$out" 'latin-1 bytes'
lacks "without an error" "$out" "msl:"
# A hook is the user's program: it runs in the user's locale, not msl's.
mkdir -p "$HOME/.meta-skill-loop/hooks"
# shellcheck disable=SC2016
printf '#!/bin/sh\necho "locale ${LC_ALL-unset}" > "$HOME/hooklc.log"\n' > "$HOME/.meta-skill-loop/hooks/feedback"; chmod +x "$HOME/.meta-skill-loop/hooks/feedback"
echo x | LC_ALL=en_US.UTF-8 msl feedback add untouched -t "hook locale" >/dev/null
has "a hook gets the user's locale back" "$(cat "$HOME/hooklc.log")" "locale en_US.UTF-8"
( unset LC_ALL; echo x | msl feedback add untouched -t "hook locale unset" >/dev/null )
has "or none, when the user set none" "$(cat "$HOME/hooklc.log")" "locale unset"
rm "$HOME/.meta-skill-loop/hooks/feedback"
# Tabs in a summary don't shift the columns other tools read.
echo "T." >> "$HOME/.cursor/skills/untouched/SKILL.md"; msl keep untouched -m "tab	in the summary" >/dev/null
has "a tab in a summary is a space in history --json" "$(msl history --json untouched)" '"change":"tab in the summary","live":true'
check "status --json of an unknown skill fails" fails msl status nope --json
# Hooks run after the workspace is released, v1 included.
mkdir -p "$HOME/.meta-skill-loop/hooks"
# shellcheck disable=SC2016
printf '#!/bin/sh\n[ -d "$HOME/.meta-skill-loop/lock" ] && echo "held $*" >> "$HOME/hook2.log" || echo "free $*" >> "$HOME/hook2.log"\n' > "$HOME/.meta-skill-loop/hooks/version"
chmod +x "$HOME/.meta-skill-loop/hooks/version"
skill "$HOME/.cursor/skills/hooked" hooked "Hook me."
msl add hooked >/dev/null
has "adding a skill raises a version event for v1, outside the lock" "$(cat "$HOME/hook2.log")" "free version hooked v1"
rm -f "$HOME/.meta-skill-loop/hooks/version" "$HOME/.meta-skill-loop/hooks/feedback"
# A lock nobody owns (its holder was killed before writing its pid) is cleared.
mkdir "$HOME/.meta-skill-loop/lock"
has "an ownerless lock is cleared after a few seconds" "$(msl status hooked)" "hooked"
# Undo: nothing left to undo is said, not versioned.
has "v1 with live edits points at discard" "$(echo more >> "$HOME/.cursor/skills/hooked/SKILL.md"; msl undo hooked 2>&1 || true)" "msl discard hooked"
msl keep hooked -m "more" >/dev/null
rm -rf "$HOME/.meta-skill-loop/skills/hooked/changes"   # versions from before changes were recorded
msl undo hooked v2 >/dev/null
has "a version already undone is not undone twice" "$(msl undo hooked v2 2>&1 || true)" "nothing of v2 is left"
has "and no empty version is made" "$(version_of hooked)" "v3"
# A copy of a tracked skill that turns up later is a copy, not a new skill.
skill "$HOME/.agents/skills/twin" twin "Twin one."
msl add twin >/dev/null
echo "Twin two." >> "$HOME/.agents/skills/twin/SKILL.md"; msl keep twin -m "two" >/dev/null
before="$(msl status | grep 'not tracked yet' || true)"
skill "$HOME/.claude/skills/twin" twin "Twin one."
out="$(msl status)"
has "a later copy is named, with the way to link it" "$out" ".claude/skills/twin is a separate copy of it"
has "and is not counted as a skill to track" "$(printf '%s\n' "$out" | grep 'not tracked yet' || true)|" "$before|"
has "add lists it as a copy" "$(msl add)" "copy     twin (of twin: msl link twin)"
has "link makes it a link" "$(msl link twin)" "linked ~/.claude/skills/twin -> ~/.agents/skills/twin"
has "which then loads your version" "$(cat "$HOME/.claude/skills/twin/SKILL.md")" "Twin two."
lacks "status is quiet afterwards" "$(msl status twin)" "separate copy"
# The skills CLI lock describes one folder: a second skill of that name is your own.
skill "$HOME/.agents/skills/shared" shared "From the CLI."
lock shared s1s1s1s1s1s1
msl add shared >/dev/null
skill "$HOME/.claude/skills/shared" shared "My own, same name."
has "a same-named skill elsewhere does not inherit the lock entry" "$(msl add "$HOME/.claude/skills/shared" --as my-shared)" "added my-shared (local)"
# Undoing an update goes back to the upstream it was built on, and says so everywhere.
echo "Mine." >> "$HOME/.agents/skills/shared/SKILL.md"; msl keep shared -m "mine" --why "needed" >/dev/null
printf -- '---\nname: shared\ndescription: test skill shared, v2\n---\n\n# shared\nFrom the CLI.\n' > "$HOME/.agents/skills/shared/SKILL.md"
lock shared s2s2s2s2s2s2
msl update shared --no-fetch >/dev/null
has "status --json names the base after an update" "$(msl status shared --json)" '"base":"s2s2s2s2s2s2"'
has "undoing the update by its version works like plain undo" "$(msl undo shared v3)" "now has the content of v2"
has "the base is the older upstream again" "$(msl status shared --json)" '"base":"s1s1s1s1s1s1"'
has "status says the newer upstream is not taken" "$(msl status shared)" "upstream s2s2s2s2s2s2 is recorded but not in your version yet"
has "a patch for upstream says it is behind" "$(msl diff shared --upstream)" "a newer upstream (s2s2s2s2s2s2) is recorded"
out="$(msl update shared --no-fetch)"
has "and update takes it again, with your change" "$out" "v5: shared now runs upstream s2s2s2s2s2s2 with your changes (kept c1)"
out="$(cat "$HOME/.agents/skills/shared/SKILL.md")"
if grep -qF -- "test skill shared, v2" <<<"$out" && grep -qF -- "Mine." <<<"$out"; then ok "with both texts"; else bad "with both texts" "$out"; fi
has "rollback across an update asks first" "$(msl rollback shared v2 || true)" "also goes back to the upstream it was built on"
# Updating everything never fetches over edits that aren't kept.
echo "Not kept yet." >> "$HOME/.agents/skills/shared/SKILL.md"
out="$(msl update --no-fetch 2>&1)" && rc=0 || rc=$?
has "update-all skips a skill with live edits and says why" "$out" "shared: skipped, it has live edits (saved)"
has "and reports it in its exit status" "$rc" "1"
has "the edits are still there" "$(cat "$HOME/.agents/skills/shared/SKILL.md")" "Not kept yet."
msl discard shared >/dev/null

echo "review round 4"
gc() { git -c user.name=t -c user.email=t@t "$@"; }
# A user-level skill and a project's install of the same skill are two installs: never linked.
skill "$HOME/.agents/skills/twoscope" twoscope "Same text."
pj="$HOME/projs"; mkdir -p "$pj" && git -C "$pj" init -q
skill "$pj/.agents/skills/twoscope" twoscope "Same text."
out="$(cd "$pj" && msl add "$HOME/.agents/skills/twoscope")"
has "a project's install of the same skill is left alone" "$out" "installed on its own"
lacks "and no link is offered" "$out" "msl link"
( cd "$pj" && msl link twoscope >/dev/null )
check "the project's folder is still a folder" test ! -L "$pj/.agents/skills/twoscope"
lacks "status does not call it a copy" "$(cd "$pj" && msl status twoscope)" "separate copy"

# The same name installed for the user and in this project: feedback by name alone would pick one silently.
out="$(cd "$pj" && echo x | msl feedback add twoscope -t "Which one" 2>&1 || true)"
has "feedback by a name loaded twice here asks which" "$out" "more than one skill named 'twoscope' is loaded here"
has "naming each by its folder" "$out" "/projs/.agents/skills/twoscope (not tracked yet): msl feedback add "
check "and logs nothing" test -z "$(ls "$HOME/.meta-skill-loop/skills/twoscope/feedback" 2>/dev/null)"
has "the folder says which: the user's" "$(cd "$pj" && echo x | msl feedback add "$HOME/.agents/skills/twoscope" -t "The user's one")" "logged for twoscope"
has "outside the project the name is enough" "$(echo x | msl feedback add twoscope -t "From elsewhere")" "logged for twoscope"
has "a name that is taken says how to track the other one" "$(cd "$pj" && msl add twoscope 2>&1 || true)" "to track it too, msl add ~/projs/.agents/skills/twoscope --as <name>"
has "the list says so too" "$(cd "$pj" && msl add)" "name taken: msl add <its folder> --as <name>"
out="$(cd "$pj" && msl add "$pj/.agents/skills/twoscope" --as twoscope-proj)"
has "the project's one is tracked under its own name" "$out" "added twoscope-proj (local) as v1"
has "and the user's is named as tracked, not as unknown" "$out" "is tracked separately, as 'twoscope'"
lacks "not as a skill that is not tracked" "$out" "it is not tracked"
has "the folder says which: the project's" "$(cd "$pj" && echo x | msl feedback add "$pj/.agents/skills/twoscope" -t "The project's one")" "logged for twoscope-proj"
has "its own name works as well" "$(cd "$pj" && echo x | msl feedback add twoscope-proj -t "By its name here")" "logged for twoscope-proj"

# A second msl source: fetch first, record after; your version keeps its base.
r4="$HOME/r4repo"; mkdir -p "$r4/skills/top" && git -C "$r4" init -q
r4body() { printf -- '---\nname: top\ndescription: test skill top\n---\n\n# top\n\n%s\n\n## Steps\n\nStep one.\n\n## Output\n\nPlain.\n%s' "$2" "${3:-}" > "$1/SKILL.md"; }
r4body "$r4/skills/top" "Rule one."
gc -C "$r4" add -A && gc -C "$r4" commit -qm one
top="$HOME/.claude/skills/top"; mkdir -p "$top"; r4body "$top" "Rule one."
msl add top >/dev/null
check "a source that can't be read is refused" fails msl source top "$HOME/no such repo" --path sub/dir --ref nope
lacks "and nothing about it was recorded" "$(cat "$HOME/.meta-skill-loop/skills/top/skill.yaml")" "source_"
has "the skill is still your own" "$(cat "$HOME/.meta-skill-loop/skills/top/skill.yaml")" "kind: local"
check "a path with a backslash is refused" fails msl source top "$r4" --path 'a\nb'
check "a path that leaves the repository is refused" fails msl source top "$r4" --path ../elsewhere
check "a ref that is an option is refused" fails msl source top "$r4" --ref --upload-pack=x
msl source top "$r4" --path skills/top >/dev/null
r4body "$top" "Rule one." "Mine.
"; msl keep top -m "mine" --why "needed" >/dev/null
has "the same source again changes nothing" "$(msl source top "$r4" --path skills/top)" "top already follows"
r4body "$r4/skills/top" "Rule one, fixed."
gc -C "$r4" add -A && gc -C "$r4" commit -qm two
r4b="$HOME/r4moved"; git clone -q "$r4" "$r4b"
out="$(msl source top "$r4b" --path skills/top)"
has "a new source is recorded" "$out" "top now follows $r4b (skills/top)"
has "and what it publishes is left for update" "$out" "is not in your version yet"
lacks "your version is not re-based without the text" "$(msl update top --check)" "up to date"
out="$(msl update top)"
has "update then replays your change on it" "$out" "top now runs upstream"
out="$(cat "$top/SKILL.md")"
if grep -qF "Rule one, fixed." <<<"$out" && grep -qF "Mine." <<<"$out"; then ok "the result has the fix and your change"; else bad "the result has the fix and your change" "$out"; fi
# What the copy differs in is named, file by file.
mkdir -p "$HOME/.claude/skills/top2"; r4body "$HOME/.claude/skills/top2" "Rule one, fixed."
echo "extra" > "$HOME/.claude/skills/top2/mine.md"
echo "theirs" > "$r4/skills/top/theirs.md"; gc -C "$r4" add -A && gc -C "$r4" commit -qm three
msl add "$HOME/.claude/skills/top2" --as top2 >/dev/null
out="$(msl source top2 "$r4" --path skills/top)"
has "a file only in your copy is named" "$out" "mine.md (only in your copy)"
has "a file your copy lacks counts as removed by you" "$out" "theirs.md (not in your copy: counts as removed by you)"

# Giving a change up during an update leaves nothing of it in the result.
r4body "$top" "Rule one, my way." "Mine.
"; msl keep top -m "my way" --why "prefer mine" >/dev/null
r4body "$r4/skills/top" "Rule one, rewritten."
gc -C "$r4" add -A && gc -C "$r4" commit -qm four
msl source top "$r4" --path skills/top >/dev/null
out="$(msl update top --no-fetch 2>&1 || true)"
has "the change that does not fit stops the update" "$out" "does not fit the new text"
echo "left over" > "$HOME/.meta-skill-loop/skills/top/merge/helper.md"
msl update top --skip >/dev/null 2>&1 || true
check "a file made while giving up does not wait in the result" test ! -f "$HOME/.meta-skill-loop/skills/top/merge/helper.md"
msl update top --apply >/dev/null 2>&1 || true
check "nor reach the skill" test ! -f "$top/helper.md"
has "the update went through without the change given up" "$(cat "$top/SKILL.md")" "Rule one, rewritten."

# A trial only rewords text files that are already there.
tr4="$HOME/.cursor/skills/tr4"
skill "$tr4" tr4 "Answer."; echo "guide" > "$tr4/guide.md"; mkdir -p "$tr4/scripts"; echo "echo hi" > "$tr4/scripts/run.sh"
msl add tr4 >/dev/null; msl auto tr4 try >/dev/null
mv "$tr4/SKILL.md" "$tr4/OLD.md"
has "a trial may not move the skill file away" "$(msl keep tr4 -m x --why x --trial 2>&1 || true)" "already there"
mv "$tr4/OLD.md" "$tr4/SKILL.md"
mv "$tr4/scripts/run.sh" "$tr4/scripts/run.md"
has "nor turn a script into a text file" "$(msl keep tr4 -m x --why x --trial 2>&1 || true)" "already there"
mv "$tr4/scripts/run.md" "$tr4/scripts/run.sh"
rm "$tr4/guide.md"
has "nor delete a file" "$(msl keep tr4 -m x --why x --trial 2>&1 || true)" "already there"
echo "guide" > "$tr4/guide.md"
# A complaint about a trial: the entry is logged even when the trial can't be undone alone.
t1="$(echo x | msl feedback add tr4 -t "Too terse" --severity P1 | awk 'NR == 1 { print $1 }')"
out="$(echo x | msl feedback add tr4 -t "Still terse" --severity P1)"
has "at try, an urgent entry says a trial may be made" "$out" "keep it on trial"
printf -- '---\nname: tr4\ndescription: test skill tr4\n---\n\n# tr4\nAnswer fully.\n' > "$tr4/SKILL.md"
msl keep tr4 -m "answer fully" --why "too terse" --fixes "$t1" --trial >/dev/null
out="$(echo x | msl feedback add tr4 -t "Third" --severity P1)"
has "while one is on trial, no second trial is suggested" "$out" "is still on trial: one at a time"
lacks "the note asks for a draft instead" "$out" "keep it on trial"
printf -- '---\nname: tr4\ndescription: test skill tr4\n---\n\n# tr4\nAnswer fully, with sources.\n' > "$tr4/SKILL.md"
msl confirm tr4 c1 >/dev/null 2>&1 || true
msl keep tr4 -m "with sources" --why "wanted" >/dev/null
has "a kept change is undone by name, with its title" "$(msl undo tr4)" 'c2 ("with sources") undone for tr4'
printf -- '---\nname: tr4\ndescription: test skill tr4\n---\n\n# tr4\nAnswer fully, briefly.\n' > "$tr4/SKILL.md"
msl keep tr4 -m "briefly" --why "wanted" --trial >/dev/null
printf -- '---\nname: tr4\ndescription: test skill tr4\n---\n\n# tr4\nAnswer fully, briefly, kindly.\n' > "$tr4/SKILL.md"
msl keep tr4 -m "kindly" --why "wanted" >/dev/null
out="$(echo x | msl feedback add tr4 -t "Too brief" --change c3; echo "exit $?")"
has "a trial that can't be undone alone: the entry is still logged" "$out" "logged for tr4"
has "with the one way on" "$out" "could not be taken back on its own"
has "and the command succeeds" "$out" "exit 0"
has "the skill is as it was" "$(cat "$tr4/SKILL.md")" "Answer fully, briefly, kindly."
check "the entry exists once" test "$(msl feedback list tr4 | grep -c 'title: Too brief')" = 1
msl undo tr4 >/dev/null
out="$(echo x | msl feedback add tr4 -t "Too brief again" --change c3)"
has "a trial taken back by a complaint is not retried unasked" "$out" "was just taken back: don't try again unasked"

# Share for a skill of your own.
skill "$HOME/.cursor/skills/ownsk" 'ownsk' "Mine entirely."
msl add ownsk >/dev/null; echo "More." >> "$HOME/.cursor/skills/ownsk/SKILL.md"; msl keep ownsk -m "more" --why "needed" >/dev/null
out="$(msl share ownsk --json)"
check "share --json is JSON for an own skill too" json_ok <<<"$out"
has "with its changes" "$out" '"changes":[{'
has "sending from an own skill is refused, not silently dropped" "$(msl share ownsk --sent https://example.com/1 --changes c1 2>&1 || true)" "there is no author to send to"
has "a patch of a change is still available" "$(msl share ownsk --patch c1)" "+More."
printf -- '---\nname: say "hi"\ndescription: quoted name\n---\n\n# q\nText.\n' > "$HOME/quoted.md"
mkdir -p "$HOME/.cursor/skills/quoted"; cp "$HOME/quoted.md" "$HOME/.cursor/skills/quoted/SKILL.md"
printf '{"version":3,"skills":{"say \\"hi\\"":{"source":"acme/skills","sourceUrl":"https://github.com/acme/skills.git","skillPath":"skills/q/SKILL.md","skillFolderHash":"q1q1q1q1q1q1"}}}' > "$HOME/.agents/.skill-lock.json"
msl add "$HOME/.cursor/skills/quoted" --as quoted --kind skills-cli >/dev/null
out="$(msl share quoted --json)"
check "a skill name with quotes keeps share --json valid" json_ok <<<"$out"
has "and the line a report ends with is in it" "$out" '"report_line":"<!-- meta-skill-loop report'
# Sent twice: the earlier address is said.
out="$(msl share shr --sent https://example.com/second --feedback "$sfb" 2>&1 || true)"
has "sending again says where it had gone" "$out" "(was: https://github.com/acme/skills/pull/7)"

# JSON for other tools: fixes is a list, per-base commits stay out.
out="$(msl changes top --json)"
check "changes --json is valid" json_ok <<<"$out"
has "fixes is a list" "$(msl changes tr4 --json)" '"fixes":["'
lacks "per-base commits are not in the JSON" "$out" '"commit.'
has "status --json says when a newer upstream is recorded" "$(msl status top --json)" '"behind":'

# Messages that name the one next step.
echo "Live." >> "$HOME/.cursor/skills/ownsk/SKILL.md"
has "undo with live edits says what to do with them" "$(msl undo ownsk c1 2>&1 || true)" "First keep them"
msl discard ownsk >/dev/null
has "a mistyped level is not taken for a skill" "$(msl auto tyr 2>&1 || true)" "neither a level"
msl auto ownsk notice >/dev/null
echo x | msl feedback add ownsk -t "Bad" --severity P1 >/dev/null
lacks "refine does not send the reader back to refine" "$(msl refine ownsk | sed -n '/Deal with this first/,/^## /p')" "msl refine ownsk"
bs="$(echo x | msl feedback add ownsk -t 'path C:\new\table' --field 'x_note=a\tb' | awk 'NR == 1 { print $1 }')"
bsf="$HOME/.meta-skill-loop/skills/ownsk/feedback/$bs.md"
check "a backslash in a title is kept as typed" grep -qF 'title: path C:\new\table' "$bsf"
msl feedback mark "$bs" declined >/dev/null
check "and survives a later change to the entry" grep -qF 'x_note: a\tb' "$bsf"
check "with the entry closed" grep -q '^status: declined$' "$bsf"
check "skill.yaml stays readable by others" test -n "$(find "$HOME/.meta-skill-loop/skills/ownsk/skill.yaml" -perm -044)"


echo "review round 5"
# Running a skill as published when the newest upstream is already the base: the user's changes go.
tf="$(echo x | msl feedback add top -t "Wants mine" | awk 'NR == 1 { print $1 }')"
r4body "$top" "Rule one, rewritten." "Mine again.
"; msl keep top -m "mine again" --why "wanted" --fixes "$tf" >/dev/null
tc="$(msl changes top --json | sed 's/.*"id":"\(c[0-9]*\)"[^}]*"title":"mine again".*/\1/')"
out="$(msl update top --take-upstream --yes --no-fetch)"
has "take-upstream with nothing new still drops the user's changes" "$out" "as published. Your changes are dropped, not lost"
lacks "the skill is the published text" "$(cat "$top/SKILL.md")" "Mine again."
check "the change is recorded as undone" grep -q '^status: undone$' "$HOME/.meta-skill-loop/skills/top/changes/$tc.md"
check "what the dropped change had fixed is open again" grep -q '^status: open$' "$HOME/.meta-skill-loop/skills/top/feedback/$tf.md"
has "with nothing of the user's left, it is simply up to date" "$(msl update top --take-upstream --no-fetch)" "top is up to date"
msl undo top >/dev/null
has "undo brings the changes back" "$(cat "$top/SKILL.md")" "Mine again."
check "and the change is the user's again" grep -q '^status: local$' "$HOME/.meta-skill-loop/skills/top/changes/$tc.md"
check "and what it fixed is fixed again" grep -q '^status: applied$' "$HOME/.meta-skill-loop/skills/top/feedback/$tf.md"

# A change on trial is not offered to the author yet.
msl auto top try >/dev/null
r4body "$top" "Rule one, rewritten." "Mine again, briefly.
"; msl keep top -m "briefly" --why "wanted" --trial >/dev/null
tt="$(open_trial_of top)"
out="$(msl share top)"
has "share lists a trial apart" "$out" "On trial, so not to be offered yet"
lacks "and does not point at the diff that holds it" "$out" "all of them at once"
has "a patch of a trial is refused" "$(msl share top --patch "$tt" 2>&1 || true)" "is still on trial"
msl confirm top "$tt" >/dev/null
has "once confirmed its patch is given" "$(msl share top --patch "$tt")" "+Mine again, briefly."

# The change's ref and record follow the commit that applies it now.
tg="$HOME/.meta-skill-loop/skills/top/git"
check "the ref of a change names the commit in its record" test "$(git --git-dir="$tg" rev-parse "refs/msl/changes/$tt")" = "$(awk '/^commit: /{ print $2 }' "$HOME/.meta-skill-loop/skills/top/changes/$tt.md")"

# msl source may point back at an older text: it is new to this skill all the same.
gc -C "$r4" tag older HEAD~1
out="$(msl source top "$r4" --path skills/top --ref older)"
has "a source that goes back to an older text is not called taken" "$out" "is not in your version yet"
lacks "nor already built on" "$out" "already built on"
has "status says an update is there" "$(msl status top --json)" '"behind":true'
msl source top "$r4" --path skills/top >/dev/null
skill "$HOME/.cursor/skills/relsrc" relsrc "Rule."
msl add relsrc >/dev/null
( cd "$(dirname "$r4")" && msl source relsrc "$(basename "$r4")" --path skills/top >/dev/null )
has "a folder given by a relative path is recorded whole" "$(sed -n 's/^source_url: //p' "$HOME/.meta-skill-loop/skills/relsrc/skill.yaml")" "$r4"
has "so an update finds it from anywhere" "$(cd / && msl update relsrc --check 2>&1; echo "exit $?")" "exit 0"

# Trials: only the text, not what a file may do; file names are shown as they are.
tr5="$HOME/.cursor/skills/tr5"
skill "$tr5" tr5 "Answer."; echo "note" > "$tr5/notes.md"
msl add tr5 >/dev/null; msl auto tr5 try >/dev/null
chmod +x "$tr5/notes.md"
if [ "$(git --git-dir="$HOME/.meta-skill-loop/skills/tr5/git" config core.filemode || echo true)" != false ]; then
  has "a trial may not make a file runnable" "$(msl keep tr5 -m x --why x --trial 2>&1 || true)" "changes whether a file can be run: notes.md."
fi
chmod -x "$tr5/notes.md"
echo "new" > "$tr5/caf$(printf '\303\251').md"
has "a file name outside ASCII is shown as it is" "$(msl keep tr5 -m x --why x --trial 2>&1 || true)" "caf$(printf '\303\251').md"
rm "$tr5/caf$(printf '\303\251').md"

# The record, as other tools read it.
echo "More." >> "$tr5/SKILL.md"; msl keep tr5 -m "more" --why "wanted" >/dev/null
out="$(msl changes tr5 --json)"
has "a change that fixed nothing says so with an empty list" "$out" '"fixes":[]'
out="$(msl changes tr5 c1 --json)"
check "one change is JSON too" json_ok <<<"$out"
has "with the change in it" "$out" '"change":{"id":"c1"'
m1="$(echo x | msl feedback add tr5 -t "Marked by hand" | awk 'NR == 1 { print $1 }')"
msl feedback mark "$m1" applied --fixed-in "$(version_of tr5)" >/dev/null
has "an entry marked fixed by hand is on the change's list" "$(msl changes tr5 --json)" "\"fixes\":[\"$m1\"]"
msl feedback mark "$m1" open >/dev/null
has "and off it when reopened" "$(msl changes tr5 --json)" '"fixes":[]'
# One entry is on one change at a time: a later fix takes it over.
k1="$(echo x | msl feedback add tr5 -t "Fixed twice" | awk 'NR == 1 { print $1 }')"
printf 'First try.\n' >> "$tr5/notes.md"; msl keep tr5 -m "first try" --why "wanted" --fixes "$k1" >/dev/null
ka="$(msl changes tr5 --json | sed 's/.*"id":"\(c[0-9]*\)"[^}]*"title":"first try".*/\1/')"
msl undo tr5 "$ka" >/dev/null; msl undo tr5 >/dev/null
check "a change that comes back fixes again what it fixed" grep -q '^status: applied$' "$HOME/.meta-skill-loop/skills/tr5/feedback/$k1.md"
echo "Second try." >> "$tr5/SKILL.md"; msl keep tr5 -m "second try" --why "wanted" --fixes "$k1" >/dev/null
lacks "undoing the earlier change leaves the entry with the later one" "$(msl undo tr5 "$ka")" "reopened $k1"
check "the entry is still fixed" grep -q '^status: applied$' "$HOME/.meta-skill-loop/skills/tr5/feedback/$k1.md"
check "fixes is not a field others may set on an entry" fails_on x msl feedback add tr5 -t "Reserved" --field fixes=fb-1
# shellcheck disable=SC2016
printf 'What happened.\n\n```\n## not a section\n```\n\n## Wanted\n\nBetter.\n' | msl feedback add tr5 -t "Fenced" >/dev/null
out="$(msl feedback list tr5 --json)"
check "feedback --json stays valid" json_ok <<<"$out"
lacks "a heading inside a code block is not a section" "$out" '"not_a_section"'
# shellcheck disable=SC2016
printf 'Quoted.\n\n````md\n```\n## inner\n```\n````\n\n   ~~~\n## indented\n   ~~~\n\n## Observed\n\nReal.\n' | msl feedback add tr5 -t "Nested fence" >/dev/null
out="$(msl feedback list tr5 --json)"
lacks "a longer fence holds a shorter one" "$out" '"inner"'
lacks "an indented fence counts" "$out" '"indented"'
has "the heading after them is a section" "$out" '"observed":"Real."'
has "the real section is" "$out" '"wanted":"Better."'
# One complaint about a change that also sits in the problem it fixed is counted once.
o1="$(echo x | msl feedback add tr5 -t "Wordy" | awk 'NR == 1 { print $1 }')"
msl problem add tr5 -t "Too wordy" --want "Short" --entries "$o1" >/dev/null
echo "Be short." >> "$tr5/SKILL.md"; msl keep tr5 -m "short" --why "too wordy" --fixes "$o1" >/dev/null
oc="$(msl changes tr5 --json | sed 's/.*"id":"\(c[0-9]*\)"[^}]*"title":"short".*/\1/')"
echo x | msl feedback add tr5 -t "Still wordy" --problem p1 --change "$oc" >/dev/null
has "one entry counts once against a change" "$(msl changes tr5 --json)" '"outcome_detail":"1 open complaint(s) since"'

# A complaint about a trial that can't be undone alone says why.
tr6="$HOME/.cursor/skills/tr6"
skill "$tr6" tr6 "Answer."; msl add tr6 >/dev/null; msl auto tr6 try >/dev/null
skill "$tr6" tr6 "Answer briefly."; msl keep tr6 -m "briefly" --why "wanted" --trial >/dev/null
skill "$tr6" tr6 "Answer briefly, kindly."; msl keep tr6 -m "kindly" --why "wanted" >/dev/null
out="$(echo x | msl feedback add tr6 -t "Too brief" --change c1 2>&1; echo "exit $?")"
has "the reason a trial could not be taken back is given" "$out" 'could not be taken back on its own: undoing only c1 ("briefly") conflicts with later versions'
has "in one sentence, and the command succeeds" "$out" "or refine.
The entry is logged."
has "with exit 0" "$out" "exit 0"
check "nothing is left behind" test ! -e "$HOME/.meta-skill-loop/skills/tr6/undo.err"

# An author who goes back to an older text is followed there (an installer, like a git source).
bk="$HOME/.agents/skills/back"; mkdir -p "$bk"
bkbody() { printf -- '---\nname: back\ndescription: test skill back\n---\n\n# back\n\n%s\n\n## Steps\n\nStep one.\n\n## Output\n\nPlain.\n%s' "$1" "${2:-}" > "$bk/SKILL.md"; }
bkbody "Text one."; lock back a1a1a1a1a1a1; msl add back >/dev/null
bkbody "Text one." "Mine.
"; msl keep back -m "mine" --why "wanted" >/dev/null
bkbody "Text two."; lock back b2b2b2b2b2b2; msl update back --no-fetch >/dev/null
has "the newer text is taken with the change on it" "$(cat "$bk/SKILL.md")" "Text two."
bkbody "Text one."; lock back c3c3c3c3c3c3
out="$(msl update back --no-fetch)"
has "a text the author went back to is taken as an update" "$out" "upstream c3c3c3c3c3c3"
has "the skill has that text" "$(cat "$bk/SKILL.md")" "Text one."
has "and the user's change" "$(cat "$bk/SKILL.md")" "Mine."

# A workspace written by a newer msl is not touched by an older one.
sed 's/^format: 1$/format: 2/' "$HOME/.meta-skill-loop/workspace.yaml" > "$HOME/x" && mv "$HOME/x" "$HOME/.meta-skill-loop/workspace.yaml"
has "a newer workspace format stops msl" "$(msl status 2>&1 || true)" "written by a newer meta-skill-loop (format 2"
check "with an error" fails msl feedback list
check "init stops there too" fails msl init
sed 's/^format: 2$/format: 1/' "$HOME/.meta-skill-loop/workspace.yaml" > "$HOME/x" && mv "$HOME/x" "$HOME/.meta-skill-loop/workspace.yaml"
check "the same format runs" msl status

# A home folder reached through a link (macOS: /var): folders are compared by where they really are.
real="$HOME"
ln -s "$real" "$real.link"
HOME="$real.link"
lp="$real/.claude/plugins/cache/mkt/toolkit"
# shellcheck disable=SC2088
has "a skill in a linked home shows under ~" "$(msl status tr5)" "~/.cursor/skills/tr5"
has "its path is the real one" "$(msl path tr5)" "$real/.cursor/skills/tr5"
if command -v node >/dev/null 2>&1; then
  printf '{"version":2,"plugins":{"toolkit@mkt":[{"scope":"user","installPath":"%s","version":"1.1.0"}]}}' "$lp/1.1.0" > "$HOME/.claude/plugins/installed_plugins.json"
  has "the installed plugin version is found through the link" "$(msl path plug)" "/toolkit/1.1.0/skills/plug"
  rm "$HOME/.claude/plugins/installed_plugins.json"
fi
HOME="$real"
rm "$real.link"

echo "found in the persona walks"
# A skill kept in the user's own repository and only linked into a tool.
own="$HOME/code/own skills"
skill "$own/linked-one" linked-one "Rule A."
git -C "$own" init -q; gc -C "$own" add -A; gc -C "$own" commit -qm "first"
ln -s "$own/linked-one" "$HOME/.claude/skills/linked-one"
out="$(msl add linked-one)"
has "a skill that is only linked in is found by name" "$out" "added linked-one (local) as v1"
has "its real folder is the one tracked" "$(msl path linked-one)" "$own/linked-one"
skill "$own/linked-one" linked-one "Rule B."
has "an edit not committed yet is a live edit" "$(state_of linked-one)" "changed"
gc -C "$own" commit -qam "rule B, as agreed"
out="$(msl status linked-one 2>&1)"
has "what is committed in its repository becomes a version on its own" "$out" "v2 is what its repository has now"
has "and it is no live edit to keep or discard" "$(state_of linked-one)" "clean"
has "the version is named after the commit" "$(msl history linked-one)" "rule B, as agreed"
has "update says where such a skill changes" "$(msl update linked-one 2>&1 || true)" "become versions on their own"
# A git lock a killed command left behind, and a workspace lock with no owner in it.
: > "$HOME/.meta-skill-loop/skills/linked-one/git/index.lock"
skill "$own/linked-one" linked-one "Rule C."
check "a git lock left by a killed command does not block the next one" msl keep linked-one -m "rule c" --why "wanted"
# Putting the committed text back (a checkout, a stash) is an edit undone, not a new commit.
git -C "$own" checkout -q -- .
has "text put back by git is live edits, not a version" "$(state_of linked-one)" "changed"
has "the version stays" "$(version_of linked-one)" "v3"
msl discard linked-one >/dev/null
gc -C "$own" commit -qam "rule C"
# Committed first, kept after: the change is still recorded with its reason.
skill "$own/linked-one" linked-one "Rule C, shorter."
gc -C "$own" commit -qam "shorter"
out="$(msl keep linked-one -m "shorter rule" --why "it ran long" 2>&1)"
has "an edit committed before msl keep is still kept as a change" "$out" "c2"
lacks "and not taken for the repository moving on" "$out" "is what its repository has now"
# Another branch brings an earlier version back: the changes made since no longer hold.
git -C "$own" checkout -q -b older HEAD~2
out="$(msl status linked-one 2>&1)"
has "another branch is a new version" "$out" "is what its repository has now"
check "a change that branch lacks is not counted as in the skill" grep -q '^status: undone$' "$HOME/.meta-skill-loop/skills/linked-one/changes/c2.md"
git -C "$own" checkout -q -
msl status linked-one >/dev/null 2>&1
check "back on the branch that has it, it holds again" grep -q '^status: local$' "$HOME/.meta-skill-loop/skills/linked-one/changes/c2.md"
mkdir "$HOME/.meta-skill-loop/lock"; : > "$HOME/.meta-skill-loop/lock/pid"
has "a workspace lock with an empty owner file is taken over" "$(msl status linked-one)" "linked-one"
# The repository moves: nothing is lost, and the record can follow.
mv "$own" "$HOME/code/own-moved"
rm "$HOME/.claude/skills/linked-one"
out="$(msl status linked-one 2>&1)"
has "a folder that is gone says what to do" "$out" "If it moved or was renamed: msl add <its new folder> --as linked-one"
out="$(msl history linked-one 2>&1; msl share linked-one 2>&1; msl diff linked-one 2>&1 || true)"
lacks "git's own errors stay out of it" "$out" "fatal:"
has "its history still reads" "$out" "rule c"
# A project's own skill of the same name is another skill: not followed, not attached.
pj="$HOME/proj-same"; skill "$pj/.claude/skills/linked-one" linked-one "A team's own rule."
git -C "$pj" init -q; gc -C "$pj" add -A; gc -C "$pj" commit -qm "team skills"
out="$(cd "$pj" && msl status linked-one 2>&1)"
lacks "a different skill of that name is not followed" "$out" "The record follows it"
has "the record stays without a folder" "$out" "missing"
out="$(msl add "$pj/.claude/skills/linked-one" 2>&1 || true)"
has "nor attached by adding its folder" "$out" "If it is another skill, give it its own name"
has "the team's skill is untouched" "$(cat "$pj/.claude/skills/linked-one/SKILL.md")" "A team's own rule."
vl="$(msl history linked-one --json | sed 's/.*"version":"\(v[0-9]*\)","date":"[^"]*","change":"[^"]*","live":true.*/\1/')"
out="$(msl add "$HOME/code/own-moved/linked-one")"
has "adding its new folder moves the record there" "$out" "linked-one now follows ~/code/own-moved/linked-one"
has "with its versions" "$(version_of linked-one)" "$vl"
mv "$HOME/code/own-moved" "$HOME/code/own-again"
ln -s "$HOME/code/own-again/linked-one" "$HOME/.claude/skills/linked-one"
out="$(msl status linked-one 2>&1)"
has "a link that leads to its new place is followed" "$out" "The record follows it"
has "and the skill is whole again" "$(state_of linked-one)" "clean"
# A workspace copied to another home (a backup put back, a new machine) works there.
real="$HOME"
copy="$(mktemp -d "${TMPDIR:-/tmp}"/"msl home.XXXXXX")"; copy="$(cd "$copy" && pwd -P)"
HOMES="$HOMES
$copy"
cp -R "$real/." "$copy/"
HOME="$copy"
out="$(msl history linked-one 2>&1)"
lacks "a copied workspace reads its history" "$out" "fatal:"
skill "$copy/code/own-again/linked-one" linked-one "Rule D, in the copy."
has "and sees its own folder" "$(state_of linked-one)" "changed"
HOME="$real"
has "the original is not touched by it" "$(state_of linked-one)" "clean"

# At "try", one plain complaint is enough for a trial; at "propose" it is not a pattern yet.
skill "$HOME/.claude/skills/one-try" one-try "Use plenty of emoji."
msl add one-try >/dev/null; msl auto one-try propose >/dev/null
lacks "one plain complaint is no pattern at propose" "$(echo x | msl feedback add one-try -t "Too many emoji")" "worth refining now"
msl auto one-try try >/dev/null
out="$(echo x | msl feedback add one-try -t "Still too many emoji")"
has "at try, a complaint just logged calls for a trial" "$out" "small fixes are to be tried here"
has "and says how to keep it on trial" "$out" "--trial"
skill "$HOME/.claude/skills/two-try" two-try "Use plenty of emoji."
msl add two-try >/dev/null; msl auto two-try try >/dev/null
lacks "a report sent in by someone else calls for no trial" "$(echo x | msl feedback add two-try -t "Emoji" --from https://example.com/issues/9 --tool report)" "worth refining now"
# msl path gives the folder of a skill not tracked yet, and tracks it.
skill "$HOME/.claude/skills/path-new" path-new
has "path tracks a skill that was not tracked" "$(msl path path-new 2>/dev/null)" "$HOME/.claude/skills/path-new"
check "and it is tracked from then on" msl status path-new

# An entry closed by hand counts as fixed in the version in use, so an older open one is not "came back".
echo x | msl feedback add one-try -t "Emoji in headings" --problem "$(msl problem add one-try -t "Emoji" --want "none" | sed 's/^\(p[0-9]*\).*/\1/')" >/dev/null
of="$(msl feedback list one-try --json | sed 's/.*"id":"\(fb-[a-z0-9-]*\)"[^}]*"title":"Emoji in headings".*/\1/')"
has "closing an entry by hand names the version in use" "$(msl feedback mark "$of" applied)" "(fixed in v1)"

# A source named late. The copy was taken a while ago: msl finds the published text it is.
ls="$HOME/latesrc"
mkdir -p "$ls/skills/late" && git -C "$ls" init -q
lbody() { printf -- '---\nname: %s\ndescription: test skill %s\n---\n\n# %s\n\n%s\n\n## Steps\n\nStep one.\n\n## Output\n\n%s\n' "$2" "$2" "$2" "$3" "$4" > "$1/SKILL.md"; }
lbody "$ls/skills/late" late "Rule one." "Plain."; gc -C "$ls" add -A; gc -C "$ls" commit -qm one
lbody "$ls/skills/late" late "Rule two." "Plain."; gc -C "$ls" commit -qam two
lbody "$ls/skills/late" late "Rule three." "Plain."; gc -C "$ls" commit -qam three
mkdir -p "$HOME/.claude/skills/late"; lbody "$HOME/.claude/skills/late" late "Rule one." "Plain."
msl add late >/dev/null
out="$(msl source late "$ls" --path skills/late)"
has "an old copy is recognised as an earlier published text" "$out" "Your copy is what it published at"
has "and not as an edited one" "$out" "unchanged. It has published a newer version since"
has "so it is behind, not up to date" "$(msl status late --json)" '"behind":true'
echo x | msl feedback add late -t "Rule one is unclear" >/dev/null
out="$(msl update late)"
has "and the update brings the published text" "$out" "no changes of yours on record to carry over"
has "it says how to see what the author changed" "$out" "What the author changed: msl diff late v2 v3"
has "and that feedback from before may be settled now" "$out" "1 open feedback entry on late predates this version"
has "into the folder" "$(cat "$HOME/.claude/skills/late/SKILL.md")" "Rule three."
# The author takes the user's change as it is: the update has nothing left to carry.
lbody "$HOME/.claude/skills/late" late "Rule three." "As a list."
msl keep late -m "list output" --why "reads better" >/dev/null
lbody "$ls/skills/late" late "Rule three." "As a list."; gc -C "$ls" commit -qam "list output, from a user"
out="$(msl update late)"
has "a published version that is exactly the user's applies at once" "$out" "now has every change of yours"
check "and the change is recorded as taken by the author" grep -q '^status: adopted$' "$HOME/.meta-skill-loop/skills/late/changes/c1.md"
has "update-all says what it did not look at" "$(msl update --no-fetch 2>&1 || true)" "not tracked here, so they were not checked"
# The same, with a change the user kept after copying it.
mkdir -p "$HOME/.claude/skills/late2"; lbody "$HOME/.claude/skills/late2" late2 "Rule one." "Plain."
mkdir -p "$ls/skills/late2"
git -C "$ls" checkout -q -b two-skills
lbody "$ls/skills/late2" late2 "Rule one." "Plain."; gc -C "$ls" add -A; gc -C "$ls" commit -qm "late2 one"
lbody "$ls/skills/late2" late2 "Rule two." "Plain."; gc -C "$ls" commit -qam "late2 two"
msl add late2 >/dev/null
lbody "$HOME/.claude/skills/late2" late2 "Rule one." "As a table."
msl keep late2 -m "table output" --why "easier to scan" >/dev/null
out="$(msl source late2 "$ls" --path skills/late2 --ref two-skills)"
has "a copy changed since is that text plus the user's changes" "$out" "plus your changes in 1 file(s)"
out="$(msl update late2)"
has "the update replays the change on the newer text" "$out" "late2 now runs upstream"
out="$(cat "$HOME/.claude/skills/late2/SKILL.md")"
has "the author's newer rule is there" "$out" "Rule two."
has "and so is the user's change" "$out" "As a table."
# A copy of the text published now, with a change of the user's: nothing newer to take.
mkdir -p "$HOME/.claude/skills/late4" "$ls/skills/late4"
lbody "$ls/skills/late4" late4 "Rule one." "Plain."; gc -C "$ls" add -A; gc -C "$ls" commit -qm "late4 one"
lbody "$HOME/.claude/skills/late4" late4 "Rule one." "Plain."
msl add late4 >/dev/null
lbody "$HOME/.claude/skills/late4" late4 "Rule one." "As a table."
msl keep late4 -m "table" --why "scan" >/dev/null
out="$(msl source late4 "$ls" --path skills/late4 --ref two-skills)"
lacks "the text published now is not taken for an earlier one" "$out" "published a newer version since"
has "so nothing is behind" "$(msl status late4 --json)" '"behind":false'

# No published text matches: both readings are offered, and dropping takes a yes.
mkdir -p "$HOME/.claude/skills/late3" "$ls/skills/late3"
lbody "$ls/skills/late3" late3 "Rule one." "Plain."; gc -C "$ls" add -A; gc -C "$ls" commit -qm "late3 one"
lbody "$HOME/.claude/skills/late3" late3 "Rule zero." "Plain."
msl add late3 >/dev/null
out="$(msl source late3 "$ls" --path skills/late3 --ref two-skills)"
has "a copy no published text matches says it cannot tell" "$out" "No earlier published version matches your copy"
check "running it as published is refused without a yes" fails msl update late3 --take-upstream
has "the refusal says what would go" "$(msl update late3 --take-upstream 2>&1 || true)" "edits in 1 file(s)"
has "with a yes it runs as published" "$(msl update late3 --take-upstream --yes)" "as published"

# An edit at review that takes a change of the user's out again is that change given up.
lbody "$ls/skills/late2" late2 "Rule three." "Plain."; gc -C "$ls" commit -qam "late2 three"
msl update late2 --review >/dev/null
wt="$HOME/.meta-skill-loop/skills/late2/merge"
lbody "$wt" late2 "Rule three." "Plain."
out="$(cd "$wt" && msl update late2 --apply 2>&1)" && rc=0 || rc=$?
check "apply run from inside the review folder ends well" test "$rc" = 0
lacks "with no complaint about the folder it stood in" "$out" "getcwd"
has "the change taken out at review is given up" "$out" "gave up c1"
check "and recorded so" grep -q '^status: undone$' "$HOME/.meta-skill-loop/skills/late2/changes/c1.md"
check "no stand-in change is made for it" test ! -f "$HOME/.meta-skill-loop/skills/late2/changes/c2.md"
lacks "it is no longer offered to the author" "$(msl share late2)" "table output"

# A skill edited by hand before it was first tracked: the first update finds that out.
if command -v node >/dev/null 2>&1; then
  ps="$HOME/presrc"
  mkdir -p "$ps/skills/pre" && git -C "$ps" init -q && git -C "$ps" config uploadpack.allowAnySHA1InWant true
  lbody "$ps/skills/pre" pre "Rule one." "Plain."; printf 'notes\n' > "$ps/skills/pre/README.md"
  gc -C "$ps" add -A; gc -C "$ps" commit -qm one
  pc="$(git -C "$ps" rev-parse HEAD)"
  plock2() { printf '{"version":3,"skills":{"pre":{"source":"acme/skills","sourceUrl":"%s","skillPath":"skills/pre/SKILL.md","skillFolderHash":"%s","commit":"%s"}}}' "$ps" "$1" "$2" > "$HOME/.agents/.skill-lock.json"; }
  cp "$HOME/.agents/.skill-lock.json" "$HOME/lock.kept"
  # Installed without its README (installers leave files out), then edited by hand.
  mkdir -p "$HOME/.agents/skills/pre"; lbody "$HOME/.agents/skills/pre" pre "Rule one." "Mine, by hand."
  plock2 p1p1p1p1p1p1 "$pc"
  msl add pre >/dev/null
  check "the commit a skill was installed from is recorded" grep -q "^source_commit: $pc$" "$HOME/.meta-skill-loop/skills/pre/skill.yaml"
  # The first update finds nothing new: the edit is found all the same, and stays.
  mkdir -p "$HOME/stub"; printf '#!/bin/sh\nexit 0\n' > "$HOME/stub/npx"; chmod +x "$HOME/stub/npx"
  out="$(PATH="$HOME/stub:$PATH" msl update pre)"
  has "an edit from before tracking is found at the first update" "$out" "had been edited before it was tracked here (1 file(s) differ"
  has "with nothing new published, the skill is up to date" "$out" "pre is up to date"
  has "and the edit shows as the user's change" "$(msl diff pre --upstream)" "+Mine, by hand."
  lbody "$ps/skills/pre" pre "Rule two." "Plain."; gc -C "$ps" commit -qam two
  lbody "$HOME/.agents/skills/pre" pre "Rule two." "Plain."   # the installer puts the new version there
  plock2 p2p2p2p2p2p2 "$(git -C "$ps" rev-parse HEAD)"
  out="$(msl update pre)"
  has "and is carried over like any change" "$out" "pre now runs upstream"
  out="$(cat "$HOME/.agents/skills/pre/SKILL.md")"
  has "the new version is there" "$out" "Rule two."
  has "with the hand edit" "$out" "Mine, by hand."
  check "a file the installer left out is not taken for a deletion" test ! -f "$HOME/.agents/skills/pre/README.md"
  cp "$HOME/lock.kept" "$HOME/.agents/.skill-lock.json"
fi

echo "where every entry stands"
# Several complaints, some fixed by changes, then an update the author's version
# takes one change in and collides with another: one place says where each stands.
ws="$HOME/wheresrc"
mkdir -p "$ws/skills/where" && git -C "$ws" init -q
wbody() { printf -- '---\nname: %s\ndescription: test skill %s\n---\n\n# %s\n\n## Order\n\n%s\n\n## Tone\n\n%s\n\n## Output\n\n%s\n' "$2" "$2" "$2" "$3" "$4" "$5" > "$1/SKILL.md"; }
wbody "$ws/skills/where" where "Any order." "Be blunt." "Plain."; gc -C "$ws" add -A; gc -C "$ws" commit -qm one
wd="$HOME/.claude/skills/where"
mkdir -p "$wd"; wbody "$wd" where "Any order." "Be blunt." "Plain."
msl add where >/dev/null; msl source where "$ws" --path skills/where >/dev/null
wfb() { echo "detail" | msl feedback add where -t "$1" | awk 'NR == 1 { print $1 }'; }
lacks "a skill without entries has no overview" "$(msl status where)" "Feedback on where"
w1="$(wfb "Nits bury the bug")"; w2="$(wfb "Too harsh")"; w3="$(wfb "Hard to scan")"; w4="$(wfb "Slow on big ones")"; w5="$(wfb "Wants emoji")"
wbody "$wd" where "Bugs first." "Be blunt." "Plain."; msl keep where -m "Bugs first" --why "nits buried it" --fixes "$w1" >/dev/null
wbody "$wd" where "Bugs first." "Be kind." "Plain."; msl keep where -m "Kinder" --why "too harsh" --fixes "$w2" >/dev/null
wbody "$wd" where "Bugs first." "Be kind." "A table."; msl keep where -m "Table" --why "hard to scan" --fixes "$w3" >/dev/null
msl feedback mark "$w5" declined >/dev/null
out="$(msl status where)"
has "status of one skill counts its entries" "$out" "Feedback on where: 5 logged. 3 fixed, 1 open, 1 declined."
has "a fixed entry names the change that fixed it" "$out" "$w1  Nits bury the bug: fixed by \"Bugs first\" (c1) in v"
has "an open one says since when" "$out" "$w4  Slow on big ones: open since $(date -u +%Y-%m-%d) (v"
has "a declined one is listed" "$out" "$w5  Wants emoji"
lacks "the table of all skills stays a table" "$(msl status)" "Feedback on where"
has "status --json counts them too" "$(msl status where --json)" '"open":1,"fixed":3,"declined":1'
wbody "$ws/skills/where" where "Bugs first." "Be formal and thorough." "Plain."; gc -C "$ws" commit -qam two
out="$(msl update where)"
has "a change that does not fit says what it fixed" "$out" "It fixed: \"Too harsh\" ($w2). Giving it up (--skip) opens that again."
msl update where --skip >/dev/null
out="$(msl update where --apply)"
has "giving it up names what is open again" "$out" "reopened $w2 (\"Too harsh\")"
has "and points at the whole picture" "$out" "What it fixed is open again (the whole picture: msl status where)."
has "what was open before may be settled by the new text" "$out" "1 other open feedback entry on where predates this version"
out="$(msl status where)"
has "the counts follow the update" "$out" "Feedback on where: 5 logged. 2 fixed, 2 open, 1 declined."
has "a reopened entry says which change is gone" "$out" "$w2  Too harsh: open again. \"Kinder\" (c2) fixed it; that change was given up when v6 took the author's new version"
has "a fix the author took stays fixed, and says so" "$out" "(c1) in v3; the author's version has it now"
has "a kept change still holds its fix" "$out" "$w3  Hard to scan: fixed by \"Table\" (c3) in v"
has "the change in full still names what it fixed" "$(msl changes where c2)" "# feedback it fixed: \"Too harsh\" ($w2)"
msl undo where >/dev/null
has "undoing the update fixes it again" "$(msl status where)" "Feedback on where: 5 logged. 3 fixed, 1 open, 1 declined."
msl undo where c2 >/dev/null
has "a change undone by hand says that instead" "$(msl status where)" "$w2  Too harsh: open again. \"Kinder\" (c2) fixed it; that change was undone in v8"
msl undo where >/dev/null
# A long record: every open entry, the latest fixes.
wids=""
for i in 1 2 3 4 5 6 7 8 9; do wids="$wids${wids:+,}$(wfb "Old complaint $i")"; done
echo "More." >> "$wd/SKILL.md"; msl keep where -m "More" --why "many asked" --fixes "$wids" >/dev/null
out="$(msl status where)"
has "a long list of fixes shows the latest" "$out" "Fixed: (the latest 10; all of them: msl feedback list where --all)"
lacks "and leaves the oldest out" "$out" "Nits bury the bug"
has "while every open entry is shown" "$out" "$w4  Slow on big ones"

echo "remove"
skill "$HOME/.agents/skills/tmp-skill" tmp-skill
orig="$(cat "$HOME/.agents/skills/tmp-skill/SKILL.md")"
msl add tmp-skill >/dev/null
msl remove tmp-skill >/dev/null
check "remove leaves the skill untouched" test "$(cat "$HOME/.agents/skills/tmp-skill/SKILL.md")" = "$orig"
has "remove archives the data" "$(ls "$HOME/.meta-skill-loop/archive")" "tmp-skill"
check "remove stops managing it" fails msl status tmp-skill
check "remove keeps the conversation copies" test -n "$(copied cur-id.jsonl)"
has "adding it again says an earlier record is archived" "$(msl add tmp-skill)" "an earlier record of tmp-skill is archived in"
has "remove says how to delete instead" "$(msl remove tmp-skill)" "msl remove tmp-skill --forget"
# An archived record put back by hand goes on where it stopped.
arch="$(find "$HOME/.meta-skill-loop/archive" -maxdepth 1 -name 'tmp-skill-*' | LC_ALL=C sort | sed -n 1p)"
mv "$arch" "$HOME/.meta-skill-loop/skills/tmp-skill"
has "an archived record moved back is tracked again" "$(version_of tmp-skill)" "v1"
msl remove tmp-skill >/dev/null
# Forgetting deletes the record, earlier archives of it, and conversation copies only it used.
skill "$HOME/.agents/skills/gone-skill" gone-skill
msl add gone-skill >/dev/null
printf '{"type":"user"}\n' > "$HOME/conv-gone.jsonl"; printf '{"type":"user"}\n' > "$HOME/conv-both.jsonl"
echo x | msl feedback add gone-skill -t "Only here" --session "$HOME/conv-gone.jsonl" >/dev/null
echo x | msl feedback add gone-skill -t "Here too" --session "$HOME/conv-both.jsonl" >/dev/null
echo x | msl feedback add grill-me -t "And here" --session "$HOME/conv-both.jsonl" >/dev/null
check "one skill at a time" fails msl remove gone-skill grill-me --forget --yes
out="$(msl remove gone-skill --forget || true)"
has "forget first says what would go" "$out" "2 feedback entr"
has "and deletes nothing until told to" "$out" "Nothing was deleted."
check "the record is still there" test -d "$HOME/.meta-skill-loop/skills/gone-skill"
# With no archive around: a copy another skill uses must still stay.
mv "$HOME/.meta-skill-loop/archive" "$HOME/archive.aside"
out="$(msl remove gone-skill --forget --yes)"
mv "$HOME/archive.aside" "$HOME/.meta-skill-loop/archive"
has "forget deletes the record" "$out" "forgot gone-skill"
has "and says how many conversation copies went" "$out" "with 1 conversation copy only they pointed to"
check "the record is gone" test ! -d "$HOME/.meta-skill-loop/skills/gone-skill"
check "a copy only it used is gone" test -z "$(copied conv-gone.jsonl)"
check "a copy another skill's entry uses stays" test -n "$(copied conv-both.jsonl)"
check "the skill itself is untouched" test -f "$HOME/.agents/skills/gone-skill/SKILL.md"
msl remove tmp-skill --forget --yes >/dev/null
check "forget also deletes what was archived under that name" test -z "$(find "$HOME/.meta-skill-loop/archive" -maxdepth 1 -name 'tmp-skill-*')"
check "forgetting something unknown is an error" fails msl remove never-was --forget --yes

echo "launcher follows the installed skill"
hub="$HOME/.agents/skills/meta-skill-loop/scripts/msl"
sed 's/^MSL_VERSION="[^"]*"/MSL_VERSION="9.9.9"/' "$hub" > "$HOME/x" && mv "$HOME/x" "$hub"
has "updating the skill updates msl (no stale copy)" "$(msl version)" "9.9.9"
rm -rf "$HOME/.agents/skills/meta-skill-loop"
has "launcher falls back to another installed copy" "$(msl version)" "0."
check "launcher now points at that copy" grep -q '.claude/skills/meta-skill-loop" "' "$HOME/.meta-skill-loop/bin/msl"
rm -rf "$HOME/.claude/skills/meta-skill-loop"
has "launcher explains how to reinstall" "$(msl status 2>&1 || true)" "npx skills@latest add SoulEvill/meta-skill-loop --skill meta-skill-loop"

printf '\n%s passed, %s failed\n' "$pass" "$fail"
[ "$fail" = 0 ]
