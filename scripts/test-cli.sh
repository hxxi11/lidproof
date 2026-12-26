#!/bin/sh
# Tests for scripts/lidproof. Needs only a POSIX shell.
cd "$(dirname "$0")" || exit 1
LIDPROOF_HOME=$(mktemp -d) || exit 1
export LIDPROOF_HOME
b="$LIDPROOF_HOME/busy"; fails=0
check() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fails=$((fails + 1)); fi; }
hook() { printf '%s' "$1" | ./lidproof hook; }

out=$(hook '{"session_id":"abc-1","hook_event_name":"UserPromptSubmit","prompt":"say \"session_id\":\"evil\""}')
check "prompt marks busy" '[ -f "$b/claude-abc-1" ]'
check "hook prints nothing" '[ -z "$out" ]'
check "only the real session is marked" '[ "$(ls "$b" | wc -l)" -eq 1 ]'
hook '{"session_id": "abc-1", "background_tasks": [{"id":"x"}], "hook_event_name": "Stop"}'
check "stop with background work stays busy" '[ -f "$b/claude-abc-1" ]'
hook '{"session_id":"abc-1","hook_event_name":"Stop","background_tasks":[]}'
check "stop clears" '[ ! -f "$b/claude-abc-1" ]'
hook '{"session_id":"../../x","hook_event_name":"PreToolUse"}'
check "path characters are stripped" '[ -f "$b/claude-x" ]'
hook '{
  "session_id": "x",
  "hook_event_name": "SessionEnd"
}'
check "session end clears" '[ ! -f "$b/claude-x" ]'
hook 'garbage'; rc=$?
check "garbage is ignored" '[ $rc -eq 0 ]'
./lidproof run sh -c 'ls "$LIDPROOF_HOME/busy" | grep -q "^run-" && exit 7'; rc=$?
check "run marks busy and passes on the exit code" '[ $rc -eq 7 ]'
check "run cleans up" '[ -z "$(ls "$b")" ]'
./lidproof busy job; check "busy" '[ -f "$b/job" ]'
./lidproof idle job; check "idle" '[ ! -f "$b/job" ]'
[ "$fails" -eq 0 ]
