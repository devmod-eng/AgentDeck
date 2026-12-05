<p align="center">
  <img src="docs/images/panel-list.png" width="380" alt="AgentDeck panel showing four Claude Code sessions: one running tests with task progress, one waiting for a permission, one asking a question, and one idle">
</p>

<h1 align="center">AgentDeck</h1>

<p align="center">
  A small floating panel for macOS that shows every Claude Code session you have running.<br>
  See what each agent is doing, approve its requests, and answer its questions without leaving the window you're in.
</p>

<p align="center">
  <img alt="macOS 14+" src="https://img.shields.io/badge/macOS-14%2B-black?logo=apple">
  <img alt="Swift 6" src="https://img.shields.io/badge/Swift-6-orange?logo=swift&logoColor=white">
  <img alt="MIT License" src="https://img.shields.io/badge/license-MIT-blue">
</p>

---

## Why

When several Claude Code agents run at once, across terminal tabs, VS Code windows, and Cursor, it's easy to lose track. One agent waits on a permission prompt you can't see, another has finished, and a third is asking you a question in a tab you closed an hour ago.

AgentDeck sits in the corner of your screen and keeps all of them in one place.

## Features

- **Every session at a glance.** Each session gets its own little robot, its current step, and its task progress (`2/4 Write tests`) with a progress bar.
- **Approve from the panel.** Permission requests appear right in the session's card: **Allow**, **Deny**, or **In terminal** to hand the prompt back to Claude Code.
- **Answer questions.** When Claude asks you to choose between options, pick an answer in the panel and press **Send**.
- **Drill into a session.** Click a card to see its task checklist, recent steps, and the last terminal command it ran.
- **Jump to it.** ↗ brings forward the right Terminal or iTerm2 tab, or the VS Code / Cursor / Windsurf window for that project.
- **Get nudged.** A sound and a "2 waiting" badge tell you when an agent needs you, and the robot's antenna blinks.
- **Make it yours.** Dark, light, or match-system theme, any accent color, panel opacity with background blur, panel width, and more.

## Screenshots

<table>
  <tr>
    <td align="center" width="50%">
      <img src="docs/images/panel-detail.png" alt="Session detail with task checklist, recent steps and last terminal command"><br>
      <sub><b>Session detail:</b> tasks, recent steps, last command</sub>
    </td>
    <td align="center" width="50%">
      <img src="docs/images/panel-light.png" alt="The panel in light theme with a purple accent color"><br>
      <sub><b>Light theme</b> with a custom accent color</sub>
    </td>
  </tr>
  <tr>
    <td align="center">
      <img src="docs/images/settings.png" alt="Settings window with appearance, alerts, behavior and Claude Code sections"><br>
      <sub><b>Settings</b> (⌘,) with a live preview</sub>
    </td>
    <td align="center" valign="top">
      <img src="docs/images/panel-empty.png" alt="First run screen offering to install Claude Code hooks"><br>
      <sub><b>First run:</b> one click connects Claude Code</sub>
    </td>
  </tr>
</table>

## Installation

### Requirements

- macOS 14 Sonoma or later
- Xcode 16 or later (to build)
- [Claude Code](https://docs.claude.com/en/docs/claude-code) installed

### 1. Get the app

**Download:** grab `AgentDeck-<version>.dmg` from the [latest release](https://github.com/devmod-eng/AgentDeck/releases/latest), open it, and drag **AgentDeck** into **Applications**.

The app isn't notarized by Apple yet, so the first launch is blocked. Right-click AgentDeck in Applications → **Open** → **Open**, or run:

```sh
xattr -dr com.apple.quarantine /Applications/AgentDeck.app
```

**Or build it yourself:**

```sh
git clone https://github.com/devmod-eng/AgentDeck.git AgentDeck
cd AgentDeck
./scripts/build.sh
```

This creates `dist/AgentDeck.app`. Drag it into `/Applications` (recommended), or run it in place:

```sh
open dist/AgentDeck.app
```

You can also open `AgentDeck.xcodeproj` in Xcode and press **Run**.

> AgentDeck lives in the menu bar and has no Dock icon. Look for the AgentDeck icon at the top right of your screen.

### 2. Connect Claude Code

The first time you open AgentDeck, the panel shows **Connect Claude Code**. Click **Install hooks**. You can also do this from the menu bar icon → **Install Claude Code hooks…**.

This adds AgentDeck's entries to `~/.claude/settings.json`:

- A backup of the file is saved next to it first (`settings.json.agentdeck-backup-…`).
- Your existing settings and hooks are kept.
- If the file isn't valid JSON, AgentDeck refuses to touch it and tells you.

### 3. Start a session

Start (or resume) any Claude Code session, in a terminal, VS Code, or Cursor. It appears in the panel within a moment. Sessions that were already running before you installed the hooks show up the next time you send them a prompt.

### 4. Optional

Open **Settings…** (⌘,) from the menu bar icon and turn on **Launch AgentDeck at login**.

The first time you use ↗ on a Terminal or iTerm2 session, macOS asks for permission to control that app. Allow it so AgentDeck can switch to the right tab.

### Uninstalling

Menu bar icon → **Uninstall AgentDeck…** (also in **Settings**, at the bottom). It removes the Claude Code hooks (backing up `~/.claude/settings.json` first), the login item, `~/.agentdeck` and your AgentDeck settings, then moves the app to the Trash and quits.

Can't find the menu bar icon? On a crowded menu bar it can be hidden behind the notch. Run this in Terminal instead. It does the same thing and also quits AgentDeck if it's running:

```sh
/Applications/AgentDeck.app/Contents/MacOS/AgentDeck --uninstall
```

> Don't just drag the app to the Trash. That leaves the hooks in `~/.claude/settings.json`, and Claude Code keeps calling them.

## Using AgentDeck

| Action | How |
| --- | --- |
| Show / hide the panel | Menu bar icon → **Show/Hide** (⌘D), or ✕ on the panel |
| Collapse to just the header | ⌃ button in the panel header |
| See a session's details | Click its card; ‹ goes back |
| Approve or deny a request | **Allow** / **Deny** in the card |
| Answer in Claude Code instead | **In terminal** / **Answer in terminal** |
| Go to the session's window | ↗ on the card |
| Hide a finished session | ✕ on the card (it comes back if you prompt it again) |
| Mute alerts | Speaker button in the panel header |

## Settings

Menu bar icon → **Settings…** (⌘,). Changes apply to the panel right away.

- **Appearance:** theme (Dark / Light / Match system), accent color (presets or any custom color), panel opacity, panel width, robot avatars, robot animation.
- **Alerts:** sound on or off, which sound, and whether the panel comes forward when an agent needs you.
- **Behavior:** how long to wait before handing an unanswered prompt back to the terminal, show on all Spaces and over full-screen apps, launch at login.
- **Claude Code:** hook status, with Install / Remove.
- **Reset to Defaults.**

## How it works

```
Claude Code ──hook──▶ ~/.agentdeck/agentdeck-hook.sh ──HTTP (localhost)──▶ AgentDeck
            ◀──────────────── decision (Allow / Deny / answer) ◀──────────────┘
```

Claude Code runs a small hook script on each event: session start, prompts, tool use, permission requests, task updates, and stop. The script sends the event to AgentDeck at `127.0.0.1:47823`, together with a random per-machine token stored in `~/.agentdeck/token`.

For most events AgentDeck replies immediately. Permission requests and questions are held open until you answer in the panel. AgentDeck then replies with Claude Code's documented decision format.

### Safety

- **AgentDeck never gets in Claude Code's way.** If the app isn't running, the hook exits silently and Claude Code behaves as if it weren't there. Each hook call adds about 25 ms.
- **AgentDeck never denies anything on its own.** If you don't answer, the prompt goes back to the terminal after 2 minutes (configurable). Quitting the app releases every held prompt.
- **Nothing leaves your Mac.** The server only listens on localhost and needs the token.
- While a prompt is held in the panel, the terminal shows nothing for it until you answer or hand it back.

## Known limits

- For VS Code, Cursor, and Windsurf, ↗ brings forward the project's window, not a specific integrated-terminal tab.
- Answering Claude's questions from the panel follows Claude Code's documented hook format, but hasn't yet been confirmed in a live interactive session. If it misbehaves, use **Answer in terminal**.
- Answers to multiple-choice questions are sent as comma-separated labels. This format is undocumented.
- One prompt per session at a time. If a session raises a second permission request while one is open, the first goes back to the terminal.
- Task progress comes from Claude Code's task tools (`TaskCreate` / `TaskUpdate`, or `TodoWrite`). Sessions that don't create tasks show their status instead.

## Development

The Xcode project is generated from `project.yml` with [XcodeGen](https://github.com/yonaskolb/XcodeGen). The generated project is committed, so you only need XcodeGen if you change `project.yml`.

```sh
xcodegen generate   # only after editing project.yml
xcodebuild -project AgentDeck.xcodeproj -scheme AgentDeck -derivedDataPath build test
```

To regenerate the screenshots in `docs/images`:

```sh
TEST_RUNNER_SNAPSHOT_DIR="$PWD/docs/images" \
  xcodebuild -project AgentDeck.xcodeproj -scheme AgentDeck -derivedDataPath build test
```

## License

MIT © DevMod LTD. See [LICENSE](LICENSE).
