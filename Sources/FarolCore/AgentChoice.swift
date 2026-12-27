import Foundation

/// An agent Farol has no setup for, added in Settings → Agents by the command that starts it, like `gemini` or `aider`.
/// It shows as waiting when it rings the bell, and reports more if it runs `farol status`.
public struct CustomAgent: Codable, Hashable, Sendable {
    public var name: String
    public var command: String

    public init(name: String, command: String) {
        self.name = name
        self.command = command
    }

    /// The agent Farol knows that the command starts, like Claude Code for `claude --model opus`. It still reports through its own hooks.
    public var kind: AgentFolder.Kind? {
        let program = command.split(separator: " ").first { !$0.contains("=") }
        return program.flatMap { AgentFolder.Kind(rawValue: URL(fileURLWithPath: String($0)).lastPathComponent) }
    }

    /// What a new task runs, with `task` where it goes, shown while the command is typed.
    public func preview(task: String) -> String {
        let variable = "$" + NewTask.variable
        let quoted = "\"\(task)\""
        guard command.contains(variable) else { return command + " " + quoted }
        return command.replacingOccurrences(of: "\"\(variable)\"", with: quoted).replacingOccurrences(of: variable, with: quoted)
    }

    static let key = "agents.custom"

    public static func saved(in defaults: UserDefaults = .standard) -> [CustomAgent] {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode([CustomAgent].self, from: $0) } ?? []
    }

    public static func save(_ agents: [CustomAgent], in defaults: UserDefaults = .standard) {
        defaults.set(try? JSONEncoder().encode(agents), forKey: key)
    }
}

/// What a task or a new session starts: an agent Farol sets up, by its config folder, or one added by its command.
public enum AgentChoice: Hashable {
    case folder(AgentFolder)
    case custom(CustomAgent)

    public var id: String {
        switch self {
        case .folder(let folder): folder.id
        case .custom(let agent): Self.customPrefix + agent.name
        }
    }

    static let customPrefix = "custom:"

    /// The name of the added agent `saved` stands for, removed or not. Nil for one of Farol's.
    public static func customName(_ saved: String) -> String? {
        saved.hasPrefix(customPrefix) ? String(saved.dropFirst(customPrefix.count)) : nil
    }

    public var label: String {
        switch self {
        case .folder(let folder): folder.label
        case .custom(let agent): agent.name
        }
    }

    /// Nil for an added agent whose command starts none Farol knows.
    public var kind: AgentFolder.Kind? {
        switch self {
        case .folder(let folder): folder.kind
        case .custom(let agent): agent.kind
        }
    }

    /// As a task saves it. The default folder is saved as its kind, as older versions did.
    public var saved: String {
        if case .folder(let folder) = self, folder.isDefault { return folder.kind.rawValue }
        return id
    }

    /// Starts it plainly, as a new session does.
    public var command: String {
        switch self {
        case .folder(let folder): folder.command()
        case .custom(let agent): agent.command
        }
    }

    /// Starts it on the task in `$FAROL_TASK`. A command that names the variable puts the task there, like `gemini -i "$FAROL_TASK"`.
    /// Otherwise it goes last, where most agents take a first prompt.
    public var taskCommand: String {
        switch self {
        case .folder(let folder): return folder.taskCommand
        case .custom(let agent):
            let variable = "$" + NewTask.variable
            return agent.command.contains(variable) ? agent.command : agent.command + " \"\(variable)\""
        }
    }

    /// Starts it on `task` written into the command, for a prompt short enough to type.
    public func command(task: String) -> String {
        switch self {
        case .folder(let folder): return folder.command(task: task)
        case .custom(let agent):
            // Assigned on its own first: in `X=1 cmd "$X"` the shell expands $X before it sets it.
            let quoted = NewTask.shellQuoted(task)
            return agent.command.contains("$" + NewTask.variable) ? "\(NewTask.variable)=\(quoted) && \(agent.command)" : "\(agent.command) \(quoted)"
        }
    }

    /// Farol's agents first, then yours.
    public static func all(folders: [AgentFolder] = AgentFolder.find(), custom: [CustomAgent] = CustomAgent.saved()) -> [AgentChoice] {
        folders.map(AgentChoice.folder) + custom.map(AgentChoice.custom)
    }

    /// The agent saved as the last choice, or the first folder when it is gone, as `AgentFolder.choice` does.
    /// Nil for an added agent that was removed or renamed: another agent would run a task written for its flags or its tool.
    public static func choice(_ saved: String, in choices: [AgentChoice]) -> AgentChoice? {
        if let found = choices.first(where: { $0.id == saved }) { return found }
        if customName(saved) != nil { return nil }
        let folders = choices.compactMap { if case .folder(let folder) = $0 { folder } else { nil } }
        return AgentFolder.choice(saved, in: folders).map(AgentChoice.folder) ?? choices.first
    }

    /// The one `name` stands for in `farol task --agent`: a kind like `claude`, a folder, or a label like `Claude Code (work)`.
    public static func named(_ name: String, in choices: [AgentChoice]) -> AgentChoice? {
        let wanted = name.lowercased()
        return choices.first { [$0.kind?.rawValue, $0.id.lowercased(), $0.label.lowercased()].contains(wanted) }
    }
}
