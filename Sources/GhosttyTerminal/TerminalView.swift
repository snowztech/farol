import AppKit
import GhosttyKit

/// One libghostty surface. Ghostty renders into this view, we forward size, focus and input.
public final class TerminalView: NSView {
    private(set) var surface: ghostty_surface_t?

    // Events from the running program. All called on the main thread.
    public var onTitleChange: ((String) -> Void)?
    public var onWorkingDirectoryChange: ((String) -> Void)?
    public var onNotification: ((_ title: String, _ body: String) -> Void)?
    public var onBell: (() -> Void)?
    /// The program paused or resumed the progress it shows in the terminal. Antigravity pauses it while it asks you something.
    public var onProgressPause: ((Bool) -> Void)?
    /// A ⌘-clicked link or path, offered to the app first on the next main loop turn. Returns false to let the Mac open it.
    public var onOpenLink: ((String) -> Bool)?
    /// Asks the user to approve a clipboard access. Without it, such requests are denied.
    public var onClipboardRequest: ((ClipboardRequest, @escaping (Bool) -> Void) -> Void)?
    public var onClose: (() -> Void)?
    /// This terminal became the focused one, by click or keyboard.
    public var onFocus: (() -> Void)?

    /// Search started, from ⌘F or a key binding. The text is pre-filled, for example from ⌘E.
    public var onSearchStart: ((String) -> Void)?
    public var onSearchEnd: (() -> Void)?
    /// The selected match (0 based) and the match count, nil while unknown.
    public var onSearchResults: ((_ selected: Int?, _ total: Int?) -> Void)?
    private var searchSelected: Int?
    private var searchTotal: Int?

    /// The latest title and folder the program reported, kept so a pane regaining focus can show them.
    public private(set) var title = ""
    public private(set) var workingDirectory: String?
    /// A key binding asked for something only the app can do. Called on the next main loop turn.
    public var onRequest: ((TerminalRequest) -> Void)?

    /// True while a program other than the idle shell is running, so closing would kill it.
    public var hasRunningProcess: Bool {
        surface.map { ghostty_surface_needs_confirm_quit($0) } ?? false
    }

    /// The program in front, like `codex` while it runs or the shell at its prompt, and when it started.
    public var foregroundProgram: (name: String, started: Date)? {
        guard let info = foreground else { return nil }
        let start = info.kp_proc.p_un.__p_starttime
        return (Self.name(of: info), Date(timeIntervalSince1970: TimeInterval(start.tv_sec) + TimeInterval(start.tv_usec) / 1_000_000))
    }

    /// A program the shell started is in front, rather than the shell at its prompt.
    /// Asks the process tree, since `hasRunningProcess` can stay true at the prompt after a program like Codex exits.
    public var runsProgram: Bool {
        // The shell's parent is the app, or `login` when macOS starts it through that. A program's parent is the shell.
        guard let info = foreground, info.kp_eproc.e_ppid != getpid(), let parent = Self.process(info.kp_eproc.e_ppid) else { return false }
        return Self.name(of: parent) != "login"
    }

    /// The pane's first process, the app's own child. Everything the pane runs, in front or in the background, is under it.
    public var rootProcess: pid_t? {
        guard var info = foreground else { return nil }
        let app = getpid()
        // A few steps up: from what runs in front to the shell, then `login`.
        while info.kp_eproc.e_ppid != app {
            guard info.kp_eproc.e_ppid > 1, let parent = Self.process(info.kp_eproc.e_ppid) else { return nil }
            info = parent
        }
        return info.kp_proc.p_pid
    }

    private var foreground: kinfo_proc? {
        guard let surface else { return nil }
        let pid = ghostty_surface_foreground_pid(surface)
        return pid > 0 ? Self.process(pid_t(pid)) : nil
    }

    private static func process(_ pid: pid_t) -> kinfo_proc? {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var query: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
        guard sysctl(&query, 4, &info, &size, nil, 0) == 0, size > 0 else { return nil }
        return info
    }

    private static func name(of info: kinfo_proc) -> String {
        withUnsafeBytes(of: info.kp_proc.p_comm) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
    }

    private var cursor = NSCursor.iBeam

    /// Stable for the life of the terminal. The app hands it to the shell so the shell can report back.
    public let id: UUID

    /// `command` nil runs the user's login shell. `environment` is added to what the shell inherits.
    /// `input` is typed into the shell once it starts, so a command like "claude\n" runs and leaves the shell behind.
    public init(
        runtime: TerminalRuntime, workingDirectory: String? = nil, command: String? = nil,
        id: UUID = UUID(), environment: [String: String] = [:], input: String? = nil
    ) {
        self.id = id
        self.workingDirectory = workingDirectory
        super.init(frame: NSRect(x: 0, y: 0, width: 900, height: 600))
        registerForDraggedTypes([.fileURL, .string])

        var cfg = ghostty_surface_config_new()
        cfg.platform_tag = GHOSTTY_PLATFORM_MACOS
        cfg.platform = ghostty_platform_u(
            macos: ghostty_platform_macos_s(nsview: Unmanaged.passUnretained(self).toOpaque()))
        cfg.userdata = Unmanaged.passUnretained(self).toOpaque()
        cfg.scale_factor = Double(NSScreen.main?.backingScaleFactor ?? 2)
        cfg.context = GHOSTTY_SURFACE_CONTEXT_TAB

        // Ghostty copies what it needs during ghostty_surface_new, so these only live for the call.
        let strings = environment.flatMap { [strdup($0.key)!, strdup($0.value)!] }
        defer { strings.forEach { free($0) } }
        var variables = stride(from: 0, to: strings.count, by: 2).map {
            ghostty_env_var_s(key: strings[$0], value: strings[$0 + 1])
        }

        surface = workingDirectory.withOptionalCString { wd in
            command.withOptionalCString { cmd in
                input.withOptionalCString { typed in
                    variables.withUnsafeMutableBufferPointer { buffer in
                        cfg.working_directory = wd
                        cfg.command = cmd
                        cfg.initial_input = typed
                        cfg.env_vars = buffer.baseAddress
                        cfg.env_var_count = buffer.count
                        return ghostty_surface_new(runtime.app, &cfg)
                    }
                }
            }
        }

        // Each terminal picks its own theme for the scheme, so a `light:A,dark:B` one needs telling which.
        if let surface { ghostty_surface_set_color_scheme(surface, runtime.isDark ? GHOSTTY_COLOR_SCHEME_DARK : GHOSTTY_COLOR_SCHEME_LIGHT) }
        NotificationCenter.default.addObserver(self, selector: #selector(followColorScheme), name: TerminalRuntime.colorSchemeDidChange, object: runtime)

        addTrackingArea(NSTrackingArea(
            rect: .zero,
            options: [.mouseMoved, .cursorUpdate, .activeInKeyWindow, .inVisibleRect],
            owner: self))
        NotificationCenter.default.addObserver(self, selector: #selector(takeHeldSize), name: Self.sizeReleased, object: nil)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    deinit { close() }

    /// Ends the shell and frees what Ghostty holds: its threads, GPU buffers and scrollback.
    /// Closing a session calls this rather than waiting for deinit, since SwiftUI can keep a closed row, and this view with it, alive.
    public func close() {
        guard let surface else { return }
        self.surface = nil
        ghostty_surface_free(surface)
    }

    static func from(_ userdata: UnsafeMutableRawPointer) -> TerminalView {
        Unmanaged<TerminalView>.fromOpaque(userdata).takeUnretainedValue()
    }

    /// Hidden terminals keep running but stop rendering, so background sessions cost no GPU time.
    public func setVisible(_ visible: Bool) {
        isHidden = !visible
        if let surface { ghostty_surface_set_occlusion(surface, visible) }
        // Ghostty frees its buffers when occluded, but its layer redraws on any resize, bypassing that check.
        // Each layout pass would rebuild a full-size buffer for every hidden session.
        layer?.needsDisplayOnBoundsChange = visible
    }

    @objc private func followColorScheme(_ note: Notification) {
        guard let surface, let runtime = note.object as? TerminalRuntime else { return }
        ghostty_surface_set_color_scheme(surface, runtime.isDark ? GHOSTTY_COLOR_SCHEME_DARK : GHOSTTY_COLOR_SCHEME_LIGHT)
    }

    /// Runs on the main thread during ghostty_app_tick. C strings are only valid for this call.
    func handle(_ action: ghostty_action_s) -> Bool {
        switch action.tag {
        // Ghostty asks for the same config again after this terminal's color scheme changed, so it can pick the other theme.
        case GHOSTTY_ACTION_RELOAD_CONFIG where action.action.reload_config.soft:
            guard let surface, let app = ghostty_surface_app(surface), let runtime = TerminalRuntime.from(app) else { return false }
            ghostty_surface_update_config(surface, runtime.config)
        case GHOSTTY_ACTION_SET_TITLE:
            guard let title = action.action.set_title.title else { return false }
            self.title = String(cString: title)
            onTitleChange?(self.title)
        case GHOSTTY_ACTION_COMMAND_FINISHED:
            // The shell no longer retitles at its prompt, so a title the program left behind would stay for good.
            title = ""
            onTitleChange?(title)
        case GHOSTTY_ACTION_PWD:
            guard let pwd = action.action.pwd.pwd else { return false }
            workingDirectory = String(cString: pwd)
            onWorkingDirectoryChange?(workingDirectory!)
        case GHOSTTY_ACTION_DESKTOP_NOTIFICATION:
            let n = action.action.desktop_notification
            onNotification?(n.title.map { String(cString: $0) } ?? "", n.body.map { String(cString: $0) } ?? "")
        case GHOSTTY_ACTION_RING_BELL:
            onBell?()
        case GHOSTTY_ACTION_PROGRESS_REPORT:
            onProgressPause?(action.action.progress_report.state == GHOSTTY_PROGRESS_STATE_PAUSE)
        case GHOSTTY_ACTION_OPEN_URL:
            let link = action.action.open_url
            guard let ptr = link.url else { return false }
            let text = String(decoding: Data(bytes: ptr, count: Int(link.len)), as: UTF8.self)
            // On the next turn: Ghostty holds the surface while it reports the click, and a file pane taking focus now would wait on it forever.
            DispatchQueue.main.async { [weak self] in
                guard let self, onOpenLink?(text) != true else { return }
                open(text)
            }
        case GHOSTTY_ACTION_MOUSE_SHAPE:
            cursor = .ghostty(action.action.mouse_shape)
            if let window, bounds.contains(convert(window.mouseLocationOutsideOfEventStream, from: nil)) {
                cursor.set()
            }
        case GHOSTTY_ACTION_START_SEARCH:
            let needle = action.action.start_search.needle.map { String(cString: $0) } ?? ""
            DispatchQueue.main.async { self.onSearchStart?(needle) }
        case GHOSTTY_ACTION_END_SEARCH:
            searchSelected = nil
            searchTotal = nil
            DispatchQueue.main.async { self.onSearchEnd?() }
        case GHOSTTY_ACTION_SEARCH_TOTAL:
            let total = action.action.search_total.total
            searchTotal = total >= 0 ? Int(total) : nil
            onSearchResults?(searchSelected, searchTotal)
        case GHOSTTY_ACTION_SEARCH_SELECTED:
            let selected = action.action.search_selected.selected
            searchSelected = selected >= 0 ? Int(selected) : nil
            onSearchResults?(searchSelected, searchTotal)
        case GHOSTTY_ACTION_MOUSE_VISIBILITY:
            NSCursor.setHiddenUntilMouseMoves(action.action.mouse_visibility == GHOSTTY_MOUSE_HIDDEN)
        default:
            guard let request = TerminalRequest(action), let onRequest else { return false }
            // Requests like closing this session free the surface Ghostty is still calling from.
            DispatchQueue.main.async { onRequest(request) }
        }
        return true
    }

    public override func cursorUpdate(with event: NSEvent) {
        cursor.set()
    }

    /// Opens a clicked link. Anything without a scheme is treated as a file path.
    private func open(_ link: String) {
        let url = URL(string: link).flatMap { $0.scheme == nil ? nil : $0 } ?? URL(fileURLWithPath: link)
        NSWorkspace.shared.open(url)
    }

    // MARK: Edit menu

    @objc public func copy(_ sender: Any?) { perform("copy_to_clipboard") }
    @objc public func paste(_ sender: Any?) { perform("paste_from_clipboard") }
    @objc public override func selectAll(_ sender: Any?) { perform("select_all") }

    // MARK: Search

    public func startSearch() { perform("start_search") }
    public func searchSelection() { perform("search_selection") }

    /// The text selected in the pane, or nil without a selection.
    public var selectedText: String? {
        guard let surface, ghostty_surface_has_selection(surface) else { return nil }
        var text = ghostty_text_s()
        guard ghostty_surface_read_selection(surface, &text) else { return nil }
        defer { ghostty_surface_free_text(surface, &text) }
        return text.text.map { String(cString: $0) }
    }
    public func search(_ needle: String) { perform("search:\(needle)") }
    public func searchNext() { perform("navigate_search:next") }
    public func searchPrevious() { perform("navigate_search:previous") }
    public func endSearch() { perform("end_search") }

    private func perform(_ action: String) {
        guard let surface else { return }
        _ = ghostty_surface_binding_action(surface, action, UInt(action.utf8.count))
    }

    // MARK: Size and focus

    public override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        guard Self.holds == 0 else { return }
        resize()
    }

    /// The size in cells a phone gave the pane while it shows it, so programs draw for the phone.
    /// Ghostty draws the smaller grid in the pane's top left. Nil when the pane fills its view.
    public private(set) var phoneGrid: (cols: Int, rows: Int)?

    /// When someone on the Mac took the pane back from the phone. The phone has it again once it acts after this.
    public private(set) var tookBack = Date.distantPast

    public func fit(cols: Int, rows: Int) {
        guard phoneGrid?.cols != cols || phoneGrid?.rows != rows else { return }
        phoneGrid = (cols, rows)
        resize()
        superview?.needsLayout = true
    }

    public func unfit() {
        guard phoneGrid != nil else { return }
        phoneGrid = nil
        resize()
        superview?.needsLayout = true
    }

    public func takeBack() {
        tookBack = .now
        unfit()
    }

    private func resize() {
        guard let surface else { return }
        let px = convertToBacking(frame.size)
        var width = px.width, height = px.height
        if let grid = phoneGrid {
            // The cells and the padding around them as they are now, which a grid of the phone's size keeps. Never larger than the view.
            let now = ghostty_surface_size(surface)
            let cell = CGSize(width: CGFloat(now.cell_width_px), height: CGFloat(now.cell_height_px))
            let padding = CGSize(width: CGFloat(now.width_px) - CGFloat(now.columns) * cell.width,
                                 height: CGFloat(now.height_px) - CGFloat(now.rows) * cell.height)
            width = min(width, CGFloat(grid.cols) * cell.width + padding.width)
            height = min(height, CGFloat(grid.rows) * cell.height + padding.height)
        }
        ghostty_surface_set_size(surface, UInt32(width), UInt32(height))
    }

    /// While a panel slides, every terminal keeps its grid and takes the new size once the slide ends.
    /// Resizing on each frame makes a program like an agent redraw and rewrap its whole screen many times over.
    public static func holdSize() { holds += 1 }

    public static func releaseSize() {
        holds = max(holds - 1, 0)
        if holds == 0 { NotificationCenter.default.post(name: sizeReleased, object: nil) }
    }

    private static var holds = 0
    private static let sizeReleased = Notification.Name("TerminalView.sizeReleased")

    @objc private func takeHeldSize() { setFrameSize(frame.size) }

    /// Runs when the window moves to a screen with another pixel density, like Retina to an external monitor.
    public override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        guard let window else { return }
        let scale = window.backingScaleFactor
        // Ghostty renders at the new scale itself, so the layer must not be scaled again when composited.
        // Without this, text shrinks or grows by the ratio between the two screens.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer?.contentsScale = scale
        CATransaction.commit()

        guard let surface else { return }
        ghostty_surface_set_content_scale(surface, scale, scale)
        setFrameSize(frame.size)
    }

    /// Types text in as one paste, like a drop, so an agent's prompt gets it whole and waits for you to press Return.
    public func pasteText(_ text: String) {
        guard let surface, !text.isEmpty else { return }
        ghostty_surface_text(surface, text, UInt(text.utf8.count))
    }

    /// What the pane shows right now, as plain text without colors. Empty once the shell has gone.
    public var screenText: String { read(GHOSTTY_POINT_VIEWPORT) }

    private func read(_ tag: ghostty_point_tag_e) -> String {
        guard let surface else { return "" }
        let whole = ghostty_selection_s(
            top_left: ghostty_point_s(tag: tag, coord: GHOSTTY_POINT_COORD_TOP_LEFT, x: 0, y: 0),
            bottom_right: ghostty_point_s(tag: tag, coord: GHOSTTY_POINT_COORD_BOTTOM_RIGHT, x: 0, y: 0),
            rectangle: false)
        var text = ghostty_text_s()
        guard ghostty_surface_read_text(surface, whole, &text) else { return "" }
        defer { ghostty_surface_free_text(surface, &text) }
        return text.text.map { String(cString: $0) } ?? ""
    }

    /// What scrolled off the top of the screen, oldest first: at most the last `lines` lines and `bytes` bytes of it.
    /// It reads the whole scrollback, a few milliseconds for tens of thousands of lines, so it is for when someone asks and not for a timer.
    public func historyText(lines: Int = 2000, bytes: Int = 120_000) -> String {
        let all = read(GHOSTTY_POINT_SCREEN), shown = read(GHOSTTY_POINT_ACTIVE)
        let above = all.hasSuffix(shown) ? all.dropLast(shown.count) : Substring(all)
        var kept = above.split(separator: "\n", omittingEmptySubsequences: false).suffix(lines)
        var size = kept.reduce(0) { $0 + $1.utf8.count + 1 }
        while size > bytes, let first = kept.first {
            size -= first.utf8.count + 1
            kept = kept.dropFirst()
        }
        return kept.joined(separator: "\n")
    }

    /// The screen as VT sequences, with its size in cells, for a phone that draws the terminal itself.
    public var screenVT: (cols: Int, rows: Int, data: Data)? {
        guard let surface else { return nil }
        let size = ghostty_surface_size(surface)
        var text = ghostty_text_s()
        guard ghostty_surface_read_vt_screen(surface, &text) else { return nil }
        defer { ghostty_surface_free_text(surface, &text) }
        guard let bytes = text.text else { return nil }
        return (Int(size.columns), Int(size.rows), Data(bytes: bytes, count: Int(text.text_len)))
    }

    /// What scrolled off the top as VT sequences with their colors, oldest first: as many of the last `rows` as fit in `bytes`.
    /// Like `historyText`, it is for when someone asks.
    public func historyVT(rows: Int = 2000, bytes: Int) -> Data {
        guard let surface else { return Data() }
        // A row's size depends on its colors, so fewer are read until they fit.
        var rows = rows
        while rows > 0 {
            var text = ghostty_text_s()
            guard ghostty_surface_read_vt_history(surface, UInt32(rows), &text) else { return Data() }
            defer { ghostty_surface_free_text(surface, &text) }
            if text.text_len <= bytes, let pointer = text.text { return Data(bytes: pointer, count: Int(text.text_len)) }
            rows /= 2
        }
        return Data()
    }

    /// Starts the pane's tap, or starts it over, with the screen and up to `historyRows` rows above it as VT.
    /// What `tapRead` gives next follows that screen exactly, so a phone that draws both has the pane as it is, and keeps it so.
    public func tapStart(historyRows: Int) -> (cols: Int, rows: Int, history: Data, screen: Data)? {
        guard let surface else { return nil }
        var history = ghostty_text_s(), screen = ghostty_text_s()
        guard ghostty_surface_tap_start(surface, UInt32(historyRows), &history, &screen) else { return nil }
        defer {
            ghostty_surface_free_text(surface, &history)
            ghostty_surface_free_text(surface, &screen)
        }
        let size = ghostty_surface_size(surface)
        func data(_ text: ghostty_text_s) -> Data { text.text.map { Data(bytes: $0, count: Int(text.text_len)) } ?? Data() }
        return (Int(size.columns), Int(size.rows), data(history), data(screen))
    }

    public enum Tapped {
        case bytes(Data)
        case nothing
        /// The tap is closed or fell too far behind, and needs `tapStart` again.
        case lost
    }

    /// What the program wrote since the tap started or was last read.
    public func tapRead() -> Tapped {
        guard let surface else { return .lost }
        var text = ghostty_text_s()
        switch ghostty_surface_tap_read(surface, &text) {
        case 1:
            defer { ghostty_surface_free_text(surface, &text) }
            return text.text.map { .bytes(Data(bytes: $0, count: Int(text.text_len))) } ?? .nothing
        case 0: return .nothing
        default: return .lost
        }
    }

    public func tapStop() {
        if let surface { ghostty_surface_tap_stop(surface) }
    }

    /// The size in cells, which a tap's phone needs a new start for when it changes.
    public var cells: (cols: Int, rows: Int)? {
        guard let surface else { return nil }
        let size = ghostty_surface_size(surface)
        return (Int(size.columns), Int(size.rows))
    }

    /// Bytes straight to the program, as a keyboard sends them, already encoded for it. Not a paste, so nothing is bracketed.
    public func input(_ data: Data) {
        // Ghostty's `text` action writes them as they are, given in Zig's string syntax.
        perform("text:" + data.map { byte in
            let character = Character(UnicodeScalar(byte))
            return character.isASCII && (character.isLetter || character.isNumber) ? String(character) : String(format: "\\x%02x", byte)
        }.joined())
    }

    /// A key that isn't text.
    public enum Key: String {
        case enter, escape, tab, shiftTab, shiftLeft, up, down, left, right, backspace, interrupt
    }

    /// Types text as the keyboard would, one key after the other, where `pasteText` hands it over whole.
    public func type(_ text: String) {
        text.forEach { sendText(String($0)) }
    }

    /// Presses and releases a key, as the keyboard would, for a prompt that waits on Return or an arrow.
    public func press(_ key: Key) {
        guard let surface else { return }
        // The Mac's own key codes, with the text and the character each one carries when typed.
        let (code, typed, character): (UInt32, String?, UInt32) = switch key {
        case .enter: (36, "\r", 0x0D)
        case .escape: (53, "\u{1B}", 0x1B)
        case .tab: (48, "\t", 0x09)
        // Tab with Shift held, and no text, so the terminal sends the back-tab sequence a program like Claude Code reads.
        case .shiftTab: (48, nil, 0x09)
        // Codex opens the questions it asked while it works with it.
        case .shiftLeft: (123, nil, 0xF702)
        case .up: (126, nil, 0xF700)
        case .down: (125, nil, 0xF701)
        case .left: (123, nil, 0xF702)
        case .right: (124, nil, 0xF703)
        case .backspace: (51, nil, 0x7F)
        case .interrupt: (8, "c", 0x63)
        }
        var input = ghostty_input_key_s()
        input.keycode = code
        input.unshifted_codepoint = character
        if key == .interrupt { input.mods = GHOSTTY_MODS_CTRL }
        if key == .shiftTab || key == .shiftLeft { input.mods = GHOSTTY_MODS_SHIFT }
        for action in [GHOSTTY_ACTION_PRESS, GHOSTTY_ACTION_RELEASE] {
            input.action = action
            (action == GHOSTTY_ACTION_PRESS ? typed : nil).withOptionalCString { pointer in
                input.text = pointer
                _ = ghostty_surface_key(surface, input)
            }
        }
    }

    /// A letter with Control held, like Control-D, as the keyboard would send it. Nothing for anything but a to z.
    public func pressControl(_ letter: Character) {
        guard let surface, let code = Self.letterKeys[letter], let scalar = letter.unicodeScalars.first else { return }
        var input = ghostty_input_key_s()
        input.keycode = code
        input.unshifted_codepoint = scalar.value
        input.mods = GHOSTTY_MODS_CTRL
        for action in [GHOSTTY_ACTION_PRESS, GHOSTTY_ACTION_RELEASE] {
            input.action = action
            (action == GHOSTTY_ACTION_PRESS ? String(letter) : nil).withOptionalCString { pointer in
                input.text = pointer
                _ = ghostty_surface_key(surface, input)
            }
        }
    }

    /// The Mac's key code of each letter, where it is on a US keyboard.
    private static let letterKeys: [Character: UInt32] = [
        "a": 0, "b": 11, "c": 8, "d": 2, "e": 14, "f": 3, "g": 5, "h": 4, "i": 34, "j": 38, "k": 40, "l": 37, "m": 46,
        "n": 45, "o": 31, "p": 35, "q": 12, "r": 15, "s": 1, "t": 17, "u": 32, "v": 9, "w": 13, "x": 7, "y": 16, "z": 6,
    ]

    // MARK: Drops

    public override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        Clipboard.droppedText(in: sender.draggingPasteboard) == nil ? [] : .copy
    }

    /// Goes in as a paste, so a program that asks for bracketed paste, like an agent's prompt, gets it in one piece.
    public override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard let surface, let text = Clipboard.droppedText(in: sender.draggingPasteboard), !text.isEmpty else { return false }
        ghostty_surface_text(surface, text, UInt(text.utf8.count))
        // The drop came from another app, so typing should land here next.
        NSApp.activate(ignoringOtherApps: true)
        window?.makeFirstResponder(self)
        return true
    }

    public override var acceptsFirstResponder: Bool { true }

    public override func becomeFirstResponder() -> Bool {
        if let surface { ghostty_surface_set_focus(surface, true) }
        onFocus?()
        return true
    }

    public override func resignFirstResponder() -> Bool {
        if let surface { ghostty_surface_set_focus(surface, false) }
        return true
    }

    // MARK: Keyboard

    /// Text an input method is still composing, like a dead key waiting for its letter.
    var markedText = ""
    /// Collects text inserted while a key press is interpreted, so it goes out with that key.
    var keyTextAccumulator: [String]?

    public override func keyDown(with event: NSEvent) {
        guard let surface else { return }
        let action = event.isARepeat ? GHOSTTY_ACTION_REPEAT : GHOSTTY_ACTION_PRESS
        let translated = translationEvent(for: event, surface: surface)

        let wasComposing = !markedText.isEmpty
        keyTextAccumulator = []
        defer { keyTextAccumulator = nil }
        interpretKeyEvents([translated])
        syncPreedit(clearIfNeeded: wasComposing)

        let inserted = keyTextAccumulator ?? []
        if wasComposing && !inserted.isEmpty {
            // A composition just finished (´ then e gives é). Send the result, not this key.
            inserted.forEach(sendText)
        } else if !inserted.isEmpty {
            inserted.forEach { sendKey(event, translated, action, text: plainText($0, translated)) }
        } else {
            sendKey(event, translated, action, text: keyText(translated), composing: wasComposing || !markedText.isEmpty)
        }
    }

    public override func keyUp(with event: NSEvent) {
        sendKey(event, event, GHOSTTY_ACTION_RELEASE, text: nil)
    }

    /// Without this, keys the input system doesn't handle (arrows, ctrl+key) would beep.
    public override func doCommand(by selector: Selector) {}

    /// Applies Ghostty's modifier rules, such as `macos-option-as-alt`, before macOS turns the key into text.
    private func translationEvent(for event: NSEvent, surface: ghostty_surface_t) -> NSEvent {
        let allowed = ghostty_surface_key_translation_mods(surface, ghosttyMods(event.modifierFlags))
        var flags = event.modifierFlags
        for (flag, mod) in [(NSEvent.ModifierFlags.shift, GHOSTTY_MODS_SHIFT), (.control, GHOSTTY_MODS_CTRL),
                            (.option, GHOSTTY_MODS_ALT), (.command, GHOSTTY_MODS_SUPER)] {
            if allowed.rawValue & mod.rawValue != 0 { flags.insert(flag) } else { flags.remove(flag) }
        }
        guard flags != event.modifierFlags else { return event }
        return NSEvent.keyEvent(
            with: event.type, location: event.locationInWindow, modifierFlags: flags,
            timestamp: event.timestamp, windowNumber: event.windowNumber, context: nil,
            characters: event.characters(byApplyingModifiers: flags) ?? "",
            charactersIgnoringModifiers: event.charactersIgnoringModifiers ?? "",
            isARepeat: event.isARepeat, keyCode: event.keyCode) ?? event
    }

    private func sendKey(
        _ event: NSEvent, _ translated: NSEvent, _ action: ghostty_input_action_e,
        text: String?, composing: Bool = false
    ) {
        guard let surface else { return }
        var key = ghostty_input_key_s()
        key.action = action
        key.keycode = UInt32(event.keyCode)
        key.mods = ghosttyMods(event.modifierFlags)
        // Ctrl and Cmd never produce text on macOS, everything else might have.
        key.consumed_mods = ghosttyMods(translated.modifierFlags.subtracting([.control, .command]))
        key.composing = composing
        if let scalar = event.characters(byApplyingModifiers: [])?.unicodeScalars.first {
            key.unshifted_codepoint = scalar.value
        }
        text.withOptionalCString { ptr in
            key.text = ptr
            _ = ghostty_surface_key(surface, key)
        }
    }

    /// Text that isn't tied to a key: a finished composition, the emoji picker, dictation.
    func sendText(_ text: String) {
        guard let surface, !text.isEmpty else { return }
        var key = ghostty_input_key_s()
        key.action = GHOSTTY_ACTION_PRESS
        text.withCString { ptr in
            key.text = ptr
            _ = ghostty_surface_key(surface, key)
        }
    }

    /// Ghostty encodes control keys itself, so send the plain character and skip function keys.
    private func keyText(_ event: NSEvent) -> String? {
        guard let chars = event.characters else { return nil }
        return plainText(chars, event)
    }

    private func plainText(_ chars: String, _ event: NSEvent) -> String? {
        guard chars.count == 1, let scalar = chars.unicodeScalars.first else { return chars }
        if scalar.value < 0x20 {
            return event.characters(byApplyingModifiers: event.modifierFlags.subtracting(.control))
        }
        if (0xF700...0xF8FF).contains(scalar.value) { return nil }
        return chars
    }

    /// Shows the text being composed at the cursor, or clears it.
    func syncPreedit(clearIfNeeded: Bool = true) {
        guard let surface else { return }
        if !markedText.isEmpty {
            markedText.withCString { ghostty_surface_preedit(surface, $0, UInt(markedText.utf8.count)) }
        } else if clearIfNeeded {
            ghostty_surface_preedit(surface, nil, 0)
        }
    }

    // MARK: Mouse

    public override func mouseDown(with event: NSEvent) { mouseButton(event, GHOSTTY_MOUSE_PRESS, GHOSTTY_MOUSE_LEFT) }
    public override func mouseUp(with event: NSEvent) { mouseButton(event, GHOSTTY_MOUSE_RELEASE, GHOSTTY_MOUSE_LEFT) }
    /// A program that uses the mouse gets the click. Otherwise AppKit asks menu(for:) for the context menu.
    /// Shift keeps the click from the program, as in Ghostty, so the menu stays reachable in Claude Code or vim.
    public override func rightMouseDown(with event: NSEvent) {
        if event.modifierFlags.contains(.shift) {
            window?.makeFirstResponder(self)
            super.rightMouseDown(with: event)
        } else if !mouseButton(event, GHOSTTY_MOUSE_PRESS, GHOSTTY_MOUSE_RIGHT) {
            super.rightMouseDown(with: event)
        }
    }
    public override func rightMouseUp(with event: NSEvent) {
        if !event.modifierFlags.contains(.shift) { mouseButton(event, GHOSTTY_MOUSE_RELEASE, GHOSTTY_MOUSE_RIGHT) }
    }
    public override func mouseMoved(with event: NSEvent) { mousePos(event) }
    public override func mouseDragged(with event: NSEvent) { mousePos(event) }

    public override func scrollWheel(with event: NSEvent) {
        guard let surface else { return }
        var x = event.scrollingDeltaX
        var y = event.scrollingDeltaY
        // Bit 0 of scroll mods is "precision" (trackpad). Ghostty scales line vs pixel deltas.
        var mods: ghostty_input_scroll_mods_t = 0
        if event.hasPreciseScrollingDeltas {
            mods |= 1
            x *= 2
            y *= 2
        }
        ghostty_surface_mouse_scroll(surface, x, y, mods)
    }

    /// True when the program in the terminal took the click.
    @discardableResult
    private func mouseButton(_ event: NSEvent, _ state: ghostty_input_mouse_state_e, _ button: ghostty_input_mouse_button_e) -> Bool {
        guard let surface else { return false }
        if state == GHOSTTY_MOUSE_PRESS { window?.makeFirstResponder(self) }
        mousePos(event)
        return ghostty_surface_mouse_button(surface, state, button, ghosttyMods(event.modifierFlags))
    }

    /// Adds the app's own items, like naming or closing the pane, below the terminal's.
    public var onContextMenu: ((NSMenu) -> Void)?

    public override func menu(for event: NSEvent) -> NSMenu? {
        guard event.type == .rightMouseDown, let surface,
              event.modifierFlags.contains(.shift) || !ghostty_surface_mouse_captured(surface) else { return nil }
        let menu = NSMenu()
        let copy = menu.addItem(withTitle: "Copy", action: #selector(copy(_:)), keyEquivalent: "")
        copy.target = self
        copy.isEnabled = ghostty_surface_has_selection(surface)
        menu.addItem(withTitle: "Paste", action: #selector(paste(_:)), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Split Right", action: #selector(splitRight), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Split Down", action: #selector(splitDown), keyEquivalent: "").target = self
        onContextMenu?(menu)
        // Items above set isEnabled themselves.
        menu.autoenablesItems = false
        return menu
    }

    @objc private func splitRight() { perform("new_split:right") }
    @objc private func splitDown() { perform("new_split:down") }

    private func mousePos(_ event: NSEvent) {
        guard let surface else { return }
        let p = convert(event.locationInWindow, from: nil)
        // Ghostty's origin is top-left, AppKit's is bottom-left.
        ghostty_surface_mouse_pos(surface, p.x, frame.height - p.y, ghosttyMods(event.modifierFlags))
    }
}

private func ghosttyMods(_ flags: NSEvent.ModifierFlags) -> ghostty_input_mods_e {
    var m: UInt32 = GHOSTTY_MODS_NONE.rawValue
    if flags.contains(.shift) { m |= GHOSTTY_MODS_SHIFT.rawValue }
    if flags.contains(.control) { m |= GHOSTTY_MODS_CTRL.rawValue }
    if flags.contains(.option) { m |= GHOSTTY_MODS_ALT.rawValue }
    if flags.contains(.command) { m |= GHOSTTY_MODS_SUPER.rawValue }
    if flags.contains(.capsLock) { m |= GHOSTTY_MODS_CAPS.rawValue }
    return ghostty_input_mods_e(m)
}

private extension Optional where Wrapped == String {
    func withOptionalCString<R>(_ body: (UnsafePointer<CChar>?) -> R) -> R {
        switch self {
        case .some(let s): return s.withCString(body)
        case .none: return body(nil)
        }
    }
}
