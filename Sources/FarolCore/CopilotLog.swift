import Foundation

/// Copilot CLI's `events.jsonl`: one record per event, `{"type": "user.message", "data": {…}}`.
/// Its tool calls come with the assistant message that asks for them, and say how they went once they complete.
final class CopilotLog: AgentLog {
    private(set) var messages: [Transcript.Message] = []
    var revised: Set<String> = []
    private var folder: String?
    private var calls: [String: Int] = [:]

    func read(_ line: Data) -> Bool {
        guard let record = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any],
              let data = record["data"] as? [String: Any] else { return false }
        switch record["type"] as? String {
        case "session.start":
            folder = (data["context"] as? [String: Any])?["cwd"] as? String
            return false
        case "session.context_changed":
            folder = data["cwd"] as? String ?? folder
            return false
        case "user.message":
            return add(Transcript.Message(id: data["messageId"] as? String ?? UUID().uuidString, role: .you, text: Self.text(data["content"])))
        case "assistant.message":
            let id = data["messageId"] as? String ?? UUID().uuidString
            var changed = add(Transcript.Message(id: id, role: .agent, text: Self.text(data["content"])))
            for (index, request) in (data["toolRequests"] as? [[String: Any]] ?? []).enumerated() {
                let call = request["toolCallId"] as? String ?? "\(id).\(index)"
                calls[call] = messages.count
                messages.append(Self.tool(request["name"] as? String ?? "tool", request["arguments"], in: folder, id: call))
                changed = true
            }
            return changed
        case "tool.execution_complete":
            guard data["success"] as? Bool == false, let call = data["toolCallId"] as? String, let place = calls[call] else { return false }
            messages[place].outcome = .failed
            revised.insert(messages[place].id)
            return true
        default:
            return false
        }
    }

    private func add(_ message: Transcript.Message) -> Bool {
        guard !message.text.isEmpty else { return false }
        messages.append(message)
        return true
    }

    private static func text(_ content: Any?) -> String {
        (content as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Its tools named as Claude Code names its own, so they read the same on the phone. A patch is Codex's format.
    static func tool(_ name: String, _ arguments: Any?, in folder: String?, id: String) -> Transcript.Message {
        let fields = arguments as? [String: Any] ?? [:]
        func string(_ key: String) -> String { fields[key] as? String ?? "" }
        switch name {
        case "bash": return ClaudeLog.tool("Bash", ["command": string("command"), "description": string("description")], in: folder, id: id)
        case "view": return ClaudeLog.tool("Read", ["file_path": string("path")], in: folder, id: id)
        case "rg": return ClaudeLog.tool("Grep", ["pattern": string("pattern")], in: folder, id: id)
        case "glob": return ClaudeLog.tool("Glob", ["pattern": string("pattern")], in: folder, id: id)
        case "apply_patch":
            let input = arguments as? String ?? (try? JSONSerialization.data(withJSONObject: fields)).map { String(decoding: $0, as: UTF8.self) } ?? ""
            return CodexLog.tool(input, in: folder, id: id) ?? Transcript.Message(id: id, role: .tool, text: "A patch", tool: "Edit")
        default: return ClaudeLog.tool(name, fields, in: folder, id: id)
        }
    }
}
