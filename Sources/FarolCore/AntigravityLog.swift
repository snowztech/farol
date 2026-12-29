import Foundation

/// Antigravity's `transcript_full.jsonl`: one step per line, `{"step_index": 0, "type": "USER_INPUT", "content": "…"}`.
/// A tool's result is the step after its call, with an `exit_code` for a command.
final class AntigravityLog: AgentLog {
    private(set) var messages: [Transcript.Message] = []
    var revised: Set<String> = []
    /// The commands asked for by the last model step, waiting for the steps that ran them.
    private var running: [Int] = []

    func read(_ line: Data) -> Bool {
        guard let step = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any] else { return false }
        let id = "\(step["step_index"] as? Int ?? messages.count)"
        let content = step["content"] as? String ?? ""
        switch step["type"] as? String {
        case "USER_INPUT":
            running = []
            return add(Transcript.Message(id: id, role: .you, text: Self.request(in: content)))
        case "PLANNER_RESPONSE":
            var changed = add(Transcript.Message(id: id, role: .agent, text: content.trimmingCharacters(in: .whitespacesAndNewlines)))
            running = []
            for (index, call) in (step["tool_calls"] as? [[String: Any]] ?? []).enumerated() {
                running.append(messages.count)
                messages.append(Self.tool(call["name"] as? String ?? "tool", call["args"] as? [String: Any] ?? [:], id: "\(id).\(index)"))
                changed = true
            }
            return changed
        default:
            // A result, in the order its calls were made.
            guard !running.isEmpty else { return false }
            let place = running.removeFirst()
            guard let code = step["exit_code"] as? Int, code != 0 else { return false }
            messages[place].outcome = .failed
            revised.insert(messages[place].id)
            return true
        }
    }

    private func add(_ message: Transcript.Message) -> Bool {
        guard !message.text.isEmpty else { return false }
        messages.append(message)
        return true
    }

    /// What you typed, without the time and settings Antigravity sends along with it.
    static func request(in content: String) -> String {
        let words = content.firstMatch(of: #/<USER_REQUEST>\n?([\s\S]*?)\n?</USER_REQUEST>/#).map { String($0.1) } ?? content
        return words.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Its tools named as Claude Code names its own, so they read the same on the phone.
    static func tool(_ name: String, _ arguments: [String: Any], id: String) -> Transcript.Message {
        func string(_ key: String) -> String { arguments[key] as? String ?? "" }
        let summary = arguments["toolSummary"] as? String
        return switch name {
        case "run_command": ClaudeLog.tool("Bash", ["command": string("CommandLine"), "description": summary ?? ""], in: nil, id: id)
        default: Transcript.Message(id: id, role: .tool, text: summary ?? name, tool: name)
        }
    }
}
