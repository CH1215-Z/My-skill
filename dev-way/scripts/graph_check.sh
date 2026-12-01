#!/bin/sh
# graph_check.sh — Claude Code PreToolUse hook (Bash): a commit that changes several source files must carry its impact check.
#
# Rule 8 (the same remark twice -> a check, not more rule text): "check the impact with the code graph before a multi-file
# change" was written down and still skipped. This hook stops `git commit` when
#   - the repository has a code graph (graphify-out/graph.json), and
#   - 3 or more source files (not tests) are changed or new, and
#   - no added line in the change says "영향 범위:" / "Impact:" (the changelog line: graphify affected ... -> N places, M tests).
# Exit 2 = blocked; the message tells Claude what to do. Anything else (not a commit, no graph, small change, no git) passes.
# Escape for a commit where the graph cannot say anything (generated files, a rename): put "영향 범위: 해당 없음 (<why>)".
# Installed by setup_tools.sh into ~/.claude/settings.json (hooks.PreToolUse, matcher Bash).
IN=$(cat)
CMD=$(printf '%s' "$IN" | python3 -c 'import sys,json
try: print(json.load(sys.stdin).get("tool_input",{}).get("command",""))
except Exception: pass' 2>/dev/null)
case "$CMD" in *"git commit"*) ;; *) exit 0 ;; esac
# the record line written by this same command (a changelog appended and committed in one go) counts too
case "$CMD" in *"영향 범위:"*|*"Impact:"*) exit 0 ;; esac
# the repository: the first "cd <dir>" of the command, else the current directory
DIR=$(printf '%s' "$CMD" | sed -n 's/^[[:space:]]*cd[[:space:]]\{1,\}\([^&;|]*\).*/\1/p' | head -n1 | sed 's/[[:space:]]*$//; s/^"//; s/"$//')
[ -n "$DIR" ] && [ -d "$DIR" ] || DIR=$PWD
ROOT=$(git -C "$DIR" rev-parse --show-toplevel 2>/dev/null) || exit 0
G=$ROOT/graphify-out/graph.json
[ -f "$G" ] || G=$(dirname "$ROOT")/graphify-out/graph.json   # a graph one level up (a repository inside the workspace)
[ -f "$G" ] || exit 0
SRC='\.(cs|axaml|xaml|cpp|cc|c|h|hpp|rs|py|sh|ps1|ts|tsx|js|jsx|go|java|kt|swift)$'
N=$( { git -C "$ROOT" diff --name-only HEAD 2>/dev/null; git -C "$ROOT" ls-files --others --exclude-standard 2>/dev/null; } |
     grep -E "$SRC" | grep -v -i -E '(^|/)(tests?|spec|__tests__)/|Tests?\.[a-z]+$|_test\.[a-z]+$' | sort -u | wc -l)
[ "$N" -ge 3 ] || exit 0
if { git -C "$ROOT" diff HEAD 2>/dev/null; git -C "$ROOT" ls-files --others --exclude-standard -z 2>/dev/null | xargs -0 -r cat 2>/dev/null | sed 's/^/+/'; } |
   grep -q -E '^\+.*(영향 범위:|Impact:)'; then exit 0; fi
cat >&2 <<EOF
커밋 멈춤 (dev-way graph_check): 소스 파일 $N개가 바뀌었는데 영향 범위 확인 기록이 없습니다.
1. 바꾼 함수마다: graphify update . (그래프가 오래됐으면) → graphify affected "<함수>" --depth 2, 호출처는 grep으로 한 번 더
2. 변경 기록(CHANGELOG 등) 이 항목에 한 줄: "영향 범위: graphify affected <함수> → 코드 N곳, 시험 M개 (돌린 시험 …)"
   그래프로 볼 것이 없는 변경이면: "영향 범위: 해당 없음 (<이유>)"
그 뒤 같은 커밋 명령을 다시 실행하세요.
EOF
exit 2
