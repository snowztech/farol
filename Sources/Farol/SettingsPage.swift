import CoreImage.CIFilterBuiltins
import FarolCore
import FarolRemote
import SwiftUI
import UserNotifications
import GhosttyTerminal

/// Settings live in the window, in place of the terminal, like any other page.
struct SettingsPage: View {
    @ObservedObject var settings: Settings
    @ObservedObject var agents: AgentSettings
    @ObservedObject var worktrees: WorktreeSettings
    @ObservedObject var state: WindowState
    @ObservedObject var updates: UpdateChecker
    @ObservedObject var remote: RemoteBridge
    @ObservedObject var remoteServers: ServerLinks
    let serverCommands: ServerCommands
    /// Not observed: only an added agent's Edit popover reads it, as it opens.
    let scheduler: Scheduler
    /// Opens a session with a command typed in, for setting up a tool that asks questions.
    let runInTerminal: (String) -> Void

    @AppStorage(AppIcon.key) private var appIcon = AppIcon.default.rawValue
    @AppStorage(SessionStore.groupByRepoKey) private var groupByRepo = false
    @AppStorage(PaneContainer.runButtonKey) private var runButton = true
    /// The relay field, shown only once you ask to use your own.
    @State private var relayDraft: String?
    @State private var versionCopied = false
    @State private var shortcutQuery = ""
    @FocusState private var shortcutSearchFocused: Bool
    /// One setup per agent config folder, with each one's state by id.
    @State private var agentSetups: [AgentSetup] = []
    @State private var agentFolders = AgentFolder.find()
    @State private var customAgents = CustomAgent.saved()
    /// The New Task sheet's last choice, kept on an added agent you rename.
    @AppStorage("newTask.agent") private var newTaskAgent = AgentFolder.Kind.claude.rawValue
    @State private var setups: [String: AgentSetup.State] = [:]
    @State private var agentChange: AgentChange?
    @State private var agentError: String?
    /// Whether gh and glab are there and logged in. Empty while they are being asked.
    @State private var tools: [Forge.Kind: Forge.ToolState] = [:]
    /// The languages whose server is turned on, by command, read when the page shows and changed by its switches.
    @State private var enabledServers: Set<String> = []
    /// Where each server was found, by command, once looked for. A missing one maps to nil.
    @State private var servers: [String: String?] = [:]
    /// The servers installing now, and why the last install of each failed, by command.
    @State private var installing: Set<String> = []
    @State private var installErrors: [String: String] = [:]
    /// Where each connected account's picture is, once known.
    @State private var avatars: [Forge.Kind: URL] = [:]
    /// Whether jira-cli is there and set up. Nil while it is being asked.
    @State private var jira: Forge.ToolState?
    @State private var linear: Forge.ToolState?
    @State private var jiraAvatar: URL?
    @State private var jiraBoards: [Jira.Board] = []
    /// A line that says which board, or empty for your own tickets.
    @AppStorage(Jira.boardKey) private var jiraBoard = ""
    /// macOS refuses Farol's notifications, so turning them on here would do nothing.
    @State private var notificationsBlocked = false

    private struct AgentChange: Identifiable {
        let agent: AgentSetup
        let connect: Bool
        var id: String { agent.id + (connect ? " connect" : " disconnect") }
    }

    private var section: Section {
        get { state.settingsSection }
        nonmutating set { state.settingsSection = newValue }
    }
    /// Which theme the panel beside the page is picking, or nil while it is closed.
    @State private var themeSlot: ThemeSlot?
    @State private var hoveringTheme: ThemeSlot?
    @Namespace private var navHighlight
    @AppStorage(Motion.key) private var animations = true

    enum Section: String, CaseIterable {
        case terminal = "Terminal"
        case appearance = "Appearance"
        case agents = "Agents"
        case worktrees = "Worktrees"
        case integrations = "Integrations"
        case editor = "Editor"
        case remote = "Remote"
        case shortcuts = "Shortcuts"
        case about = "About"

        var symbol: String {
            switch self {
            case .terminal: "apple.terminal.fill"
            case .appearance: "paintpalette.fill"

            case .agents: "sparkles"
            case .worktrees: "arrow.triangle.branch"
            case .integrations: "link"
            case .editor: "curlybraces"
            case .remote: "iphone"
            case .shortcuts: "command"
            case .about: "info"
            }
        }

        /// The theme's own hues, so the tiles change with it like everything else.
        /// Pushed to full color, since a pastel theme would leave the white symbol on a tile it barely stands out from.
        func tint(_ p: Palette) -> Color {
            let hue: NSColor? = switch self {
            case .terminal: NSColor(p.done)
            case .appearance: p.code.keyword

            case .agents: NSColor(p.waiting)
            case .worktrees: NSColor(p.working)
            case .integrations: NSColor(p.pull)
            // Orange, between the theme's red and yellow, a hue no other section uses.
            case .editor: NSColor(p.removed).mixed(with: NSColor(p.waiting), 0.5)
            case .remote: NSColor(p.removed)
            case .shortcuts, .about: nil
            }
            guard let hue = hue?.usingColorSpace(.sRGB), hue.saturationComponent > 0.1 else {
                return Color(nsColor: NSColor(white: 0.5, alpha: 1))
            }
            return Color(nsColor: NSColor(hue: hue.hueComponent, saturation: max(hue.saturationComponent, 0.7), brightness: 0.78, alpha: 1))
        }
    }

    var body: some View {
        let p = state.palette
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(Section.allCases, id: \.self) { s in
                    NavItem(title: s.rawValue, symbol: s.symbol, tint: s.tint(p), selected: s == section, palette: p,
                            highlight: navHighlight) { section = s }
                }
                Spacer()
                OpenConfigRow(palette: p, action: settings.openFile)
                    .padding(.bottom, 12)
            }
            .padding(.top, 28)
            .padding(.horizontal, 10)
            .frame(width: 180)
            // Only the list, so the page that comes in doesn't slide about with it.
            .animation(Motion.enabled ? .spring(response: 0.32, dampingFraction: 0.86) : nil, value: section)

            Rectangle().fill(p.line).frame(width: 1)

            if section == .about {
                // A centered identity block rather than a scrolling list.
                about(p).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        switch section {
                        case .appearance: appearance(p)
                        case .terminal: terminal(p)
                        case .agents: agentsSection(p)
                        case .worktrees: worktreesSection(p)
                        case .integrations: integrationsSection(p)
                        case .editor: editorSection(p)
                        case .remote: remoteSection(p)
                        case .shortcuts: shortcuts(p)
                        case .about: EmptyView()
                        }
                    }
                    .padding(.horizontal, 40)
                    .padding(.top, 28)
                    .padding(.bottom, 40)
                    .frame(maxWidth: 820, alignment: .leading)
                    // Centered in whatever room there is, so hiding the sidebar doesn't leave an empty strip on the right.
                    .frame(maxWidth: .infinity)
                }
            }
            // Beside the page rather than over it, so the page recolors as you click through themes.
            if let slot = themeSlot, section == .appearance {
                HStack(spacing: 0) {
                    Rectangle().fill(p.line).frame(width: 1)
                    // Your Ghostty colors can't be one side of a pair, so only the single theme offers them.
                    ThemePanel(selected: themeBinding(slot), ghosttyConfig: slot == .single ? state.ghosttyConfigPreview : nil,
                               palette: p, title: slot.title, startTone: slot.tone) {
                        withAnimation(Motion.enabled ? .easeOut(duration: 0.2) : nil) { themeSlot = nil }
                    }
                    // A fresh panel for each side, so it opens on that side's filter.
                    .id(slot)
                    .frame(width: 400)
                }
                .transition(.move(edge: .trailing))
            }
        }
        .background(p.background)
        .foregroundStyle(p.text)
        .tint(p.control)
        .onAppear(perform: refreshAgents)
        .onChange(of: section) { _, _ in
            refreshAgents()
            themeSlot = nil
        }
        // The page stays alive while hidden, so coming back from a login in the terminal has to ask again.
        .onChange(of: state.showingSettings) { _, showing in if showing { refreshAgents() } }
        .alert(item: $agentChange, content: agentAlert)
        .onChange(of: appIcon) { _, name in AppIcon.apply(AppIcon(rawValue: name) ?? .default) }
    }

    // MARK: Sections

    /// The theme in use, or one row for each appearance while matching the system, then the switch between the two.
    @ViewBuilder private func themeCard(_ p: Palette) -> some View {
        Card(palette: p) {
            if let pair = ThemePair(settings.theme) {
                let dark = NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
                themeRow(.light, Theme.named(pair.light), showing: !dark, p)
                themeRow(.dark, Theme.named(pair.dark), showing: dark, p)
            } else {
                themeRow(.single, Theme.named(Theme.current(settings.theme, ghosttyConfig: state.ghosttyConfigPreview)), showing: false, p)
            }
            Row(title: "Match system appearance",
                detail: "Uses your light theme in Light Mode and your dark theme in Dark Mode.",
                palette: p) {
                toggle(followsMacOS)
            }
        }
    }

    /// Its preview is the way in, so the whole row opens the themes beside the page.
    private func themeRow(_ slot: ThemeSlot, _ theme: Theme, showing: Bool, _ p: Palette) -> some View {
        let open = themeSlot == slot
        let lit = hoveringTheme == slot || open
        return Button {
            withAnimation(Motion.enabled ? .easeOut(duration: 0.2) : nil) { themeSlot = open ? nil : slot }
        } label: {
            Row(title: slot.title, detail: showing ? "\(theme.name) · now" : theme.name, palette: p) {
                HStack(spacing: 10) {
                    ThemePreview(colors: theme.colors(state.ghosttyConfigPreview), hues: theme.url != nil)
                        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(open ? p.accent : lit ? p.muted : p.line,
                                                                                 lineWidth: open ? 2 : 1))
                        .frame(width: 200)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(lit ? p.text : p.muted)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(QuietPress())
        .onClickableHover { hoveringTheme = $0 ? slot : (hoveringTheme == slot ? nil : hoveringTheme) }
    }

    /// Turning it on keeps the theme you have on its side and fills the other with Farol's closest.
    /// Turning it off keeps the one macOS shows now.
    private var followsMacOS: Binding<Bool> {
        Binding(get: { ThemePair(settings.theme) != nil }, set: { on in
            themeSlot = nil
            if on {
                settings.theme = Theme.pair(for: Theme.current(settings.theme, ghosttyConfig: state.ghosttyConfigPreview)).value
            } else if let pair = ThemePair(settings.theme) {
                settings.theme = pair.theme(dark: NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua)
            }
        })
    }

    /// The whole setting for a single theme, or one side of the pair.
    private func themeBinding(_ slot: ThemeSlot) -> Binding<String> {
        guard slot != .single else { return $settings.theme }
        return Binding(get: { ThemePair(settings.theme).map { slot == .light ? $0.light : $0.dark } ?? "" }, set: { value in
            guard var pair = ThemePair(settings.theme) else { return }
            if slot == .light { pair.light = value } else { pair.dark = value }
            settings.theme = pair.value
        })
    }

    /// The theme first and on its own, since it is what people come here for, then the rest of how Farol looks, then how it's laid out.
    @ViewBuilder private func appearance(_ p: Palette) -> some View {
        Heading(title: "Appearance", detail: nil, palette: p)
        themeCard(p)

        GroupTitle(title: "Interface", palette: p)
        Card(palette: p) {
            Row(title: "Style",
                detail: "Boxed puts each panel in a rounded card. Glass puts the side panels on Liquid Glass, with the desktop blurred through them.",
                palette: p) {
                Picker("", selection: $state.style) {
                    ForEach(UIStyle.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .labelsHidden()
                .fixedSize()
                .hoverLift()
            }
            Row(title: "App icon", detail: "Shown in the Dock while Farol runs.", palette: p) {
                Picker("", selection: $appIcon) {
                    ForEach(AppIcon.allCases, id: \.self) { icon in
                        Label {
                            Text(icon == .default ? "\(icon.title) (default)" : icon.title)
                        } icon: {
                            if let image = icon.menuImage { Image(nsImage: image) }
                        }
                        .tag(icon.rawValue)
                    }
                }
                .labelsHidden()
                .fixedSize()
                .hoverLift()
            }
            Row(title: "Animations",
                detail: "Panels slide, highlights glide and tips fade in. Off, everything changes at once. Reduce Motion in macOS turns them off too.",
                palette: p) {
                toggle($animations)
            }
        }

        GroupTitle(title: "Layout", palette: p)
        Card(palette: p) {
            Row(title: "Group sessions by project",
                detail: "Sessions in the same git repository, worktrees included, go under one header once you work in more than one.",
                palette: p) {
                toggle($groupByRepo)
            }
            Row(title: "Run button on panes",
                detail: "▶ in a pane's corner, under the mouse, runs one of the project's commands, and ■ stops it with the port it listens on. ⌘P and the right-click menu run them too.",
                palette: p) {
                toggle($runButton)
            }
        }
    }

    @ViewBuilder private func terminal(_ p: Palette) -> some View {
        Heading(title: "Terminal", detail: "Applies to every session and the file editor.", palette: p)

        GroupTitle(title: "Font", first: true, palette: p)
        Card(palette: p) {
            Row(title: "Family", palette: p) {
                Picker("", selection: $settings.fontFamily) {
                    Text("Default").tag("")
                    ForEach(Settings.monospacedFamilies, id: \.self) { Text($0).tag($0) }
                }
                .labelsHidden()
                .fixedSize()
                .hoverLift()
            }
            Row(title: "Size", palette: p) {
                Stepper("\(settings.fontSize) pt", value: $settings.fontSize, in: 8...32).hoverLift()
            }
        }

        GroupTitle(title: "Cursor", palette: p)
        Card(palette: p) {
            Row(title: "Style", palette: p) {
                Picker("", selection: $settings.cursorStyle) {
                    Text("Block").tag("block")
                    Text("Bar").tag("bar")
                    Text("Underline").tag("underline")
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .fixedSize()
                .hoverLift()
            }
            Row(title: "Blink", palette: p) {
                toggle($settings.cursorBlink)
            }
        }

        GroupTitle(title: "Keyboard and mouse", palette: p)
        Card(palette: p) {
            Row(title: "Option key as Alt",
                detail: "For shortcuts in programs like vim or emacs. Leave it off to type accents with Option.",
                palette: p) {
                Picker("", selection: $settings.optionAsAlt) {
                    Text("Off").tag("false")
                    Text("Left").tag("left")
                    Text("Right").tag("right")
                    Text("Both").tag("true")
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .fixedSize()
                .hoverLift()
            }
            Row(title: "Copy on select", detail: "Selecting text copies it to the clipboard.", palette: p) {
                toggle($settings.copyOnSelect)
            }
        }

        GroupTitle(title: "Config file", palette: p)
        Card(palette: p) {
            Row(title: "~/.config/farol/config",
                detail: "Everything on this page is saved here. Add any other option and save, and it applies right away. If you also use Ghostty, its config loads first and Farol's wins.",
                palette: p) {
                ShipButton(title: "Open", busy: false, palette: p, action: settings.openFile)
            }
        }
        ForEach(settings.configErrors, id: \.self) { error in
            Text(error)
                .font(.system(size: 12))
                .foregroundStyle(p.waiting)
                .textSelection(.enabled)
                .padding(.top, 6)
        }
    }

    @ViewBuilder private func agentsSection(_ p: Palette) -> some View {
        Heading(title: "Agents", detail: "Set up your coding agents so Farol can tell you when they need you.", palette: p)

        // One list: an agent added by its command is an agent like the others, with its state on the right.
        GroupTitle(title: "Your agents", first: true, palette: p)
        Card(palette: p) {
            ForEach(Array(agentSetups.enumerated()), id: \.element.id) { agentRow($0.element, in: agentFolders[$0.offset], p) }
            ForEach(customAgents, id: \.name) { agent in
                Row(title: agent.name, detail: agent.command, mono: true, icon: ToolTile(choice: .custom(agent), size: 26), palette: p) {
                    AgentFormButton(editing: agent, taken: agentNames, tasks: { scheduler.tasks(on: AgentChoice.custom(agent).id) },
                                    palette: p) { edited in
                        customAgents = customAgents.map { $0.name == agent.name ? edited : $0 }
                        CustomAgent.save(customAgents)
                        scheduler.moveTasks(from: AgentChoice.custom(agent).id, to: AgentChoice.custom(edited).id)
                        if newTaskAgent == AgentChoice.custom(agent).id { newTaskAgent = AgentChoice.custom(edited).id }
                    } remove: {
                        customAgents.removeAll { $0.name == agent.name }
                        CustomAgent.save(customAgents)
                    }
                }
            }
            Row(title: "Add an agent", detail: "Any other terminal agent, or one above with your own flags.", palette: p) {
                AgentFormButton(taken: agentNames, palette: p) { agent in
                    customAgents.append(agent)
                    CustomAgent.save(customAgents)
                }
            }
        }

        GroupTitle(title: "Agents working together", palette: p)
        Card(palette: p) {
            Row(title: "Let agents start tasks and message sessions",
                detail: "Any agent in Farol can list the sessions with farol sessions, wait for one and read what it said. With this on, it can also start a task in a new worktree with farol task, and type to another agent with farol send.",
                palette: p) {
                toggle($agents.agentControl)
            }
            Row(title: "Let Farol Voice control sessions",
                detail: "Farol Voice can go to a session, type to its agent and start tasks when you tell it to. Farol checks that it's really Farol Voice asking.",
                palette: p) {
                toggle($agents.voiceControl)
            }
        }

        GroupTitle(title: "When Farol opens", palette: p)
        Card(palette: p) {
            Row(title: "Resume agent conversations",
                detail: "Agents that were running when Farol quit pick up where they left off, in the same panes. Needs the agent connected above.",
                palette: p) {
                toggle($agents.resume)
            }
        }

        GroupTitle(title: "Notifications", palette: p)
        Card(palette: p) {
            if notificationsBlocked {
                Row(title: "macOS is blocking Farol's notifications",
                    detail: "Turn them on for Farol in System Settings, under Notifications.", palette: p) {
                    ShipButton(title: "Open System Settings", busy: false, palette: p) {
                        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension")!)
                    }
                }
            }
            Row(title: "When an agent is waiting for you", palette: p) { toggle($agents.notifyWaiting) }
            Row(title: "When an agent finishes", palette: p) { toggle($agents.notifyDone) }
            Row(title: "Waiting count on the Dock icon", palette: p) { toggle($agents.dockBadge) }
        }

        GroupTitle(title: "Outside Farol", palette: p)
        Card(palette: p) {
            Row(title: "In the menu bar", detail: "See agents working, waiting or done from any app, and jump to a session.", palette: p) {
                toggle($agents.menuBarStatus)
            }
            Row(title: "Status panel", detail: "A small black panel while agents are active. Hover it to see the sessions.", palette: p) {
                Picker("", selection: statusPanel) {
                    Text("Off").tag("off")
                    if NotchStatus.isAvailable { Text("At the notch").tag(NotchStatus.Place.notch.rawValue) }
                    Text("On the screen edge").tag(NotchStatus.Place.edge.rawValue)
                }
                .labelsHidden()
                .fixedSize()
                .hoverLift()
            }
        }

        GroupTitle(title: "New sessions", palette: p)
        Card(palette: p) {
            Row(title: "Start with", detail: "Typed into the shell of every new session, so you are back in the shell when it exits.", palette: p) {
                Picker("", selection: startPreset) {
                    Text("Shell").tag("")
                    ForEach(agentFolders, id: \.id) { Text($0.label).tag($0.command()) }
                    ForEach(customAgents, id: \.name) { Text($0.name).tag($0.command) }
                    Text("Custom").tag(Self.custom)
                }
                .labelsHidden()
                .fixedSize()
                .hoverLift()
            }
            if isCustomStart {
                Row(title: "Command", palette: p) {
                    TextField("For example aider", text: $agents.startCommand)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 220)
                }
            }
        }
        if let agentError {
            Text(agentError)
                .font(.system(size: 12))
                .foregroundStyle(.red)
                .padding(.top, 12)
        }
    }

    @ViewBuilder private func editorSection(_ p: Palette) -> some View {
        Heading(title: "Editor",
                detail: "Go to definition and find references with ⌘-click. A server only runs for the languages you turn on.",
                palette: p)
        GroupTitle(title: "Language servers", palette: p)
        Card(palette: p) {
            ForEach(LSP.servers, id: \.id) { serverRow($0, p) }
        }
        .onAppear { LanguageServers.shared.locateAll(then: showServers) }
        // An install ending turns its server on, and the row follows.
        .onReceive(NotificationCenter.default.publisher(for: LanguageServers.didChange)) { _ in showServers() }
    }

    private func showServers() {
        let shared = LanguageServers.shared
        enabledServers = Set(LSP.servers.filter(shared.isEnabled).map(\.id))
        servers = Dictionary(uniqueKeysWithValues: LSP.servers.compactMap { server in
            shared.isInstalled(server).map { _ in (server.id, shared.location(of: server)) }
        })
        installing = Set(LSP.servers.filter(shared.isInstalling).map(\.id))
        installErrors = Dictionary(uniqueKeysWithValues: LSP.servers.compactMap { server in shared.installError(server).map { (server.id, $0) } })
    }

    /// Each language on its own color, a tool's identity being what a tile's color carries.
    private func languageTile(_ server: LSP.Server) -> ToolTile {
        let (file, hex): (String, UInt32) = switch server.id {
        case "gopls": ("a.go", 0x00ADD8)
        case "vue": ("a.vue", 0x42B883)
        case "typescript-language-server": ("a.ts", 0x3178C6)
        case "pyright-langserver": ("a.py", 0x3776AB)
        case "rust-analyzer": ("a.rs", 0xCE412B)
        case "sourcekit-lsp": ("a.swift", 0xF05138)
        default: ("a.c", 0x00599C)
        }
        let color = Color(red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
        return ToolTile(file: file, color: color, size: 26)
    }

    /// The language first, since that's what you look for, and its server under it, with its switch, or how to get it.
    private func serverRow(_ server: LSP.Server, _ p: Palette) -> some View {
        let found = servers[server.id]
        let on = Binding(get: { enabledServers.contains(server.id) }, set: { on in
            if on { enabledServers.insert(server.id) } else { enabledServers.remove(server.id) }
            LanguageServers.shared.setEnabled(on, for: server)
        })
        // The server's command in the terminal's type, as Agents shows each agent's.
        return Row(title: server.language, detail: server.name, mono: true, icon: languageTile(server), palette: p) {
            switch found {
            case nil: ProgressView().controlSize(.mini)
            case .some(let path?): toggle(on).help((path as NSString).abbreviatingWithTildeInPath)
            case .some(nil) where installing.contains(server.id):
                ProgressView().controlSize(.mini).help("Installing \(server.name)")
            case .some(nil):
                if let error = installErrors[server.id] {
                    // The terminal shows the whole error, and takes a password if the install wants one.
                    HStack(spacing: 10) {
                        Text("Couldn't install").font(.system(size: 12)).foregroundStyle(p.muted).help(error)
                        ShipButton(title: "Install in Terminal", help: "Opens a terminal with: \(server.install)", busy: false, palette: p) {
                            runInTerminal(server.install)
                        }
                    }
                } else {
                    ShipButton(title: "Install", help: "Runs: \(server.install)", busy: false, palette: p) {
                        LanguageServers.shared.install(server)
                    }
                }
            }
        }
    }

    @ViewBuilder private func worktreesSection(_ p: Palette) -> some View {
        Heading(title: "Worktrees", detail: "Applies to new tasks and worktree sessions.", palette: p)

        GroupTitle(title: "New branches", first: true, palette: p)
        Card(palette: p) {
            Row(title: "Start from",
                detail: "Default branch fetches the remote's latest, so tasks start clean. Current branch stacks on what the repo has checked out.",
                palette: p) {
                Picker("", selection: $worktrees.startFromDefaultBranch) {
                    Text("Default branch").tag(true)
                    Text("Current branch").tag(false)
                }
                .labelsHidden()
                .fixedSize()
                .hoverLift()
            }
        }

        GroupTitle(title: "Local environment", palette: p)
        Card(palette: p) {
            Row(title: "Copy local environment files",
                detail: "Copies ignored .env files into each new worktree so projects can run immediately. Agents in the worktree can read their values.",
                palette: p) {
                toggle($worktrees.copyEnvironmentFiles)
            }
        }

        // Most people never find .farol/setup, and it lives in each repo, so this row points to it rather than holding a switch.
        GroupTitle(title: "Project scripts", palette: p)
        Card(palette: p) {
            Row(title: "Setup and teardown scripts",
                detail: "Commit .farol/setup to a repo to prepare each new worktree before the agent starts, like installing packages, and .farol/teardown to clean up when you remove it. Your agent can write them for you.",
                palette: p) {
                QuietLink(words: "How to write one", url: URL(string: "https://farol.sh/docs#worktree-setup")!, palette: p)
                    .font(.system(size: 12))
                    .fixedSize()
            }
        }
    }

    @ViewBuilder private func integrationsSection(_ p: Palette) -> some View {
        Heading(title: "Integrations", detail: "The services Farol works with, through their own command line tools.", palette: p)

        GroupTitle(title: "Pull requests",
                   detail: "Farol creates pull requests and shows their state through these tools. Without them it opens the new request page in your browser.",
                   first: true, palette: p)
        Card(palette: p) {
            ForEach(Forge.Kind.allCases, id: \.self) { toolRow($0, p) }
        }

        GroupTitle(title: "Tickets",
                   detail: "New Task lists your open Jira tickets and Linear issues, next to the open issues of a repo on GitHub. Picking one names the branch after it and hands the agent the ticket in full.",
                   palette: p)
        Card(palette: p) {
            Row(title: "Jira", detail: jiraDetail, icon: ToolTile(jira: 26), link: ("Jira CLI (jira)", Jira.docs), palette: p) {
                toolControl(jira, avatar: jiraAvatar, setup: Jira.setupCommand(from:), p)
            }
            if listsBoards {
                Row(title: "Tickets to list",
                    detail: "Your own open tickets, or everything open on a team's board. A scrum board lists its current sprint.",
                    palette: p) {
                    Picker("", selection: $jiraBoard) {
                        Text("Assigned to me").tag("")
                        Divider()
                        // The chosen board is listed before the others load, so the picker never shows a blank.
                        ForEach(jiraBoards.isEmpty ? [Jira.Board(line: jiraBoard)].compactMap { $0 } : jiraBoards, id: \.id) { board in
                            Text(board.name).tag(board.line)
                        }
                    }
                    .labelsHidden()
                    // The menu would grow as wide as the longest board's name and squeeze the words beside it.
                    .frame(width: 220)
                    .disabled(jira == nil)
                    .hoverLift()
                }
            }
            Row(title: "Linear", detail: linearDetail, icon: ToolTile(linear: 26), link: ("Linear CLI (linear)", Linear.docs), palette: p) {
                toolControl(linear, avatar: nil, setup: Linear.setupCommand(from:), p)
            }
        }
    }

    /// The board row is there while jira-cli is still being asked, when its config file says it is set up.
    /// Otherwise it would drop in under the Jira row a few seconds after the page opens.
    private var listsBoards: Bool {
        if case .connected = jira { return true }
        return jira == nil && Jira.isSetUp
    }

    private var linearDetail: String {
        switch linear {
        case nil: "Checking the Linear CLI (linear)…"
        case .connected: "Uses the Linear CLI (linear). It lists your open issues."
        case .loggedOut: "The Linear CLI (linear) is installed. Log in to use it with Farol. It keeps your API key in the Keychain."
        case .missing: "Optional. Install the Linear CLI (linear) to use it with Farol."
        }
    }

    private var jiraDetail: String {
        switch jira {
        case nil: "Checking the Jira CLI (jira)…"
        case .connected: "Uses the Jira CLI (jira)."
        case .loggedOut: "The Jira CLI (jira) is installed. Set it up to use it with Farol. It reads your token from JIRA_API_TOKEN."
        case .missing: "Optional. Install the Jira CLI (jira) to use it with Farol."
        }
    }

    private func toolRow(_ kind: Forge.Kind, _ p: Palette) -> some View {
        let state = tools[kind]
        // "the GitHub CLI (gh)": the name people know, and the command they would type.
        let cli = "the \(kind.name) CLI (\(kind.tool))"
        let detail = switch state {
        case nil: "Checking \(cli)…"
        case .connected: "Uses \(cli)."
        case .loggedOut: "\(cli.prefix(1).uppercased() + cli.dropFirst()) is installed. Log in to use it with Farol."
        case .missing: "Optional. Install \(cli) to use it with Farol."
        }
        return Row(title: kind.name, detail: detail, icon: ToolTile(kind: kind, size: 26),
                   link: ("\(kind.name) CLI (\(kind.tool))", kind.docs), palette: p) {
            toolControl(state, avatar: avatars[kind], setup: kind.setupCommand(from:), p)
        }
    }

    /// The right side of a tool's row: its account or state, and a button to set it up when it isn't.
    private func toolControl(_ state: Forge.ToolState?, avatar: URL?, setup: @escaping (Forge.ToolState) -> String,
                             _ p: Palette) -> some View {
        HStack(spacing: 12) {
            if let state {
                // Not logged in or not installed is fine for something optional, so only the button says it: no warning color.
                if case .connected(let account?) = state {
                    AccountPill(url: avatar, name: account, palette: p)
                } else if case .connected = state {
                    ConnectedLabel(palette: p)
                }
                if state == .missing || state == .loggedOut {
                    // The system's small button reads as switched off in a dark theme, and a filled one shouts for something optional.
                    ShipButton(title: state == .missing ? "Install" : "Log In",
                               help: "Opens a terminal with: \(setup(state))", busy: false, palette: p) {
                        runInTerminal(setup(state))
                    }
                }
            } else {
                // Asking the tool takes a moment, and an empty side would read as nothing found.
                ProgressView().controlSize(.mini)
            }
        }
    }

    private func agentRow(_ agent: AgentSetup, in folder: AgentFolder, _ p: Palette) -> some View {
        let state = setups[agent.id] ?? .disconnected
        // The folder tells accounts apart, so it shows only when an agent has more than one.
        let shared = agentFolders.filter { $0.kind == folder.kind }.count > 1
        // ponytail: looks only where installers put the command. One installed elsewhere, as with nvm, reads as not found and still connects.
        let path = folder.kind.executable.map { ($0 as NSString).abbreviatingWithTildeInPath }
        return Row(title: agent.name, subtitle: shared ? (folder.directory.path as NSString).abbreviatingWithTildeInPath : nil,
                   detail: path ?? "Not found", mono: path != nil, icon: ToolTile(agent: folder.kind, size: 26), palette: p) {
            switch state {
            case .connected:
                ConnectedPill(palette: p) { agentChange = AgentChange(agent: agent, connect: false) }
            case .outdated:
                HStack(spacing: 12) {
                    SetupState(state: state, palette: p)
                    ShipButton(title: "Update", busy: false, palette: p) { change(agent, connect: true) }
                }
            case .disconnected:
                HStack(spacing: 12) {
                    SetupState(state: state, palette: p)
                    ShipButton(title: "Connect", busy: false, palette: p) { agentChange = AgentChange(agent: agent, connect: true) }
                }
            }
        }
    }

    private func agentAlert(_ change: AgentChange) -> Alert {
        let agent = change.agent
        guard change.connect else {
            return Alert(
                title: Text("Disconnect \(agent.name)?"),
                message: Text(agent.disconnectMessage),
                primaryButton: .destructive(Text("Disconnect")) { self.change(agent, connect: false) },
                secondaryButton: .cancel())
        }
        return Alert(
            title: Text("Connect \(agent.name)?"),
            message: Text(agent.connectMessage),
            primaryButton: .default(Text("Connect")) { self.change(agent, connect: true) },
            secondaryButton: .cancel())
    }

    /// Off, or where the status panel shows. A notch choice on a Mac without one reads as the screen edge.
    private var statusPanel: Binding<String> {
        Binding(
            get: {
                guard agents.notchStatus else { return "off" }
                return agents.statusPanelPlace == NotchStatus.Place.notch.rawValue && !NotchStatus.isAvailable
                    ? NotchStatus.Place.edge.rawValue : agents.statusPanelPlace
            },
            set: { value in
                if value == "off" { return agents.notchStatus = false }
                agents.statusPanelPlace = value
                agents.notchStatus = true
            })
    }

    private static let custom = "custom"

    private var agentNames: [String] { AgentChoice.all(folders: agentFolders, custom: customAgents).map(\.label) }

    private var isCustomStart: Bool {
        !([""] + agentFolders.map { $0.command() } + customAgents.map(\.command)).contains(agents.startCommand)
    }

    /// The picker shows a preset, and "Custom" reveals a field for any other command.
    private var startPreset: Binding<String> {
        Binding(
            get: { isCustomStart ? Self.custom : agents.startCommand },
            set: { agents.startCommand = $0 == Self.custom ? (isCustomStart ? agents.startCommand : " ") : $0 })
    }

    private func toggle(_ value: Binding<Bool>) -> some View {
        SettingsSwitch(isOn: value, palette: state.palette)
    }

    private func refreshAgents() {
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            let blocked = settings.authorizationStatus == .denied
            DispatchQueue.main.async { notificationsBlocked = blocked }
        }
        agentFolders = AgentFolder.find()
        agentSetups = AgentSetup.all(folders: agentFolders)
        for agent in agentSetups { setups[agent.id] = agent.state() }
        guard section == .integrations else { return }
        DispatchQueue.global(qos: .userInitiated).async {
            let states = Dictionary(uniqueKeysWithValues: Forge.Kind.allCases.map { ($0, $0.toolState()) })
            DispatchQueue.main.async { tools = states }
            let jira = Jira.toolState()
            DispatchQueue.main.async { self.jira = jira }
            let linear = Linear.toolState()
            DispatchQueue.main.async { self.linear = linear }
            // After the states are on screen, since GitLab's picture takes another call to its server.
            var found: [Forge.Kind: URL] = [:]
            for (kind, state) in states {
                if case .connected(let account?) = state { found[kind] = kind.avatar(of: account) }
            }
            let avatars = found
            DispatchQueue.main.async { self.avatars = avatars }
            guard case .connected = jira else { return }
            let picture = Jira.avatar()
            DispatchQueue.main.async { jiraAvatar = picture }
            let boards = Jira.boards()
            DispatchQueue.main.async { jiraBoards = boards }
        }
    }

    private func change(_ agent: AgentSetup, connect: Bool) {
        do {
            try connect ? agent.connect() : agent.disconnect()
            agentError = nil
            // Asked here, while you are looking, rather than at the first notification when you are away.
            if connect {
                UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in
                    DispatchQueue.main.async { refreshAgents() }
                }
            }
        } catch {
            let path = (agent.file.path as NSString).abbreviatingWithTildeInPath
            agentError = "Could not update \(path): \(error.localizedDescription)"
        }
        refreshAgents()
    }

    private func serverDetail(_ server: Server) -> String {
        let state = remoteServers.state(of: server)
        let agents = state.sessions.count
        switch state.connection {
        case .connected: return "\(server.ssh) · \(agents == 1 ? "1 session" : "\(agents) sessions")"
        case .connecting: return "\(server.ssh) · connecting"
        case .offline: return "\(server.ssh) · can't be reached"
        }
    }

    @ViewBuilder private func remoteSection(_ p: Palette) -> some View {
        Heading(title: "Remote", detail: "Answer your agents from your phone when you are away from the Mac.", palette: p, beta: true)
        Card(palette: p) {
            Row(title: "Let a paired phone in",
                detail: "It sees your sessions and types into them, and shows the agents connected in Settings → Agents. The Mac has to stay on, since the agents run on it.",
                palette: p) {
                toggle($agents.remote)
            }
            if agents.remote {
                Row(title: "Keep the Mac awake for agents",
                    detail: "While an agent works or waits for you, the Mac does not go to sleep by itself. Using Farol from your phone counts as using the Mac, so it sleeps after its usual time once you put the phone away. Closing the lid still puts it to sleep.",
                    palette: p) {
                    toggle($agents.remoteKeepAwake)
                }
            }
        }
        if let problem = remote.problem {
            Text(problem).font(.system(size: 12)).foregroundStyle(p.waiting).padding(.top, 6)
        }
        // Not under the switch above: a server is reached from this Mac, whether or not a phone may come in.
        GroupTitle(title: "Servers", detail: "Machines running farol-host. Their agents show in the sidebar with their status.", palette: p)
        Card(palette: p) {
            ForEach(remoteServers.servers) { server in
                Row(title: server.name, detail: serverDetail(server), palette: p) {
                    HStack(spacing: 8) {
                        if remoteServers.state(of: server).connection == .offline {
                            ShipButton(title: "Retry", busy: false, palette: p) { serverCommands.retry(server) }
                        }
                        ShipButton(title: "Pair a phone", help: "Shows a code to scan from Farol on your phone, so it sees this server's agents too.",
                                   busy: false, palette: p) { serverCommands.pairPhone(server) }
                        ShipButton(title: "Remove", help: "The server stops letting this Mac in. Its agents keep running.", busy: false, palette: p) {
                            serverCommands.remove(server)
                        }
                    }
                }
            }
            Row(title: remoteServers.servers.isEmpty ? "Add a server" : "Add another server",
                detail: "Pick a host from your ssh config. Farol installs or updates farol-host there and lets this Mac in, in a terminal you can see.",
                palette: p) {
                ShipButton(title: "Add Server…", busy: false, palette: p, action: serverCommands.add)
            }
        }
        if agents.remote {
            GroupTitle(title: "Phones", palette: p)
            Card(palette: p) {
                ForEach(remote.devices, id: \.key) { device in
                    Row(title: device.name,
                        detail: remote.connected.contains(device.key) ? "Connected now" : "Not connected",
                        palette: p) {
                        ShipButton(title: "Remove", help: "It is cut off at once, and has to scan a new code to come back.", busy: false, palette: p) {
                            remote.remove(device)
                        }
                    }
                }
                // The app comes before the code, since the code is only read from inside it.
                Row(title: "Farol for iPhone", detail: "The app that scans the code and shows your sessions. Remote needs an iPhone for now.", palette: p) {
                    ShipButton(title: "Get the app", busy: false, palette: p) {
                        if let page = URL(string: RemoteBridge.iPhoneApp) { NSWorkspace.shared.open(page) }
                    }
                }
                Row(title: remote.devices.isEmpty ? "Pair your phone" : "Pair another phone",
                    detail: remote.offer == nil
                        ? "Shows a code to scan from the app. It works once, for two minutes."
                        : "Scan this from the app. Whoever scans it can type into your sessions, so show it to nobody else.",
                    palette: p) {
                    ShipButton(title: remote.offer == nil ? "Show code" : "Hide", busy: false, palette: p) {
                        remote.offer == nil ? remote.showOffer() : remote.hideOffer()
                    }
                }
            }
            if let link = remote.link, let code = Self.qrCode(link.absoluteString) {
                Image(nsImage: code)
                    .interpolation(.none)
                    .resizable()
                    .frame(width: 200, height: 200)
                    .padding(12)
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .padding(.vertical, 12)
            }

            GroupTitle(title: "Connection", palette: p)
            Card(palette: p) {
                let whose = remote.ownRelay == nil ? "Farol's relay" : remote.relayHost
                Row(title: remote.online ? "Connected through \(whose)" : "Not connected to \(whose)",
                    detail: relayDraft == nil
                        ? "The relay joins this Mac with your phone. Everything is encrypted between the two, so the relay cannot read it."
                        : "The address of a relay you run, like relay.example.com. Phones you already paired have to scan a new code after a change.",
                    palette: p) {
                    if let draft = relayDraft {
                        HStack(spacing: 8) {
                            TextField("relay.example.com", text: Binding(get: { draft }, set: { relayDraft = $0 }))
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 200)
                                .onSubmit(saveRelay)
                                // Escape leaves the relay as it was.
                                .onExitCommand { relayDraft = nil }
                            ShipButton(title: "Cancel", busy: false, palette: p) { relayDraft = nil }
                            ShipButton(title: "Use it", busy: false, palette: p, action: saveRelay)
                        }
                        // Without this the row squeezes the buttons until their titles are cut to dots.
                        .fixedSize()
                    } else if remote.ownRelay == nil {
                        ShipButton(title: "Use your own", help: "For a relay you run yourself.", busy: false, palette: p) { relayDraft = "" }
                    } else {
                        ShipButton(title: "Use Farol's", busy: false, palette: p) { remote.useRelay("") }
                    }
                }
            }
        }
    }

    /// An empty field changes nothing, so leaving it blank is the same as Cancel.
    private func saveRelay() {
        if let draft = relayDraft, !draft.trimmingCharacters(in: .whitespaces).isEmpty { remote.useRelay(draft) }
        relayDraft = nil
    }

    /// Black on white whatever the theme, since that is what a camera reads best.
    static func qrCode(_ text: String) -> NSImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        guard let output = filter.outputImage,
              let image = CIContext().createCGImage(output, from: output.extent) else { return nil }
        return NSImage(cgImage: image, size: NSSize(width: output.extent.width, height: output.extent.height))
    }

    @ViewBuilder private func shortcuts(_ p: Palette) -> some View {
        Heading(title: "Shortcuts", detail: "Standard terminal shortcuts, plus Farol's own for sessions.", palette: p)
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").font(.system(size: 11)).foregroundStyle(p.muted)
            TextField("Search shortcuts, like split or ⌘K", text: $shortcutQuery)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .focused($shortcutSearchFocused)
                .onKeyPress(.escape) {
                    shortcutQuery = ""
                    return .handled
                }
            if !shortcutQuery.isEmpty {
                CloseButton(help: "Clear", palette: p) { shortcutQuery = "" }
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 30)
        .background(p.surface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(p.line.opacity(0.7)))
        // Ready to type as the page opens, since looking one up is why you came.
        .onAppear { shortcutSearchFocused = true }
        let groups = Self.shortcutGroups(matching: shortcutQuery)
        if groups.isEmpty {
            Text("No shortcut matches “\(shortcutQuery)”.")
                .font(.system(size: 13))
                .foregroundStyle(p.muted)
                .padding(.top, 20)
        }
        ForEach(groups, id: \.title) { group in
            GroupTitle(title: group.title, palette: p)
            Card(palette: p) {
                ForEach(group.items, id: \.action) { item in
                    Row(title: item.action, palette: p) {
                        HStack(spacing: 4) {
                            ForEach(item.keys, id: \.self) { Keycap(keys: $0, palette: p) }
                        }
                    }
                }
            }
        }
        Text("Rebind the terminal, pane and session ones in the config file, for example keybind = cmd+shift+enter=toggle_split_zoom. Farol's own, like New Task and the panels, are fixed.")
            .font(.system(size: 12))
            .foregroundStyle(p.muted)
            .padding(.top, 20)
    }

    @ViewBuilder private func about(_ p: Palette) -> some View {
        VStack(spacing: 0) {
            if let image = (AppIcon(rawValue: appIcon) ?? .default).image {
                Image(nsImage: image).resizable().interpolation(.high).frame(width: 112, height: 112)
            }
            Text("Farol")
                .font(.system(size: 26, weight: .semibold))
                .padding(.top, 8)
            Text("A terminal for working with agents.")
                .font(.system(size: 13))
                .foregroundStyle(p.muted)
                .padding(.top, 4)

            Button {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(Self.version, forType: .string)
                versionCopied = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { versionCopied = false }
            } label: {
                HStack(spacing: 6) {
                    Text("Version \(Self.version)").font(.system(size: 12, design: .monospaced))
                    Image(systemName: versionCopied ? "checkmark" : "doc.on.doc").font(.system(size: 11))
                }
                .foregroundStyle(p.muted)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(p.raised, in: RoundedRectangle(cornerRadius: 6))
            }
            .buttonStyle(.plain)
            .onClickableHover { _ in }
            .hoverTip("Copy the version")
            .padding(.top, 20)

            if let version = updates.available {
                Button("Farol \(version) is available. Install it.", action: updates.install)
                    .buttonStyle(.link)
                    .font(.system(size: 12))
                    .tint(p.text)
                    .onClickableHover { _ in }
                    .padding(.top, 10)
            }

            HStack(spacing: 18) {
                link("GitHub", Self.repo)
                link("Changelog", Self.repo + "/blob/main/CHANGELOG.md")
                link("Report an issue", Self.repo + "/issues/new")
            }
            .font(.system(size: 13))
            .padding(.top, 24)

            // The string literal is read as Markdown, so snowztech becomes a quiet link in the same line.
            Text("Built on libghostty. © 2026 Lucas Neves Pereira, [snowztech](https://github.com/snowztech)")
                .font(.system(size: 11))
                .foregroundStyle(p.muted.opacity(0.8))
                .tint(p.muted)
                .padding(.top, 28)
        }
        .padding(40)
    }

    private func link(_ title: String, _ url: String) -> some View {
        Link(title, destination: URL(string: url)!)
            .foregroundStyle(state.palette.text)
            .onClickableHover { _ in }
    }

    private static let repo = "https://github.com/snowztech/farol"

    /// Set by scripts/bundle.sh from the latest git tag.
    private static let version = Bundle.main.object(forInfoDictionaryKey: "FarolVersion") as? String ?? "dev"

    private struct ShortcutGroup {
        let title: String
        let items: [(action: String, keys: [String])]
    }

    /// Each word of the query is in the action, the group's title or the keys. A word like cmd or shift also finds its symbol.
    private static func shortcutGroups(matching query: String) -> [ShortcutGroup] {
        let symbols = ["cmd": "⌘", "command": "⌘", "shift": "⇧", "opt": "⌥", "option": "⌥", "alt": "⌥",
                       "ctrl": "⌃", "control": "⌃", "enter": "↩", "return": "↩"]
        let words = query.lowercased().split(whereSeparator: \.isWhitespace).map(String.init)
        guard !words.isEmpty else { return shortcutGroups }
        return shortcutGroups.compactMap { group in
            let items = group.items.filter { item in
                let text = "\(group.title) \(item.action) \(item.keys.joined(separator: " "))".lowercased()
                return words.allSatisfy { text.contains($0) || symbols[$0].map(text.contains) == true }
            }
            return items.isEmpty ? nil : ShortcutGroup(title: group.title, items: items)
        }
    }

    private static let shortcutGroups = [
        ShortcutGroup(title: "Sessions", items: [
            ("New task", ["⇧⌘N"]),
            ("New session", ["⌘T", "⌘N"]),
            ("New worktree session", ["⇧⌘T"]),
            ("Close pane or session", ["⌘W"]),
            ("Next agent that needs you", ["⌘J"]),
            ("Next and previous session", ["⇧⌘]", "⇧⌘["]),
            ("Go to session 1 to 9", ["⌘1…⌘9"]),
            ("Search sessions, files and folders", ["⌘P"]),
        ]),
        ShortcutGroup(title: "Panes", items: [
            ("Split right", ["⌘D"]),
            ("Split down", ["⇧⌘D"]),
            ("Next and previous pane", ["⌘]", "⌘["]),
            ("Move to the pane in a direction", ["⌥⌘ arrows"]),
            ("Resize the focused pane", ["⌃⌘ arrows"]),
            ("Make panes equal", ["⌃⌘="]),
            ("Zoom the focused pane or file", ["⇧⌘↩"]),
            ("Name the focused pane", ["⇧⌘R"]),
            ("Run a project command", ["⌥⌘K"]),
        ]),
        ShortcutGroup(title: "Find", items: [
            ("Find", ["⌘F"]),
            ("Next and previous match", ["⌘G", "⇧⌘G"]),
            ("Find the selected text", ["⌘E"]),
            ("Find in the files under the pane's folder", ["⇧⌘F"]),
            ("Next and previous search result", ["F4", "⇧F4"]),
            ("Close find", ["esc"]),
        ]),
        ShortcutGroup(title: "Editor", items: [
            ("Save the open file", ["⌘S"]),
            ("Close the file tab", ["⌘W"]),
            ("Next and previous file tab", ["⌃Tab", "⌃⇧Tab"]),
            ("Go to a line in the open file", ["⌘L"]),
            ("Cut or copy the line, with nothing selected", ["⌘X", "⌘C"]),
            ("Move the line or selection down or up", ["⌥↓", "⌥↑"]),
            ("Copy the line or selection below or above", ["⇧⌥↓", "⇧⌥↑"]),
            ("Delete the line", ["⇧⌘K"]),
            ("Comment or uncomment the lines", ["⌘/"]),
            ("Indent or outdent the lines", ["Tab", "⇧Tab"]),
            ("Send the selected lines to the agent", ["⇧⌘L"]),
            ("Next and previous problem (with its language server on)", ["F8", "⇧F8"]),
            ("Go to a definition, or list references from one (with its language server on)", ["⌘ click"]),
            ("Back and forward between the places you jumped to, or the mouse's side buttons", ["⌃⌘←", "⌃⌘→"]),
            ("Bigger, smaller, or back to the size in settings, for the editor and the review's diff", ["⌘+", "⌘−", "⌘0"]),
        ]),
        ShortcutGroup(title: "Terminal", items: [
            ("Copy, paste, select all", ["⌘C", "⌘V", "⌘A"]),
            ("Clear the screen", ["⌘K"]),
            ("Bigger, smaller, reset text", ["⌘+", "⌘−", "⌘0"]),
            ("Previous and next prompt", ["⌘↑", "⌘↓"]),
            ("Scroll to top and bottom", ["⌘Home", "⌘End"]),
            ("Scroll a page", ["⌘Page Up", "⌘Page Down"]),
            ("Start and end of line", ["⌘←", "⌘→"]),
            ("Previous and next word", ["⌥←", "⌥→"]),
            ("Delete to start of line", ["⌘⌫"]),
        ]),
        ShortcutGroup(title: "Window", items: [
            ("Toggle sidebar", ["⌘B"]),
            ("Toggle files", ["⇧⌘E"]),
            ("Review changes", ["⌥⌘R"]),
            ("Expand the review, hiding the terminal", ["⌥⌘↩"]),
            ("Commit", ["⌥⌘C"]),
            ("Push", ["⌥⌘P"]),
            ("Git graph", ["⌥⌘G"]),
            ("Resolve conflicts", ["⌥⌘M"]),
            ("Full screen", ["⌃⌘F", "⌘↩"]),
            ("Settings", ["⌘,"]),
            ("Reload configuration", ["⇧⌘,"]),
            ("Farol Inspector", ["⌥⌘I"]),
            ("Quit", ["⌘Q"]),
        ]),
        ShortcutGroup(title: "Conflicts", items: [
            ("Next and previous change to decide", ["⌥↓", "⌥↑"]),
            ("Accept yours or incoming for the whole file", ["⌃⌘←", "⌃⌘→"]),
            ("Mark the file resolved", ["⌘S"]),
            ("Continue once every file is resolved", ["⌘↩"]),
            ("Back to the terminal", ["esc"]),
        ]),
    ]
}

private struct Heading: View {
    let title: String
    let detail: String?
    let palette: Palette
    var beta = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .center, spacing: 10) {
                // The section's tile from the list on the left, so the page carries its color.
                if let section = SettingsPage.Section(rawValue: title) {
                    Tile(color: section.tint(palette), size: 28) {
                        Image(systemName: section.symbol).font(.system(size: 15, weight: .bold))
                    }
                }
                Text(title).font(.system(size: 20, weight: .semibold))
                if beta { Badge(text: "Beta", palette: palette) }
            }
            if let detail {
                Text(detail).font(.system(size: 13)).foregroundStyle(palette.muted)
            }
        }
        .padding(.bottom, 20)
    }
}

private struct Row<Control: View>: View {
    let title: String
    /// Muted after the title, like the folder of one of several accounts.
    var subtitle: String? = nil
    var detail: String? = nil
    /// The detail is a path or a command, set in the terminal's kind of type.
    var mono = false
    var icon: ToolTile? = nil
    /// Words of the detail that open a page, like a tool's name and its documentation.
    var link: (words: String, url: String)? = nil
    let palette: Palette
    @ViewBuilder let control: Control

    var body: some View {
        // Side by side while the words keep a readable width, else the control goes under them.
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: 24) {
                words.frame(minWidth: 220, idealWidth: 220, maxWidth: .infinity, alignment: .leading)
                control
            }
            VStack(alignment: .leading, spacing: 8) {
                words
                control
            }
        }
        .padding(.vertical, 10)
        .overlay(alignment: .bottom) { Rectangle().fill(palette.line).frame(height: 1) }
    }

    private var words: some View {
        HStack(spacing: 10) {
            if let icon { icon }
            text
        }
    }

    private var text: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Text(title).font(.system(size: 13))
                if let subtitle { Text(subtitle).font(.system(size: 12)).foregroundStyle(palette.muted) }
            }
            if let detail {
                // The link is a view of its own between the words around it. Inside one text it couldn't tell when it is hovered.
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    if let link, let url = URL(string: link.url), let words = detail.range(of: link.words) {
                        Text(detail[..<words.lowerBound])
                        QuietLink(words: link.words, url: url, palette: palette)
                        Text(detail[words.upperBound...])
                    } else {
                        Text(detail)
                    }
                }
                .font(.system(size: 12, design: mono ? .monospaced : .default))
                .foregroundStyle(palette.muted)
            }
        }
    }
}

/// Words that read as the text around them until the mouse is over them, then as a link.
private struct QuietLink: View {
    let words: String
    let url: URL
    let palette: Palette

    @State private var hovering = false

    var body: some View {
        Link(destination: url) {
            Text(words).underline(hovering).foregroundStyle(hovering ? palette.text : palette.muted)
        }
        .onClickableHover { hovering = $0 }
        .hoverTip(url.host ?? "")
    }
}

/// Rows that belong together, on one rounded card like System Settings. Each row's rule parts it from the next.
struct Card<Content: View>: View {
    let palette: Palette
    @ViewBuilder let content: Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        VStack(alignment: .leading, spacing: 0) { content }
            .padding(.horizontal, 14)
            // The last row's rule would sit on the card's own edge, so it is cut off.
            .padding(.bottom, -1)
            .background(palette.surface)
            .clipShape(shape)
            .overlay(shape.strokeBorder(palette.line.opacity(0.7)))
    }
}

/// In the text's color, well clear of the gray track a switch has when off, so on and off can't be mixed up. Brighter under the mouse.
private struct SettingsSwitch: View {
    @Binding var isOn: Bool
    let palette: Palette

    @State private var hovering = false

    var body: some View {
        Toggle("", isOn: $isOn).labelsHidden().toggleStyle(.switch).controlSize(.small)
            .tint(palette.text.opacity(hovering ? 0.85 : 0.7))
            .onClickableHover { hovering = $0 }
    }
}

/// macOS menus and steppers have no hover of their own, so a slight lift says the mouse is on one. A border around them looked boxed in.
private struct HoverLift: ViewModifier {
    @State private var hovering = false

    func body(content: Content) -> some View {
        content
            .brightness(hovering ? 0.06 : 0)
            .animation(.easeOut(duration: 0.12), value: hovering)
            .onClickableHover { hovering = $0 }
    }
}

extension View {
    fileprivate func hoverLift() -> some View { modifier(HoverLift()) }
}

/// A small heading between rows. Sentence case, a step above the rows, no rule of its own.
private struct GroupTitle: View {
    let title: String
    /// What the group is for, under its title, when its rows don't say it.
    var detail: String? = nil
    /// Right under the page's heading, whose own space below is enough. Every page's first section then sits as far from it.
    var first = false
    let palette: Palette

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.system(size: 12, weight: .semibold))
            if let detail { Text(detail).font(.system(size: 12)) }
        }
        .foregroundStyle(palette.muted)
        .padding(.top, first ? 0 : 22)
        .padding(.bottom, 8)
    }
}

/// "Connected" with a green dot, "Needs update" with a yellow one, or a muted "Not connected".
private struct SetupState: View {
    let state: AgentSetup.State
    let palette: Palette

    var body: some View {
        Badge(text: state == .connected ? "Connected" : state == .outdated ? "Needs update" : "Not connected",
              tint: state == .connected ? palette.done : state == .outdated ? palette.waiting : nil, dot: true, palette: palette)
    }
}

/// A connected agent, in the same badge as the other states. Disconnecting is rare, so it's behind a click on it, which asks first.
private struct ConnectedPill: View {
    let palette: Palette
    let disconnect: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: disconnect) {
            Badge(text: "Connected", tint: palette.done, dot: true, palette: palette)
                .overlay(Capsule().fill(palette.done.opacity(hovering ? 0.12 : 0)))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onClickableHover { hovering = $0 }
        .hoverTip("Disconnect…")
        .accessibilityLabel("Connected. Disconnect")
    }
}

/// "Add Agent…", or "Edit…" on an agent you added: a short form in a popover, so the page keeps one row for it.
/// Editing fills it in and offers Remove, so changing and taking away an agent are in the one place you look.
private struct AgentFormButton: View {
    var editing: CustomAgent? = nil
    /// Names already in the list, which another agent can't take.
    let taken: [String]
    /// The tasks for later that run on the agent being edited.
    var tasks: () -> [String] = { [] }
    let palette: Palette
    let save: (CustomAgent) -> Void
    var remove: (() -> Void)? = nil

    @State private var open = false
    @State private var name = ""
    @State private var command = ""
    @State private var using: [String] = []
    @FocusState private var focused: Bool

    private var agent: CustomAgent? {
        let agent = typed
        guard !agent.name.isEmpty, !agent.command.isEmpty, !isTaken else { return nil }
        return agent
    }

    private var isTaken: Bool {
        let wanted = name.trimmingCharacters(in: .whitespaces)
        return wanted != editing?.name && taken.contains(wanted)
    }

    var body: some View {
        ShipButton(title: editing == nil ? "Add Agent…" : "Edit…", busy: false, palette: palette) {
            name = editing?.name ?? ""
            command = editing?.command ?? ""
            using = tasks()
            open.toggle()
        }
        .popover(isPresented: $open, arrowEdge: .bottom) { form }
    }

    private var form: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(editing.map { "Edit \($0.name)" } ?? "Add an agent").font(.system(size: 13, weight: .semibold))
            field("Name", placeholder: "Amp", text: $name).focused($focused)
            field("Command", placeholder: "amp", text: $command, mono: true)
            if isTaken {
                Text("An agent is already called that.").font(.system(size: 11)).foregroundStyle(palette.waiting)
            }
            if !typed.command.isEmpty { preview }
            if !using.isEmpty {
                Text(using.count == 1
                    ? "The task \(using[0]) uses this agent. It follows a new name, and stops if you remove the agent."
                    : "The tasks \(ListFormatter.localizedString(byJoining: using)) use this agent. They follow a new name, and stop if you remove the agent.")
                    .font(.system(size: 11))
                    .foregroundStyle(palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 8) {
                if let remove {
                    ShipButton(title: "Remove", busy: false, palette: palette) {
                        open = false
                        remove()
                    }
                }
                Spacer(minLength: 0)
                ShipButton(title: "Cancel", busy: false, palette: palette) { open = false }
                ShipButton(title: editing == nil ? "Add" : "Save", busy: agent == nil, palette: palette, action: submit)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .font(.system(size: 12))
        .foregroundStyle(palette.text)
        .padding(12)
        .frame(width: 300)
        .background(palette.background)
        .onAppear { focused = true }
        .onExitCommand { open = false }
    }

    private var typed: CustomAgent {
        CustomAgent(name: name.trimmingCharacters(in: .whitespaces), command: command.trimmingCharacters(in: .whitespaces))
    }

    /// What a task will run, so where the prompt lands is seen, not explained. Then what Farol will know of it.
    private var preview: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("A new task runs").foregroundStyle(palette.muted)
            Text(typed.preview(task: "Fix the login bug"))
                .font(.system(size: 11, design: .monospaced))
                .textSelection(.enabled)
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 6).fill(palette.surface))
            Text("Prompt in the wrong place? Write $FAROL_TASK where it goes.").foregroundStyle(palette.muted)
            Text(typed.kind.map { "It reports working, waiting and done like \($0.title), once that's connected above." }
                ?? "Its dot turns yellow only when it rings the terminal bell.")
                .foregroundStyle(palette.muted)
        }
        .font(.system(size: 11))
        .fixedSize(horizontal: false, vertical: true)
    }

    private func field(_ label: String, placeholder: String, text: Binding<String>, mono: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.system(size: 11)).foregroundStyle(palette.muted)
            TextField(placeholder, text: text)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 12, design: mono ? .monospaced : .default))
                .onSubmit(submit)
        }
    }

    private func submit() {
        guard let agent else { return NSSound.beep() }
        save(agent)
        open = false
    }
}

/// The connected account as one thing: its picture with a green dot on the corner, then its name.
/// The dot stands for "Connected", which the other states spell out since they have no account to show.
private struct AccountPill: View {
    let url: URL?
    let name: String
    let palette: Palette

    var body: some View {
        HStack(spacing: 7) {
            Avatar(url: url, name: name, palette: palette)
                .overlay(alignment: .bottomTrailing) {
                    Circle().fill(palette.done)
                        .frame(width: 7, height: 7)
                        // A ring in the pill's color, so the dot reads as sitting on the picture.
                        .overlay(Circle().strokeBorder(palette.surface, lineWidth: 2).padding(-2))
                        .offset(x: 2, y: 2)
                }
            Text(name).font(.system(size: 12, weight: .medium))
        }
        .padding(.leading, 3)
        .padding(.trailing, 9)
        .frame(height: 24)
        .background(palette.muted.opacity(0.12), in: Capsule())
        .hoverTip("Connected")
    }
}

/// An account's picture. The slot keeps its size and shows the name's first letter until the picture is there, so the row never shifts.
private struct Avatar: View {
    private static let cache = NSCache<NSURL, NSImage>()
    private static let size: CGFloat = 18

    let url: URL?
    let name: String
    let palette: Palette

    @State private var image: NSImage?

    var body: some View {
        ZStack {
            Circle().fill(palette.line)
            Text(name.prefix(1).uppercased())
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(palette.muted)
            if let image {
                Image(nsImage: image).resizable().interpolation(.high).clipShape(Circle())
            }
        }
        .frame(width: Self.size, height: Self.size)
        .task(id: url) { await load() }
    }

    /// A picture loaded before shows at once, with no fade, when you come back to the page.
    private func load() async {
        guard let url else { return }
        if let known = Self.cache.object(forKey: url as NSURL) { return image = known }
        guard let (data, _) = try? await URLSession.shared.data(from: url), let loaded = NSImage(data: data) else { return }
        Self.cache.setObject(loaded, forKey: url as NSURL)
        withAnimation(.easeOut(duration: 0.15)) { image = loaded }
    }
}

/// "Connected" with a green dot, for a tool that doesn't say which account.
private struct ConnectedLabel: View {
    let palette: Palette

    var body: some View {
        Badge(text: "Connected", tint: palette.done, dot: true, palette: palette)
    }
}

/// Pinned under the settings sections, and styled like New task under the sessions.
private struct OpenConfigRow: View {
    let palette: Palette
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) { label }
            .buttonStyle(QuietPress())
            .onClickableHover { hovering = $0 }
    }

    private var label: some View {
        HStack(spacing: 8) {
            Image(systemName: "doc.text").font(.system(size: 12))
            Text("Open config file").font(.system(size: 13))
            Spacer(minLength: 0)
        }
        .foregroundStyle(hovering ? palette.text : palette.muted)
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: 6).fill(hovering ? palette.hover : .clear))
        .contentShape(Rectangle())
    }
}

private struct Keycap: View {
    let keys: String
    let palette: Palette

    var body: some View {
        Text(keys)
            .font(.system(size: 12, weight: .medium, design: .monospaced))
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(palette.raised, in: RoundedRectangle(cornerRadius: 6))
    }
}

private struct NavItem: View {
    let title: String
    let symbol: String
    let tint: Color
    let selected: Bool
    let palette: Palette
    let highlight: Namespace.ID
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Tile(color: tint) { Image(systemName: symbol).font(.system(size: 11, weight: .bold)) }
                Text(title)
                    .font(.system(size: 13, weight: selected ? .medium : .regular))
                    .foregroundStyle(selected ? palette.text : palette.text.opacity(0.85))
                Spacer()
            }
            .padding(.vertical, 5)
            .padding(.horizontal, 8)
            .background {
                let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
                if selected {
                    shape.fill(palette.selection).matchedGeometryEffect(id: "selection", in: highlight)
                } else {
                    shape.fill(hovering ? palette.hover : .clear)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(QuietPress())
        .onClickableHover { hovering = $0 }
    }
}
