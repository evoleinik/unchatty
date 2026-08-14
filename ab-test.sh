#!/usr/bin/env bash
# A/B your CLAUDE.md communication rules.
#
# Runs each question twice in a headless Claude Code session: once with your
# COMMUNICATION block in place, once with it stripped out. Then scores both.
#
#   export ANTHROPIC_API_KEY=sk-ant-...
#   ./ab-test.sh "Why does X work this way?" "How does Y get built?"
#
# Your CLAUDE.md is backed up first and restored at the end, including on Ctrl-C.
set -u

CLAUDE_MD="${CLAUDE_MD:-./CLAUDE.md}"
# First line of your block, and the last thing in it. Used to cut it out for the control run.
START="${START:-COMMUNICATION — HARD LIMITS}"
END="${END:-confirm the priority in ONE line before deep work.}"
OUT=$(mktemp -d)

[ -f "$CLAUDE_MD" ] || { echo "no $CLAUDE_MD - set CLAUDE_MD=path"; exit 1; }
[ $# -ge 1 ] || { echo "usage: $0 \"question\" [\"question\" ...]"; exit 1; }
grep -qF "$START" "$CLAUDE_MD" || { echo "'$START' not found in $CLAUDE_MD"; exit 1; }

cp "$CLAUDE_MD" "$OUT/backup.md"
restore() { cp "$OUT/backup.md" "$CLAUDE_MD"; }
trap restore EXIT INT TERM

ask() {
  # If you run this from inside an agent session, these 4 vars must go or the
  # nested claude 401s: the host manages auth out of band and the child can't reach it.
  env -u CLAUDE_CODE_PROVIDER_MANAGED_BY_HOST -u CLAUDE_CODE_SDK_HAS_OAUTH_REFRESH \
      -u CLAUDECODE -u CLAUDE_CODE_ENTRYPOINT \
      claude -p "$1" --dangerously-skip-permissions < /dev/null 2>/dev/null
}

i=0
for q in "$@"; do
  i=$((i+1))
  echo ">>> [$i] treatment: $q"
  ask "$q" > "$OUT/t$i.txt"
done

START="$START" END="$END" CLAUDE_MD="$CLAUDE_MD" python3 - <<'PY'
import os, re, pathlib
p = pathlib.Path(os.environ["CLAUDE_MD"])
s = p.read_text()
pat = re.escape(os.environ["START"]) + r".*?" + re.escape(os.environ["END"]) + r"\n"
s2, n = re.subn(pat, "", s, flags=re.S)
assert n == 1, f"expected to cut 1 block, cut {n} - check START/END"
p.write_text(s2)
print("control: communication block removed")
PY

i=0
for q in "$@"; do
  i=$((i+1))
  echo ">>> [$i] control: $q"
  ask "$q" > "$OUT/c$i.txt"
done

restore; trap - EXIT
grep -qF "$START" "$CLAUDE_MD" && echo "restored ok" || echo "RESTORE FAILED - copy $OUT/backup.md back"

echo
echo "=== scores (c = control, t = with rules) ==="
python3 "$(dirname "$0")/score.py" "$OUT"/c*.txt "$OUT"/t*.txt
echo
echo "raw replies: $OUT"
