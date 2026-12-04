#!/bin/sh
# AgentDeck hook bridge for Claude Code.
# Forwards the hook's stdin JSON to the AgentDeck app and prints the app's reply.
# FAILS OPEN: if the app is not running or anything goes wrong, prints nothing and exits 0,
# so Claude Code behaves exactly as if this hook did not exist.

DIR="$HOME/.agentdeck"
PORT=$(cat "$DIR/port" 2>/dev/null || echo 47823)
TOKEN=$(cat "$DIR/token" 2>/dev/null) || exit 0
[ -n "$TOKEN" ] || exit 0

# Find the claude process (first ancestor whose command mentions "claude") for liveness + tty.
pid=$PPID
claude_pid=$PPID
i=0
while [ "$pid" -gt 1 ] 2>/dev/null && [ $i -lt 6 ]; do
  cmd=$(ps -o comm= -p "$pid" 2>/dev/null)
  case "$cmd" in *claude*) claude_pid=$pid; break ;; esac
  pid=$(ps -o ppid= -p "$pid" 2>/dev/null | tr -d ' ')
  i=$((i + 1))
done
tty=$(ps -o tty= -p "$claude_pid" 2>/dev/null | tr -d ' ')

resp=$(curl -s --fail --max-time 590 --connect-timeout 1 \
  -H "Content-Type: application/json" -H "Expect:" \
  -H "X-AgentDeck-Token: $TOKEN" \
  -H "X-Claude-Pid: $claude_pid" \
  -H "X-Tty: $tty" \
  -H "X-Term-Program: ${TERM_PROGRAM:-}" \
  -H "X-Bundle-Id: ${__CFBundleIdentifier:-}" \
  -H "X-Iterm-Session: ${ITERM_SESSION_ID:-}" \
  --data-binary @- "http://127.0.0.1:$PORT/hook" 2>/dev/null) || exit 0

[ -n "$resp" ] && printf '%s' "$resp"
exit 0
