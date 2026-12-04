# AgentDeck — design

## Intent
A native macOS widget that shows every running Claude Code session at a glance, so the user
can supervise several agents without hunting through VS Code / terminal tabs.

## Goals
1. Floating corner widget listing all live Claude Code sessions: avatar, title, current activity,
   task progress (`3/5 Drafting`) with a bar.
2. Click a session → detail: task checklist (done / in progress / pending), recent tool steps,
   last terminal command.
3. Answer permission prompts (Allow / Deny / hand back to terminal) and AskUserQuestion
   prompts (pick an option / hand back) from the widget.
4. Jump to the session's window (VS Code / Cursor window by folder, Terminal/iTerm tab by tty),
   or dismiss a session.

## Non-goals / anti-goals
- Never break Claude Code: if the app is not running, hooks are a no-op (fail open).
- Never auto-deny. Timeouts and "hand back" return *no decision* so the normal prompt appears.
- The app does not silently edit `~/.claude/settings.json`; the user clicks "Install hooks",
  which backs the file up and merges.

## Approach (chosen)
Claude Code command hooks → `~/.agentdeck/hook.sh` → `curl` POST to `127.0.0.1:47823`
(token-authenticated) → app. Non-blocking events get an immediate empty reply. Blocking
events (`PermissionRequest`, `PreToolUse` for `AskUserQuestion`) are held open until the user
decides, then the app replies with the documented decision JSON.

Rejected: tailing transcript JSONL files (read-only — cannot answer permissions);
a VS Code extension (doesn't cover terminal sessions).

## Known limits
- Jumping focuses the VS Code window for the folder, not the exact integrated-terminal tab.
- While the widget holds a prompt, the terminal shows nothing until the user answers or hands
  back (auto hand-back after a configurable timeout, default 2 min).
- Task tool input schemas aren't published; parsing is defensive (TaskCreated/TaskCompleted
  hook events + TaskUpdate/TodoWrite tool input).
