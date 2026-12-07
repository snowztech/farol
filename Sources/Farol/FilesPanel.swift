import FarolCore
import SwiftUI

/// The folders you opened in the files panel and what they contain, kept up to date with the disk.
/// Folders are only read when opened, and nothing is watched while the panel is closed.
final class FileTree: ObservableObject {
    struct Row: Identifiable {
        let entry: Files.Entry
        let depth: Int
        let expanded: Bool
        let dimmed: Bool
        var id: String { entry.path }
    }

    @Published private(set) var root: String?
    @Published private(set) var rows: [Row] = []
    /// The file in view in the file pane, highlighted. A click on a row sets it too, before the pane catches up.
    @Published var selected: String?
    @Published private(set) var selection = Files.Selection()
    /// Set once the row of the file in view is in the list, so the panel can scroll to it.
    @Published private(set) var revealed: (path: String, token: UUID)?
    private var pendingReveal: String?
    /// A new file or folder being named: a row to type in, under the folder it goes in.
    @Published private(set) var draft: Draft?

    struct Draft: Equatable {
        let folder: String
        let directory: Bool
    }

    /// Open folders per root, so going back to a session finds its tree as you left it.
    private var expanded: [String: Set<String>] = [:]
    private var listings: [String: [Files.Entry]] = [:]
    private var ignored: Set<String> = []
    private var watcher: FolderWatcher?

    /// Shows another folder, or stops watching when `root` is nil.
    func show(_ root: String?) {
        let root = root.map { URL(fileURLWithPath: $0).resolvingSymlinksInPath().path }
        guard root != self.root || (root != nil && watcher == nil) else { return }
        watcher = nil
        self.root = root
        selected = nil
        selection = Files.Selection()
        listings = [:]
        ignored = []
        rows = []
        guard let root else { return }
        watcher = FolderWatcher(root) { [weak self] in self?.changed($0) }
        reload()
    }

    /// Highlights the file in view, opening the folders on the way to it so its row is there, and scrolling to it.
    /// A file outside the folder shown, or none, leaves nothing highlighted.
    func follow(_ path: String?) {
        guard let root, let path else {
            selected = nil
            pendingReveal = nil
            return
        }
        // Compared as the tree's rows spell them, which follow every link, since the folder may be reached through one.
        let file = Files.realPath(path)
        guard let folders = Files.folders(from: Files.realPath(root), to: file).map(Set.init) else {
            selected = nil
            pendingReveal = nil
            return
        }
        selected = file
        pendingReveal = file
        if folders.isSubset(of: expanded[root, default: []]) {
            revealIfListed()
        } else {
            expanded[root, default: []].formUnion(folders)
            rebuild()
        }
    }

    private func revealIfListed() {
        guard let path = pendingReveal, rows.contains(where: { $0.id == path }) else { return }
        pendingReveal = nil
        revealed = (path, UUID())
    }

    /// New File or New Folder in `folder`, which opens so the row to type in has a place.
    func startCreating(in folder: String, directory: Bool) {
        guard let root else { return }
        if folder != root { expanded[root, default: []].insert(folder) }
        draft = Draft(folder: folder, directory: directory)
        rebuild()
    }

    func cancelCreating() {
        draft = nil
    }

    /// Made: the folder it went in is read again, and a new folder opens. A new file opens in a tab, which the tree then follows.
    func created(_ path: String, directory: Bool) {
        guard let root, let draft else { return }
        self.draft = nil
        if directory { expanded[root, default: []].insert(path) }
        reload([draft.folder] + (directory ? [path] : []))
    }

    func toggle(_ folder: String) {
        guard let root else { return }
        if expanded[root, default: []].remove(folder) == nil { expanded[root, default: []].insert(folder) }
        rebuild()
    }

    /// Lists the root and every open folder again, and asks git what it ignores, off the main thread.
    private func reload(_ changed: [String]? = nil) {
        guard let root else { return }
        let folders = [root] + expanded[root, default: []].sorted()
        let stale = changed.map { Set($0) } ?? Set(folders)
        DispatchQueue.global(qos: .userInitiated).async {
            let fresh = Dictionary(uniqueKeysWithValues: folders.filter(stale.contains).map { ($0, Files.list($0)) })
            let ignored = Files.ignored(in: root)
            DispatchQueue.main.async { [weak self] in
                guard let self, self.root == root else { return }
                self.listings.merge(fresh) { $1 }
                self.ignored = ignored
                self.rebuild()
            }
        }
    }

    private func rebuild() {
        guard let root else { return }
        let open = expanded[root, default: []]
        let missing = open.filter { listings[$0] == nil }
        if !missing.isEmpty { return reload(Array(missing)) }
        var rows: [Row] = []
        func add(_ folder: String, depth: Int, dimmed: Bool) {
            for entry in listings[folder] ?? [] {
                let isOpen = entry.isDirectory && open.contains(entry.path)
                let dim = dimmed || entry.isHidden || ignored.contains(entry.path)
                rows.append(Row(entry: entry, depth: depth, expanded: isOpen, dimmed: dim))
                if isOpen { add(entry.path, depth: depth + 1, dimmed: dim) }
            }
        }
        add(root, depth: 0, dimmed: false)
        self.rows = rows
        selection.retainVisible(rows.map(\.id))
        revealIfListed()
    }

    /// Git touches .git at every shell prompt, so only a .gitignore edit asks git again.
    private func changed(_ paths: [String]) {
        let outsideGit = paths.filter { !$0.contains("/.git/") }
        let folders = Set(outsideGit.map { ($0 as NSString).deletingLastPathComponent })
        let shown = folders.filter { listings[$0] != nil }
        if !shown.isEmpty || outsideGit.contains(where: { $0.hasSuffix("/.gitignore") }) { reload(Array(shown)) }
    }

    func select(_ path: String, shift: Bool, command: Bool) {
        selection.click(path, in: rows.map(\.id), shift: shift, command: command)
    }

}

/// The tree of the session's folder, or Find in Files in its place.
struct FilesPanel: View {
    static let defaultWidth: CGFloat = 240

    @ObservedObject var tree: FileTree
    @ObservedObject var state: WindowState
    @ObservedObject var search: FindInFilesModel
    /// A line of nil opens the file at its top.
    let open: (String, Int?) -> Void
    /// A search result, which also marks every match in the file.
    let openMatch: (String, Int) -> Void
    let resize: (CGFloat) -> Void
    /// The magnifier: Find in Files in place of the tree.
    let startSearch: () -> Void

    @State private var dragStart: CGFloat?

    var body: some View {
        let p = state.palette
        VStack(alignment: .leading, spacing: 0) {
            header(p)
            if state.filesSearching {
                FindInFiles(model: search, state: state, open: openMatch)
            } else {
                tree(p)
            }
        }
        // Fixed width, so closing the panel clips it instead of reflowing every row.
        .frame(width: state.filesWidth, alignment: .leading)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(p.panel)
        .overlay(alignment: .trailing) { edge(p) }
    }

    /// The line between the panel and the terminal, wide enough to grab and drag.
    private func edge(_ p: Palette) -> some View {
        Rectangle().fill(p.boxed ? .clear : p.line).frame(width: 1)
            .frame(width: 7, alignment: .trailing)
            .contentShape(Rectangle())
            .onHover { inside in (inside ? NSCursor.resizeLeftRight : NSCursor.arrow).set() }
            .gesture(DragGesture(coordinateSpace: .global)
                .onChanged { drag in
                    let start = dragStart ?? state.filesWidth
                    dragStart = start
                    resize(start + drag.translation.width)
                }
                .onEnded { _ in dragStart = nil })
    }

    private func header(_ p: Palette) -> some View {
        // Sized like the review panel's header, so the panels read as one set and the magnifier sits in proportion.
        HStack(spacing: 4) {
            Text(tree.root.map { ($0 as NSString).lastPathComponent } ?? (state.remote ? "Not available over ssh" : ""))
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(tree.root == nil ? p.muted : p.text)
                .lineLimit(1)
            Spacer(minLength: 0)
            if let root = tree.root {
                OpenInButton(path: root, palette: p)
            }
            // Lit only while searching, like the gear while Settings shows. Clicked again, it goes back to the tree, as Esc does.
            IconButton(symbol: "magnifyingglass", help: state.filesSearching ? "Back to the files (esc)" : "Find in Files (⇧⌘F)",
                       active: state.filesSearching, palette: p) {
                if state.filesSearching { state.filesSearching = false } else { startSearch() }
            }
        }
        .padding(.leading, 14)
        .padding(.trailing, 8)
        .frame(height: 38)
    }

    private func tree(_ p: Palette) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 0) {
                        if let draft = tree.draft, draft.folder == tree.root { NewItemRow(draft: draft, depth: 0, tree: tree, palette: p, open: open) }
                        let selectedInOrder = tree.selection.orderedPaths(in: tree.rows.map(\.id))
                        let marked = tree.selection.paths
                        ForEach(Array(tree.rows.enumerated()), id: \.element.id) { index, row in
                            FileRow(row: row, active: row.id == tree.selected, marked: marked.contains(row.id),
                                    joinsAbove: index > 0 && marked.contains(tree.rows[index - 1].id),
                                    joinsBelow: index + 1 < tree.rows.count && marked.contains(tree.rows[index + 1].id),
                                    hasSelection: !marked.isEmpty,
                                    pathsToCopy: tree.selection.pathsForContext(row.id, orderedSelection: selectedInOrder),
                                    palette: p, create: { directory in
                                // In a folder, the new one goes inside it. On a file, beside it.
                                let folder = row.entry.isDirectory ? row.entry.path : (row.entry.path as NSString).deletingLastPathComponent
                                tree.startCreating(in: folder, directory: directory)
                            }) { shift, command in
                                tree.select(row.id, shift: shift, command: command)
                                guard !shift && !command else { return }
                                if row.entry.isDirectory {
                                    tree.toggle(row.entry.path)
                                } else {
                                    tree.selected = row.entry.path
                                    open(row.entry.path, nil)
                                }
                            }
                            if let draft = tree.draft, draft.folder == row.id {
                                NewItemRow(draft: draft, depth: row.depth + 1, tree: tree, palette: p, open: open)
                            }
                        }
                    }
                    .padding(.horizontal, 6)
                    .padding(.bottom, 8)
                    .themeScrollers()
                }
                // Anywhere in the tree that isn't a row, like the space below it, is the project itself: the same menu as a row, for its root.
                .contextMenu {
                    if let root = tree.root {
                        Button("New File…") { tree.startCreating(in: root, directory: false) }
                        Button("New Folder…") { tree.startCreating(in: root, directory: true) }
                        Divider()
                        OpenInItems(path: root)
                    }
                }
                // No anchor, so a row already in view stays where it is and only one out of view is brought in.
                .onChange(of: tree.revealed?.token) { _, _ in
                    if let path = tree.revealed?.path { proxy.scrollTo(path) }
                }
            }
        }
    }
}

private struct FileRow: View {
    let row: FileTree.Row
    let active: Bool
    let marked: Bool
    /// Selected rows next to each other read as one block, so only its outer corners are round.
    let joinsAbove: Bool
    let joinsBelow: Bool
    let hasSelection: Bool
    let pathsToCopy: [String]
    let palette: Palette
    /// New File or New Folder, true for a folder.
    let create: (Bool) -> Void
    let action: (Bool, Bool) -> Void

    @State private var hovering = false

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "chevron.right")
                .font(.system(size: 9, weight: .bold))
                .rotationEffect(.degrees(row.expanded ? 90 : 0))
                .frame(width: 10)
                .opacity(row.entry.isDirectory ? 1 : 0)
            FileIcon(path: row.entry.name, folder: row.entry.isDirectory)
                .font(.system(size: 11))
                .foregroundStyle(palette.muted)
                .frame(width: 15)
            Text(row.entry.name)
                .font(.system(size: 13))
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 0)
        }
        .foregroundStyle(row.dimmed ? palette.muted : palette.text)
        .padding(.leading, CGFloat(row.depth) * 14 + 4)
        .frame(height: 24)
        .background(background.fill(marked || (active && !hasSelection) ? palette.raised : hovering ? palette.hover : .clear))
        .contentShape(Rectangle())
        .onClickableHover { hovering = $0 }
        .onTapGesture {
            let flags = NSApp.currentEvent?.modifierFlags ?? []
            action(flags.contains(.shift), flags.contains(.command))
        }
        .contextMenu {
            Button("New File…") { create(false) }
            Button("New Folder…") { create(true) }
            Divider()
            Button(pathsToCopy.count > 1 ? "Copy Paths of \(pathsToCopy.count) Selected Items" : "Copy Path") {
                copy(pathsToCopy.count > 1 ? pathsToCopy.map(NewTask.shellQuoted).joined(separator: " ") : row.entry.path)
            }
            Divider()
            OpenInItems(path: row.entry.path)
        }
    }

    private var background: UnevenRoundedRectangle {
        let top: CGFloat = marked && joinsAbove ? 0 : 6
        let bottom: CGFloat = marked && joinsBelow ? 0 : 6
        return UnevenRoundedRectangle(topLeadingRadius: top, bottomLeadingRadius: bottom, bottomTrailingRadius: bottom, topTrailingRadius: top)
    }

    private func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}

/// The row a new file or folder is named in, where it will appear. Return makes it, Escape lets it go.
/// What's wrong with the name, like one already taken, shows under it rather than stopping you with an alert.
private struct NewItemRow: View {
    let draft: FileTree.Draft
    let depth: Int
    @ObservedObject var tree: FileTree
    let palette: Palette
    let open: (String, Int?) -> Void
    @State private var name = ""
    @State private var problem: String?
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 5) {
                Color.clear.frame(width: 10)
                FileIcon(path: name.isEmpty ? "a" : name, folder: draft.directory)
                    .font(.system(size: 11))
                    .foregroundStyle(palette.muted)
                    .frame(width: 15)
                TextField(draft.directory ? "Folder name" : "File name", text: $name)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .focused($focused)
                    .onSubmit(create)
                    .onExitCommand { tree.cancelCreating() }
                    .onChange(of: name) { _, _ in problem = nil }
                    .onChange(of: focused) { _, now in if !now, name.isEmpty { tree.cancelCreating() } }
            }
            .padding(.horizontal, 4)
            .frame(height: 24)
            .background(RoundedRectangle(cornerRadius: 6).strokeBorder(palette.line))
            if let problem {
                Text(problem).font(.system(size: 11)).foregroundStyle(palette.muted).padding(.leading, 34)
            }
        }
        .padding(.leading, CGFloat(depth) * 14 + 4)
        .onAppear { focused = true }
    }

    private func create() {
        if let problem = Files.problem(creating: name, in: draft.folder) { return self.problem = problem }
        do {
            let path = try Files.create(name, in: draft.folder, directory: draft.directory)
            tree.created(path, directory: draft.directory)
            if !draft.directory { open(path, nil) }
        } catch {
            problem = error.localizedDescription
        }
    }
}
