# AgentDeck

A floating macOS widget that watches every running Claude Code session.

- **See them all.** Each session gets a little robot, its current step, and task progress (`2/4 Animations`).
- **Drill in.** Click a session to see its task checklist, recent steps, and last terminal command.
- **Answer from the widget.** Allow / Deny permission prompts and pick answers to Claude's questions without switching windows. "In terminal" hands the prompt back to Claude Code's own UI.
- **Jump or dismiss.** ↗ focuses the session's VS Code / Cursor window (by folder) or its exact Terminal / iTerm2 tab (by tty). ✕ hides it until you prompt that session again.

## Install

```sh
./scripts/build.sh          # builds dist/AgentDeck.app (needs Xcode + xcodegen)
open dist/AgentDeck.app
```

Then click **Install hooks** in the widget (or the menu bar icon → *Install Claude Code hooks…*).
This merges AgentDeck's entries into `~/.claude/settings.json` after saving a backup
next to it (`settings.json.agentdeck-backup-…`). Your other settings and hooks are kept;
the file is re-written with sorted keys. *Remove Claude Code hooks…* takes them out again.

Sessions started (or resumed) after installing show up automatically.

## Settings

Menu bar icon → **Settings…** (⌘,). Changes apply to the panel immediately.

- **Appearance:** Dark / Light / Match system theme, accent color (presets or any custom color), panel opacity (with background blur), panel width, robot avatars on or off, robot animation, plus a live preview.
- **Alerts:** sound on or off, which sound, and whether the panel comes forward when an agent needs you.
- **Behavior:** hand-back timeout, show on all Spaces and full-screen apps, launch at login.
- **Claude Code:** hook status, with Install / Remove.
- **Reset to Defaults.**

## How it works

Claude Code hooks run `~/.agentdeck/agentdeck-hook.sh`, which POSTs the event JSON to the app on
`127.0.0.1:47823` with a per-machine token (`~/.agentdeck/token`). Permission requests and
`AskUserQuestion` calls are held open until you answer in the widget; the app then replies with
Claude Code's documented decision JSON.

**Safety**

- If AgentDeck isn't running, the hook prints nothing and exits 0. Claude Code behaves as if it weren't there. Each hook adds about 25 ms.
- The widget never auto-denies. An unanswered prompt is handed back to the terminal after 2 minutes (configurable in the menu bar), and quitting the app releases every held prompt.
- While a prompt is held in the widget, the terminal shows nothing for it until you answer or hand it back.

## Limits

- Jumping to VS Code focuses the window for the session's folder, not a specific integrated-terminal tab.
- Answering Claude's questions from the widget follows Claude Code's documented hook format, and the Allow reply was verified against a real Claude Code session. The question path has not yet been confirmed in a live interactive session, because headless mode doesn't offer that tool. If it misbehaves, use "Answer in terminal".
- Multi-select question answers are sent as comma-separated labels. This format is undocumented.
- One prompt per session at a time. If a session raises a second permission request while one is open (parallel tool calls or subagents), the first is handed back to the terminal.
- Install refuses to touch a `settings.json` that isn't valid JSON.
- Task progress comes from Claude Code's task tools (`TaskCreate`/`TaskUpdate`, or `TodoWrite`). Sessions that don't make tasks show their status instead.

## Development

```sh
xcodegen generate
xcodebuild -project AgentDeck.xcodeproj -scheme AgentDeck -derivedDataPath build test
# Render the panel to PNGs for visual review:
TEST_RUNNER_SNAPSHOT_DIR=/tmp/shots xcodebuild ... test
```

## License

MIT. See [LICENSE](LICENSE).
