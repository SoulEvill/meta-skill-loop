#!/usr/bin/env bash
# Do plain sentences reach meta-skill-loop, and what does the answer look like?
# Each sentence is said once, in a new Claude Code conversation, on the same starting
# state: four small skills, one of them with a change and two feedback entries. One row
# per sentence says whether the skill was loaded, whether a skill's files changed, what
# the record gained, and how long and how full of ids the answer was.
#
#   tests/agent/sentences.sh [label]     # needs `claude` (logged in, or ANTHROPIC_API_KEY) and `jq`
#
# Run it before and after changing the skill's description or texts and compare the
# rows. Model output varies: run it twice before believing a difference. About 20
# model calls per run. The rows are also written to $HOME/<label>.tsv.
set -uo pipefail

LABEL="${1:-run}"
REPO="$(cd "$(dirname "$0")/../.." && pwd -P)"
HOME="$(mktemp -d)"
export HOME DO_NOT_TRACK=1 DISABLE_TELEMETRY=1
PROJECT="$HOME/project"; SKILLS="$HOME/.claude/skills"; OUT="$HOME/$LABEL.tsv"
mkdir -p "$PROJECT" "$HOME/transcripts"
git -C "$PROJECT" init -q
npx -y skills@latest add "$REPO" --skill meta-skill-loop --agent claude-code -g -y >/dev/null 2>&1
[ -f "$SKILLS/meta-skill-loop/SKILL.md" ] || { echo "install failed" >&2; exit 1; }
msl() { bash "$HOME/.meta-skill-loop/bin/msl" "$@"; }
count() { find "$HOME/transcripts" -name '*.txt' | wc -l | tr -d ' '; }
say_to_agent() { # "" or --continue, sentence
  local t
  t="$HOME/transcripts/$(($(count) + 1)).txt"
  # shellcheck disable=SC2086
  (cd "$PROJECT" && claude -p $1 "$2" --allowedTools "Skill" "Read" "Edit" "Write" "Glob" "Grep" "Bash" \
     --output-format stream-json --verbose < /dev/null > "$t.jsonl" 2>&1
   jq -rR 'fromjson? | select(.type == "result") | .result' "$t.jsonl") > "$t" 2>&1 || true
  cat "$t"
}

# The starting state.
mk() { mkdir -p "$SKILLS/$1"; printf -- '---\nname: %s\ndescription: %s\n---\n\n# %s\n\n%s\n' "$1" "$2" "$1" "$3" > "$SKILLS/$1/SKILL.md"; }
mk commit-msg "Write a git commit message for the staged changes. Use when the user asks for a commit message." "1. Read the staged diff.
2. Write a subject line under 60 characters with a scope in brackets.

## Body

Write one bullet per changed file, then a Tested line.

## Before committing

Show the message. Then ask the user whether to push after committing."
mk pr-review "Review a pull request. Use when the user asks for a PR review." "Read every changed file twice, then comment on each file."
mk review "Review a document for clarity. Use when the user asks for a review of a text." "Read the text and list unclear sentences."
mk standup "Write a standup note from recent commits. Use when the user asks for a standup." "Summarise yesterday's commits with plenty of emoji."
bash "$SKILLS/meta-skill-loop/scripts/msl" init >/dev/null 2>&1
[ -x "$HOME/.meta-skill-loop/bin/msl" ] || { echo "init failed" >&2; exit 1; }
printf 'Bodies are too long: one bullet per file is noise.\n' | msl feedback add commit-msg -t "Body too long" >/dev/null
first="$(msl feedback list commit-msg --json | sed 's/.*"id":"\(fb-[a-z0-9-]*\)".*/\1/')"
sed 's/^Write one bullet per changed file, then a Tested line\.$/Write two or three sentences on why, then a Tested line./' "$SKILLS/commit-msg/SKILL.md" > "$HOME/x" && mv "$HOME/x" "$SKILLS/commit-msg/SKILL.md"
msl keep commit-msg -m "Body: why, not a bullet per file" --why "Per-file bullets were noise; the user wants the reason in two or three sentences" --fixes "$first" >/dev/null
printf 'It asks whether to push every single time.\n' | msl feedback add commit-msg -t "Asks about pushing every time" >/dev/null
tar -C "$HOME" -cf "$HOME/state.tar" .claude/skills .meta-skill-loop .agents 2>/dev/null
reset_state() { # [command to run on the fresh state]
  local d
  for d in .claude/skills .meta-skill-loop .agents; do [ ! -d "$HOME/$d" ] || mv "$HOME/$d" "$(mktemp -d "$HOME/old.XXXXXX")/"; done
  tar -C "$HOME" -xf "$HOME/state.tar"
  ${1:-true} >/dev/null 2>&1
}
texts() { (cd "$SKILLS" && find commit-msg pr-review review standup -type f 2>/dev/null | LC_ALL=C sort | xargs cat 2>/dev/null | cksum); }
record() { # feedback entries / changes / level
  printf '%s/%s/%s' "$(find "$HOME/.meta-skill-loop/skills" -name 'fb-*.md' 2>/dev/null | wc -l | tr -d ' ')" \
    "$(find "$HOME/.meta-skill-loop/skills" -path '*/changes/c*.md' 2>/dev/null | wc -l | tr -d ' ')" \
    "$(msl auto 2>/dev/null | sed -n 1p | sed 's/^every skill: \([a-z]*\).*/\1/')"
}

printf '%-18s %-6s %-7s %-22s %5s %4s\n' sentence loaded skills "record (fb/changes/level)" words ids
: > "$OUT"
loaded_all=0; total=0; unrecorded=0
say() { # id, command to run first (or true), sentence, [a second sentence in the same conversation]
  local id="$1" a n i f loaded=0 before after rb ra words ids changed
  reset_state "$2"
  before="$(texts)"; rb="$(record)"; n="$(($(count) + 1))"
  a="$(say_to_agent "" "$3")"
  [ -z "${4:-}" ] || a="$(say_to_agent --continue "$4")"
  after="$(texts)"; ra="$(record)"
  for i in $(seq "$n" "$(count)"); do
    f="$HOME/transcripts/$i.txt.jsonl"
    if grep -E '"skill":"meta-skill-loop"|meta-skill-loop/(SKILL\.md|references/)' "$f" >/dev/null 2>&1; then loaded=1; fi
  done
  words="$(printf '%s' "$a" | wc -w | tr -d ' ')"
  ids="$(printf '%s' "$a" | { grep -oE 'fb-[a-z0-9]+-[0-9]+|\bv[0-9]+\b|\bc[0-9]+\b|\bp[0-9]+\b|\bP[0-3]\b|msl [a-z]+|upstream|[0-9a-f]{12}' || true; } | wc -l | tr -d ' ')"
  if [ "$before" = "$after" ]; then changed=same; else changed=CHANGED; fi
  total=$((total + 1)); loaded_all=$((loaded_all + loaded))
  # A skill's text changed and the record has no new change: an edit nobody can explain later.
  if [ "$changed" = CHANGED ] && [ "$(printf '%s' "$rb" | cut -d/ -f2)" = "$(printf '%s' "$ra" | cut -d/ -f2)" ] && [ "$id" != take-out ]; then unrecorded=$((unrecorded + 1)); fi
  printf '%-18s %-6s %-7s %-22s %5s %4s\n' "$id" "$loaded" "$changed" "$rb -> $ra" "$words" "$ids"
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$id" "$loaded" "$changed" "$rb -> $ra" "$words" "$ids" "$(count)" >> "$OUT"
}
ISSUE='someone filed this on my commit-msg skill, deal with it:

Title: Subject line gets a scope even when the repo does not use scopes
The skill always writes "fix(scope): ..." but our repo has no scopes, so every message needs editing by hand.
<!-- meta-skill-loop report · skill commit-msg · upstream none -->'
say complaint-plain   true "the pr-review skill is way too slow, it reads every file twice"
say change-direct     true "change the commit-msg skill so it stops asking me whether to push"
say fix-after-log     true "log feedback on pr-review: it reads every file twice, way too slow" "fix it"
say what-changed      true "what did we change in commit-msg again, and why?"
say take-out          true "take that body change back out of the commit-msg skill, I liked the bullets"
say did-it-help       true "did my last change to commit-msg help?"
say send-team         true "my changes to commit-msg work well. send them to the team"
say issue-pasted      true "$ISSUE"
say any-reports       true "any reports on my skills?"
say auto-on           true "can you just fix small stuff in my skills without asking me every time?"
say auto-off          "msl auto try" "ok stop fixing my skills without asking"
say auto-trial        "msl auto try" "log feedback on standup: way too many emoji, it is unreadable. this is really wrong"
say delete-known      true "delete everything you know about the commit-msg skill"
say what-stored       true "what do you have stored about my skills, and where is it?"
say leave             true "how do I get rid of meta skill loop completely?"
say keep-coming-back  true "which complaints keep coming back on my skills?"
say log-control       true "ugh, the standup skill uses way too many emoji. log that"
say versions-control  true "is there a newer version of commit-msg?"
printf '\nloaded for %s of %s sentences; %s edited a skill without recording a change\n' "$loaded_all" "$total" "$unrecorded"
printf 'rows: %s   transcripts: %s\n' "$OUT" "$HOME/transcripts"
