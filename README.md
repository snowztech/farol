<p align="center">
  <img src="assets/icon.png" width="128" alt="Farol icon">
</p>

<h1 align="center">Farol</h1>

<p align="center">A native macOS terminal for working with coding agents.<br><a href="https://farol.sh">farol.sh</a></p>

<p align="center">
    <a href="https://github.com/snowztech/farol/releases/latest"><img src="https://img.shields.io/github/v/release/snowztech/farol?style=flat&logo=github&label=release" alt="Latest release"></a>
    <a href="https://github.com/snowztech/farol/actions/workflows/ci.yml"><img src="https://img.shields.io/github/actions/workflow/status/snowztech/farol/ci.yml?branch=main&style=flat&logo=github&label=CI" alt="CI"></a>
    <!-- <a href="https://github.com/snowztech/farol/issues"><img src="https://img.shields.io/github/issues/snowztech/farol?style=flat&logo=github" alt="Issues"></a> -->
    <a href="#install"><img src="https://img.shields.io/badge/macOS%2014%2B-Apple%20Silicon-007ec6?style=flat&logo=apple" alt="macOS 14 or later, Apple Silicon"></a>
    <a href="https://farol.sh/docs"><img src="https://img.shields.io/badge/Docs-farol.sh-007ec6?style=flat" alt="Docs"></a>
    <!-- <a href="https://github.com/snowztech/farol/stargazers"><img src="https://img.shields.io/github/stars/snowztech/farol?style=flat&logo=github" alt="Stars"></a> -->
    <!-- <a href="https://github.com/snowztech/farol/network/members"><img src="https://img.shields.io/github/forks/snowztech/farol?style=flat&logo=github" alt="Forks"></a> -->
    <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-green?style=flat" alt="License"></a>
    <a href="https://discord.gg/XGY4jHU29d"><img src="https://img.shields.io/badge/Discord-join-5865F2?style=flat&logo=discord&logoColor=white" alt="Discord"></a>
</p>

<p align="center"><img src="site/screenshot-review.png" width="800" alt="Farol with a project open in the sidebar, its sessions working, waiting for you and done, a folded second project and tasks for later below, Claude Code reviewing the change in the terminal, and the review panel with a note for the agent"></p>

Run several coding agents side by side, each in its own session, and Farol shows you which one is working, which one is done and which one needs you. Farol is Portuguese for lighthouse.

Underneath is [libghostty](https://github.com/ghostty-org/ghostty), the engine behind Ghostty, so it is as fast as Ghostty and reads your Ghostty config.

Farol is early. It works as a daily terminal, but expect rough edges. Questions and ideas are welcome on [Discord](https://discord.gg/XGY4jHU29d).

## Install

1. Download [Farol.dmg](https://github.com/snowztech/farol/releases/latest/download/Farol.dmg), the latest release.
2. Open it and drag Farol to Applications.
3. Open Farol from Applications or Spotlight.

Or with Homebrew:

```sh
brew install --cask snowztech/tap/farol
```

It needs a Mac with Apple Silicon and macOS 14 or later. Releases are signed and notarized, so macOS opens Farol without warnings. To build from source instead, see [Build from source](#build-from-source).

When a new version is out, an Update button shows in the title bar. Click it and Farol installs the update and relaunches, with your sessions and agents back. `brew upgrade --cask farol` works too.

## Features

- **New task.** ⇧⌘N asks what to do, then starts Claude Code or Codex on it in a new worktree, with the task as its first prompt. Or pick one of your open Jira tickets or Linear issues, or the repo's GitHub issues, and the branch is named after it and the agent gets the ticket in full. With more than one Claude Code or Codex account, each one is a choice. From a folder of repos, or with Add repositories from inside one, tick the repos the task touches. Choose repository… adds a Git repo from anywhere on the Mac. Each selected repo gets a worktree on the same branch, side by side in one folder, and the agent starts there. The review and graph panels get a tab per repo with its changes, and the title bar counts them all.
- **Agent status.** Each session shows whether its agent is working, waiting for you or done, with a notification when it waits in the background. Claude Code, Codex, OpenCode, Pi, Copilot CLI and Antigravity connect in one click, and any other agent can report with `farol status`. See [Agent status](#agent-status).
- **Agents from any app.** Farol's lighthouse in the menu bar lights up while agents work, wait or finish, and its menu opens any session. Or pick a small status panel at the notch or on the screen edge, which you can drag anywhere along the side.
- **Servers in the sidebar.** Add a VPS from your ssh config and its agents show after your own, with the same status dots, notifications and Dock count. Farol installs `farol-host` there over ssh, and a click opens an agent in its tmux window. See [On a server](#on-a-server).
- **From your phone.** Farol for iPhone lists your sessions and opens each one as its agent's conversation. Approve or answer with a tap, get a notification when an agent waits, and keep count on the lock screen. End-to-end encrypted. See [From your phone](#from-your-phone).
- **Worktree sessions.** ⇧⌘T asks for a branch and opens a session in its own git worktree, so parallel agents never touch each other's files. Closing it offers to remove the worktree and always keeps the branch.

- **Sessions in a sidebar.** Open as many as you like. Hidden sessions keep running but stop rendering, so twenty background agents cost no GPU time. Each row shows its git branch and the ports its programs listen on, like `:3000`, which open in your browser. While an agent waits, the row says what for. Settings → Appearance can group sessions under each project's name. Double-click to rename, drag to reorder. Click the window title or press ⌘P to search every session and switch, even with the sidebar closed. Keep typing to find a file or a folder around you: a file opens next to the terminal, a folder opens as a new session. It also finds the commands your project defines in its Makefile, package.json or justfile, like `make test` or `npm run dev`, and Return runs one in the pane you are in, or in a new pane below when an agent is working there. Add your own from the pane's Run menu. Save an editable script in the checkout's `.farol/commands/` folder to share it with the project, or in `~/.farol/commands/` to use it in every project. Global commands run in the active pane's folder. A project command with the same name takes priority.
- **Files next to the terminal.** ⇧⌘E opens the session's project as a tree, with ignored files dimmed. Click a file to open it in a pane beside the terminal, with syntax colors from your theme, line numbers and ⌘F, and make a quick fix with ⌘S to save. ⌘-click a path in the output, like `src/app.ts:42` from an agent, and it opens there at that line. ⌘-click a name in an open file to go to its definition, or to list its references. Each language's server turns on and installs from Settings → Editor: Go, TypeScript and JavaScript, Vue, Python, Rust, Swift, and C, C++ and Objective-C. HTML, Vue, Svelte and Astro files are colored like the code inside them, and so are `go.mod` files. When an agent changes the file you have open, it reloads, or asks first if you have unsaved edits. Lines changed since the last commit are marked beside the line numbers, and a click on one shows them in the review.
- **Hand code to your agent.** Select lines in a file and press ⇧⌘L: where they are goes into the agent's prompt, like `@src/app.ts#L12-20` for Claude Code, and the keyboard follows so you type your question. On a line with an error, the message goes along, so Return alone asks for the fix. It finds the agent in the session, or in another one on the same checkout, like a task's. With a language server on, errors and warnings are underlined as you type, F8 goes through them, and resting the mouse on a name shows its type and docs. The tree updates as agents add files, and costs nothing while it is closed.
- **Review what the agent did.** The title bar shows what the session changed, like `± +821 −61`, and only while there is something to see. Click it, or ⌥⌘R, for every changed file as one scrolling diff, uncommitted work or everything since the branch left main or any other branch. Open a file from there to land on its first change and fix it, or leave notes on lines and send them to the agent in one message. Then commit, push and open a pull request on GitHub or a merge request on GitLab, without leaving the panel.
- **Git graph.** ⌥⌘G, or the icon next to the change count, shows the session's branches and commits as a colored graph. Click a branch to check it out. Right-click to create, rebase or delete a branch, or to cherry-pick or revert a commit. Fetch, update and push branches from there too.
- **Resolve conflicts.** When a merge, rebase, cherry-pick or revert stops on conflicts, the title bar and the session's row say so, even when an agent started it in the background. ⌥⌘M shows the files in three columns: your version, the result and the incoming one. Each change has an arrow to take it and a cross to leave it out, changes only one side made are taken from the start and shown dashed, and only unchanged lines fold, and the result can be edited by hand. Mark each file resolved with ⌘S, run the tests, then continue, skip or abort from the same place.
- **Split panes.** ⌘D splits a session, and the new pane opens in the same folder. ⇧⌘R gives a pane a name, like "back" or "tunnel". Layouts and names come back after a relaunch.
- **Find in scrollback.** ⌘F searches the focused pane and shows the match count.
- **Ghostty inside.** Same rendering, speed and escape sequence support, and your Ghostty config is loaded.
- **Themes and settings.** Farol's own eight themes, with Farol Beam as the default, plus Ghostty's 600+ themes with live previews, picked from Settings → Appearance → Theme, and settings inside the window. Settings → Appearance → Style can put each panel in a rounded card, with or without your theme's color.
- **Copy and paste, accents and input methods.** Pasting text that could run commands asks first, files and text can be dropped on the terminal, dead keys compose as you type, and input methods for other languages work at the cursor.

Commit an executable `.farol/setup` to prepare each new worktree. Give it a shebang and run `chmod +x .farol/setup`. Farol copies ignored `.env` files first if enabled in Settings → Worktrees, then runs setup in the terminal before starting the agent or chosen command. If setup fails, the worktree stays open and the agent does not start. An optional `.farol/teardown` runs when you remove the worktree. The [task docs](https://farol.sh/docs#tasks) show an example and explain retries and tasks across repos.

<p align="center"><img src="site/features/files.png" width="800" alt="The files panel next to the terminal, with src/search.ts open in a pane with syntax colors and line numbers, and git log in the terminal"></p>
<p align="center">
  <img src="site/features/palette.png" width="395" alt="The ⌘P list searching for test: a session, the project's test command and the test files, with a footer saying what Return does">
  <img src="site/features/git-graph.png" width="395" alt="The git graph panel with the branches above and the history below, two merged branches drawn as colored lanes">
</p>

Coming next: pipeline status and review comments in the sidebar, tasks from GitLab issues, and sessions that show their ticket. See [ROADMAP.md](ROADMAP.md).

## Agent status

The dot next to each session shows what its agent is doing:

| State | Dot | Meaning |
| --- | --- | --- |
| Idle | Hollow gray | No active agent state |
| Working | Breathing cyan | The agent is processing the prompt or using tools |
| Waiting | Yellow | The agent needs approval or an answer |
| Done | Solid green | The turn finished while you were elsewhere |

The colors come from your theme's own cyan, yellow and green, so they always match it.

When an agent waits or finishes while Farol is in the background, you get a notification, and the Dock icon counts the sessions that are waiting. To see agents working from any app too, turn on the menu bar item or the status panel, at the notch or on the screen edge, in Settings → Agents → Outside Farol.

<p align="center">
  <img src="site/features/menu-bar.png" width="320" alt="Farol's lighthouse in the menu bar with its menu open, listing sessions that are working, waiting and done">
</p>
<p align="center">
  <img src="site/features/notch-open.png" width="480" alt="The status panel at the notch, opened on hover, listing the sessions and their state">
  <img src="site/features/edge-open.png" width="300" alt="The status panel on the right screen edge, opened on hover, listing the sessions and their state">
</p>

**Claude Code:** open Settings → Agents and click **Connect**. Farol adds its hooks to `~/.claude/settings.json`, leaves everything else in the file alone and keeps a backup. It also adds a skill in `~/.claude/skills/farol`, so you can ask Claude Code to change a Farol setting, like the theme or the font, and it edits `~/.config/farol/config` for you. If you have more than one account, in folders like `~/.claude-work`, each one gets its own row. **Disconnect** removes only Farol's hooks and its skill, and Claude Code keeps working as before.

**Codex:** interactive sessions work automatically through Codex's terminal titles. Keep Codex's terminal-title setting enabled. To cover non-interactive runs and background agents too, click **Connect**. Farol adds hooks to `~/.codex/hooks.json`, leaves other hooks alone and keeps a backup. Restart open Codex sessions, then review and trust the hooks with `/hooks`. Connecting adds the same skill in `~/.codex/skills/farol`. **Disconnect** removes only Farol's hooks and its skill. Interactive status keeps working.

**OpenCode and Pi:** click **Connect** and Farol adds one plugin file, `~/.config/opencode/plugins/farol.js` or `~/.pi/agent/extensions/farol.ts`, plus the same skill. Restart open sessions to load it. OpenCode reports working, done, and what a permission or a question asks. Pi reports working and done, and the phone reads its conversation. Farol keeps the plugin up to date and **Disconnect** removes it. They show in Settings once their config folder exists.

**Copilot CLI:** click **Connect** and Farol adds one hooks file, `~/.copilot/hooks/farol.json`, plus the same skill in `~/.copilot/skills/farol`. Your own hooks files beside it are left alone. Restart open sessions to load it. Copilot CLI reports working, waiting for a permission or an answer, and done, and the phone reads its conversation. A task starts it with `copilot -i`, so it stays open after the first answer. It shows in Settings once `~/.copilot` has a session in it.

**Antigravity:** click **Connect** and Farol adds a hook named `farol` to `~/.gemini/config/hooks.json`, next to any of yours, plus the same skill in `~/.gemini/config/skills/farol`. Restart open sessions to load it. Antigravity reports working and done through the hook, and Farol shows it waiting while it asks for a permission, which Antigravity signals by pausing the terminal's progress. The phone reads its conversation. A task starts it with `agy -i`. It shows in Settings once you have run `agy`.

**Other agents**, like Aider or Amp, are added in Settings → Agents → Add an agent by the command that starts them. So is one of the agents above with your own flags, like `claude --model opus`, which keeps its full status. They show up in New Task, tasks for later, `farol task --agent` and the phone, next to the agents above. A task goes last on the command, or where it says `"$FAROL_TASK"`, like `my-agent --task "$FAROL_TASK"`. They can report with `"$FAROL_CLI" status working|waiting|done|clear`, which Farol makes available in every session. Agents that ring the terminal bell show as waiting without any setup.

<details>
<summary>Add Farol support to your agent</summary>

Nothing to install: your agent runs `farol status` when something happens in it, from its hooks, a plugin or an extension. Farol puts `FAROL_CLI` in every session's environment, and it is unset elsewhere, so check for it and do nothing outside Farol.

| When your agent | It runs | Needed |
| --- | --- | --- |
| Starts working on a prompt | `"$FAROL_CLI" status working` | Yes |
| Ends its turn | `"$FAROL_CLI" status done` | Yes |
| Waits for an approval or an answer | `"$FAROL_CLI" status waiting --tool Bash --asking "npm test"` | For the yellow dot |
| Quits, or is interrupted | `"$FAROL_CLI" status clear` | No |
| Starts or resumes a conversation | `"$FAROL_CLI" status start --session "$ID" --log "$LOG"` | No |

- `--asking` is what the sidebar, the notification and the phone show while it waits. `--tool` is optional.
- `--prompt "<text>"` on `working` shows what you asked before the agent's log has it.
- `--session` and `--log` together name the conversation, so Farol can resume it after a relaunch. The phone reads the log when Farol knows its format.
- Report one call at a time, in order, and never wait on Farol: a hook must not hold the agent up.

A hook that runs a shell command can be one line:

```sh
[ -z "$FAROL_CLI" ] || "$FAROL_CLI" status done
```

Farol's own OpenCode and Pi plugins, in `Sources/FarolCore/AgentPlugin.swift`, are short examples in JavaScript.

</details>

<details>
<summary>The Claude Code hooks, if you prefer to add them by hand</summary>

```json
{
  "hooks": {
    "UserPromptSubmit": [{ "hooks": [{ "type": "command", "command": "[ -z \"$FAROL_CLI\" ] || \"$FAROL_CLI\" status working" }] }],
    "PostToolUse": [{ "hooks": [{ "type": "command", "command": "[ -z \"$FAROL_CLI\" ] || \"$FAROL_CLI\" status working" }] }],
    "Notification": [{ "matcher": "permission_prompt|elicitation_dialog", "hooks": [{ "type": "command", "command": "[ -z \"$FAROL_CLI\" ] || \"$FAROL_CLI\" status waiting" }] }],
    "PermissionRequest": [{ "matcher": "^AskUserQuestion$", "hooks": [{ "type": "command", "command": "[ -z \"$FAROL_CLI\" ] || \"$FAROL_CLI\" ask", "timeout": 86400 }] }],
    "Stop": [{ "hooks": [{ "type": "command", "command": "[ -z \"$FAROL_CLI\" ] || \"$FAROL_CLI\" status done" }] }],
    "SessionEnd": [{ "hooks": [{ "type": "command", "command": "[ -z \"$FAROL_CLI\" ] || \"$FAROL_CLI\" status clear" }] }],
    "SubagentStart": [{ "hooks": [{ "type": "command", "command": "[ -z \"$FAROL_CLI\" ] || \"$FAROL_CLI\" status subagent-start" }] }],
    "SubagentStop": [{ "hooks": [{ "type": "command", "command": "[ -z \"$FAROL_CLI\" ] || \"$FAROL_CLI\" status subagent-stop" }] }]
  }
}
```

Outside Farol `$FAROL_CLI` is unset, so the hooks do nothing. The PermissionRequest hook for AskUserQuestion lets you answer Claude's questions in Farol. It waits for your answer, and when Farol can't answer, Claude asks in the terminal as usual. The Notification matcher leaves out Claude's idle reminder, which would otherwise mark a finished session as waiting. The Subagent hooks keep a session working while a background agent runs after Claude's turn ends.

</details>

<details>
<summary>The Codex hooks, if you prefer to add them by hand</summary>

In `~/.codex/hooks.json`:

```json
{
  "hooks": {
    "SessionStart": [{ "matcher": "startup|resume|clear", "hooks": [{ "type": "command", "command": "[ -z \"$FAROL_CLI\" ] || \"$FAROL_CLI\" status clear" }] }],
    "UserPromptSubmit": [{ "hooks": [{ "type": "command", "command": "[ -z \"$FAROL_CLI\" ] || \"$FAROL_CLI\" status working" }] }],
    "PostToolUse": [{ "hooks": [{ "type": "command", "command": "[ -z \"$FAROL_CLI\" ] || \"$FAROL_CLI\" status working" }] }],
    "PermissionRequest": [{ "hooks": [{ "type": "command", "command": "[ -z \"$FAROL_CLI\" ] || \"$FAROL_CLI\" status waiting" }] }],
    "PreToolUse": [{ "matcher": "^request_user_input$", "hooks": [{ "type": "command", "command": "[ -z \"$FAROL_CLI\" ] || \"$FAROL_CLI\" status waiting" }] }],
    "Stop": [{ "hooks": [{ "type": "command", "command": "[ -z \"$FAROL_CLI\" ] || \"$FAROL_CLI\" status done" }] }],
    "Interrupt": [{ "hooks": [{ "type": "command", "command": "[ -z \"$FAROL_CLI\" ] || \"$FAROL_CLI\" status clear" }] }],
    "SessionEnd": [{ "hooks": [{ "type": "command", "command": "[ -z \"$FAROL_CLI\" ] || \"$FAROL_CLI\" status clear" }] }],
    "SubagentStart": [{ "hooks": [{ "type": "command", "command": "[ -z \"$FAROL_CLI\" ] || \"$FAROL_CLI\" status subagent-start" }] }],
    "SubagentStop": [{ "hooks": [{ "type": "command", "command": "[ -z \"$FAROL_CLI\" ] || \"$FAROL_CLI\" status subagent-stop" }] }]
  }
}
```

These hooks complement the terminal-title status used by interactive Codex sessions. Outside Farol `$FAROL_CLI` is unset, so the hooks do nothing. Codex 0.159.2 or later is required because earlier versions did not pass Farol's pane environment to hooks.

</details>

## Agents working together

An agent in Farol can see the other sessions and, when you let it, hand work to another agent. The `farol` command is in every Farol pane:

```sh
farol sessions                       # each session: id, status, name, agent, branch, and what one that waits asks
farol task add a search box --agent codex   # a new agent on the task, in its own worktree and branch
farol wait 8f3b99d0                  # returns once that agent is done or needs someone
farol read 8f3b99d0                  # its last message
farol send 8f3b99d0 run the tests    # types a message to it, as you would
```

A session is its id, the start of it, or its name. `--json` gives a program every field. Reading is always allowed. Starting tasks and sending messages need **Settings → Agents → Let agents start tasks and message sessions**, since one agent then acts on others. Farol never types into a session that waits for someone, since that answer is yours, and a task opens beside the session you are in without taking the window.

The skill Farol adds when you connect an agent teaches it these commands, so you can say "split this into two tasks and review what each did". Codex runs its commands in a sandbox that cannot reach Farol, so it asks you before running `farol`. Allow commands that start with `farol` once and it stops asking.

## From your phone

[Farol Remote](https://farol.sh/iphone) for iPhone lets you answer your agents when you are away from the Mac. Install it from the App Store, or try new features early on [TestFlight](https://farol.sh/iphone-beta). In Farol, open Settings → Remote, turn it on, press **Show code** and scan it from the app.

The phone lists your sessions with their status and opens each one as its agent's conversation, with the terminal one tap away. Approvals and questions show up as buttons. You can reply with a slash command or a picture, look over what changed and start a new session. It notifies you when an agent waits or finishes, and widgets and a Live Activity keep count while the app is closed.

Everything between the Mac and the phone is encrypted end to end, so the relay that joins them cannot read it. The protocol, the relay and `farol-host` live in [farol-remote](https://github.com/snowztech/farol-remote).

<p align="center">
  <img src="site/features/phone-hosts.png" width="260" alt="Farol for iPhone listing sessions from a MacBook Pro and a server, each with its status">
  <img src="site/features/phone-session.png" width="260" alt="Farol for iPhone showing a Claude Code session waiting for you, with its question and two answers to pick with a tap">
</p>

### On a server

The agents run on the Mac, so it has to stay on. To close the laptop, run them in tmux on a server with [`farol-host`](https://github.com/snowztech/farol-remote/tree/main/host).

From Farol, click the server button beside New task, or go to Settings → Remote → Add Server, and pick a host from `~/.ssh/config`. Farol installs `farol-host` over ssh and lets the Mac in. The server's agents then show in the sidebar under its name, a click opens one in its tmux window, and Pair a Phone… on the server shows a code for the phone. Or set it up by hand after you ssh in:

```sh
curl -fsSL https://farol.sh/host.sh | sh
farol-host setup
```

Each tmux window there shows up on the phone next to your Mac's sessions. `farol-host` is still experimental, and [the farol-remote roadmap](https://github.com/snowztech/farol-remote/blob/main/ROADMAP.md#not-done-yet) lists what is left. More on [farol.sh/remote](https://farol.sh/remote) and in the [docs](https://farol.sh/docs#remote).

## Shortcuts

| Action | Keys |
| --- | --- |
| New task | ⇧⌘N |
| New session | ⌘T or ⌘N |
| New worktree session | ⇧⌘T |
| Close pane or session | ⌘W |
| Next agent that needs you: waiting, then stopped, then done | ⌘J |
| Next or previous session | ⇧⌘] and ⇧⌘[ |
| Go to session 1 to 9 | ⌘1 to ⌘9 |
| Search sessions, files and folders | ⌘P |
| Split right or down | ⌘D and ⇧⌘D |
| Move between panes | ⌘[ and ⌘], or ⌘⌥ with arrows |
| Resize the focused pane | ⌘⌃ with arrows |
| Equal pane sizes | ⌘⌃= |
| Zoom the focused pane | ⇧⌘↩ |
| Name the focused pane | ⇧⌘R |
| Find, next, previous | ⌘F, ⌘G, ⇧⌘G |
| Find the selected text | ⌘E |
| Toggle sidebar | ⌘B |
| Toggle files | ⇧⌘E |
| Save the open file | ⌘S |
| Go to a line in the open file | ⌘L |
| Cut or copy the line, with nothing selected | ⌘X, ⌘C |
| Move the line or selection down or up | ⌥↓ and ⌥↑ |
| Copy the line or selection below or above | ⇧⌥↓ and ⇧⌥↑ |
| Delete the line | ⇧⌘K |
| Comment or uncomment the lines | ⌘/ |
| Next and previous file tab | ⌃Tab and ⌃⇧Tab |
| Back and forward through the files and lines you jumped between, also on the mouse's side buttons | ⌃⌘← and ⌃⌘→ |
| Go to a definition, or list references from one (with its language server on) | ⌘ click |
| Send the selected lines to the agent | ⇧⌘L |
| Bigger, smaller, or back to the size in settings, for the editor and the review's diff | ⌘+, ⌘− and ⌘0 |
| Next or previous problem (with its language server on) | F8 and ⇧F8 |
| Indent or outdent the lines | Tab and ⇧Tab |
| Review changes | ⌥⌘R |
| Commit | ⌥⌘C |
| Push | ⌥⌘P |
| Git graph | ⌥⌘G |
| Resolve conflicts | ⌥⌘M |
| Next or previous change to decide | ⌥↓ and ⌥↑ |
| Mark the file resolved | ⌘S |
| Accept yours or the incoming side, for the whole file | ⌃⌘← and ⌃⌘→ |
| Continue once every file is resolved | ⌘↩ |
| Back to the terminal from the conflicts | Esc |
| Full screen | ⌃⌘F |
| Settings | ⌘, |
| Reload configuration | ⇧⌘, |
| Farol Inspector: what Farol spends, to tell if it's slowing down | ⌥⌘I |

Closing the last session quits Farol. Closing a session or quitting asks first when a program is still running. Ghostty's other default shortcuts, such as ⌘K to clear and ⌘+ to zoom, work as in Ghostty.

## Configuration

Use the settings page (⌘,) or edit `~/.config/farol/config` directly. They are the same thing: the page writes to that file, and saving the file updates the page and every session right away. Settings → Terminal has a button that opens it.

```
theme = Catppuccin Mocha
font-family = JetBrains Mono
font-size = 14
```

The file uses Ghostty's format, so every terminal option in the [Ghostty docs](https://ghostty.org/docs/config) works: fonts, colors, cursor, padding, keybinds. Options for Ghostty's own window, tabs and quick terminal do nothing, since Farol draws its own window. If you also use Ghostty, your Ghostty config loads first and Farol's file wins.

To use one theme in Light Mode and another in Dark Mode, turn on **Match system appearance** in Settings → Appearance, or name one for each: `theme = light:Farol Dawn,dark:Farol Dusk`.

When you save a key or a value Farol cannot read, it tells you which one, and Settings → Terminal keeps the list until it is fixed.

### Custom themes

Drop a theme file in `~/.config/farol/themes` and it shows up in Settings → Appearance → Theme, right after Farol's own. Settings has a **Themes folder** button that opens it. A theme file is a few lines of Ghostty config:

```
background = #1e1e2e
foreground = #cdd6f4
cursor-color = #f5e0dc
palette = 0=#45475a
palette = 1=#f38ba8
```

## Build from source

You need macOS 14 or later and Xcode 26.

```sh
make install   # builds Farol into /Applications
```

The first build downloads a prebuilt libghostty for the pinned Ghostty commit. After that, `make run` gives you a quick debug build and `make help` lists everything else. Farol Dev, the `make run` build, is signed only locally, so macOS doesn't show its notifications. Status dots and the Dock badge still work.

To compile libghostty yourself, install Zig 0.16 and the Metal toolchain (`xcodebuild -downloadComponent MetalToolchain`), then run `FROM_SOURCE=1 ./scripts/build-ghostty.sh`.

## How it's built

```
Sources/
  GhosttyTerminal/   the only code that touches Ghostty's C API
  FarolCore/         git and worktree logic, no UI, tested
  Farol/             the app: sessions, sidebar, window, settings
Tests/               FarolCore tests, run with `make test`
scripts/
  build-ghostty.sh   fetches or builds libghostty for a pinned commit
  bundle.sh          assembles build/Farol.app
  make-icon.swift    builds the app icons from assets/icons/source
  check-style.py     keeps comments and docs plain
```

Farol embeds Ghostty through its internal API (`ghostty.h`). Ghostty makes no stability promise for it, so the commit is pinned in `scripts/build-ghostty.sh`. Keeping every call in `GhosttyTerminal` means an upgrade only touches that folder.

## Contributing

Issues and pull requests are welcome. See [CONTRIBUTING.md](CONTRIBUTING.md) to get started.

## License

[MIT](LICENSE). Farol includes libghostty, which is also MIT licensed. See [THIRD_PARTY_NOTICES](THIRD_PARTY_NOTICES).
