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
        case .custom(let agent): "custom:" + agent.name
        }
    }

    public var label: String {
        switch self {
        case .folder(let folder): folder.label
        case .custom(let agent): agent.name
        }
    }

    /// Nil for an agent added by its command, which Farol knows nothing else about.
    public var kind: AgentFolder.Kind? {
        if case .folder(let folder) = self { return folder.kind }
        return nil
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
    public static func choice(_ saved: String, in choices: [AgentChoice]) -> AgentChoice? {
        if let found = choices.first(where: { $0.id == saved }) { return found }
        let folders = choices.compactMap { if case .folder(let folder) = $0 { folder } else { nil } }
        return AgentFolder.choice(saved, in: folders).map(AgentChoice.folder) ?? choices.first
    }

    /// The one `name` stands for in `farol task --agent`: a kind like `claude`, a folder, or a label like `Claude Code (work)`.
    public static func named(_ name: String, in choices: [AgentChoice]) -> AgentChoice? {
        let wanted = name.lowercased()
        return choices.first { [$0.kind?.rawValue, $0.id.lowercased(), $0.label.lowercased()].contains(wanted) }
    }
}
