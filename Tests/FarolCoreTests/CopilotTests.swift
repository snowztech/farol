import Foundation
import Testing
@testable import FarolCore

private let copilot = AgentFolder(kind: .copilot, directory: URL(fileURLWithPath: "/h/.copilot"))

@Test func copilotStartsOpenOnATaskAndResumesItsSession() {
    // A bare prompt is answered once and Copilot quits, so a task needs -i.
    #expect(copilot.command(task: "Fix it") == "copilot -i 'Fix it'")
    #expect(copilot.taskCommand == "copilot -i \"$FAROL_TASK\"")
    #expect(copilot.resume("9a4b") == "copilot --resume='9a4b'")
    #expect(AgentFolder(log: "/h/.copilot/session-state/9a4b/events.jsonl") == copilot)
    let work = AgentFolder(kind: .copilot, directory: URL(fileURLWithPath: "/h/.copilot-work"))
    #expect(work.command() == "COPILOT_HOME='/h/.copilot-work' copilot")
}

@Test func copilotsHooksFileReportsEachState() throws {
    let plugin = AgentPlugin.copilot(in: copilot)
    #expect(plugin.file.path == "/h/.copilot/hooks/farol.json")
    let settings = try #require(try JSONSerialization.jsonObject(with: Data(plugin.text.utf8)) as? [String: Any])
    #expect(settings["version"] as? Int == 1)
    let hooks = try #require(settings["hooks"] as? [String: [[String: String]]])
    func status(_ event: String) -> String? { hooks[event]?.first?["bash"]?.components(separatedBy: "status ").last }
    #expect(status("UserPromptSubmit") == "working")
    #expect(status("Notification") == "waiting")
    #expect(hooks["Notification"]?.first?["matcher"] == "permission_prompt|elicitation_dialog")
    #expect(status("Stop") == "done")
    // It fires for tools that run without asking too, which would light the dot for nothing.
    #expect(hooks["PermissionRequest"] == nil)
    #expect(hooks.values.joined().allSatisfy { $0["bash"]?.hasPrefix("[ -z \"$FAROL_CLI\" ]") == true })
}

/// Inputs as Copilot CLI 1.0 sent them to hooks under Claude Code's event names.
@Test func copilotsHookInputGivesThePromptAndTheConversation() {
    let prompt = #"{"hook_event_name":"UserPromptSubmit","session_id":"9a4b","cwd":"/h/app","prompt":"Fix the login bug"}"#
    #expect(StatusMessage(pane: "p", arguments: ["working"], hookInput: Data(prompt.utf8))?.prompt == "Fix the login bug")
    let stop = #"{"hook_event_name":"Stop","session_id":"9a4b","cwd":"/h/app","transcript_path":"/h/.copilot/session-state/9a4b/events.jsonl","stop_reason":"end_turn"}"#
    #expect(StatusMessage(pane: "p", arguments: ["done"], hookInput: Data(stop.utf8))?.conversation
        == AgentConversation(id: "9a4b", log: "/h/.copilot/session-state/9a4b/events.jsonl"))
}

/// Records shaped like Copilot CLI 1.0's events.jsonl, with only the fields Farol reads and some it skips.
@Test func readsACopilotConversation() throws {
    let lines = [
        #"{"type":"session.start","data":{"sessionId":"9a4b","context":{"cwd":"/h/app"}},"id":"e1","timestamp":"2026-12-27T15:50:10.000Z"}"#,
        #"{"type":"session.model_change","data":{"newModel":"auto"},"id":"e2","timestamp":"2026-12-27T15:50:11.000Z"}"#,
        #"{"type":"user.message","data":{"content":"Run the tests","messageId":"m1"},"id":"e3","timestamp":"2026-12-27T15:50:12.000Z"}"#,
        #"{"type":"assistant.message","data":{"messageId":"m2","content":"","toolRequests":[{"toolCallId":"c1","name":"bash","arguments":{"command":"npm test","description":"Run the tests"}},{"toolCallId":"c2","name":"view","arguments":{"path":"/h/app/src/app.ts"}}]},"id":"e4","timestamp":"2026-12-27T15:50:13.000Z"}"#,
        #"{"type":"tool.execution_complete","data":{"toolCallId":"c1","success":false},"id":"e5","timestamp":"2026-12-27T15:50:14.000Z"}"#,
        #"{"type":"assistant.message","data":{"messageId":"m3","content":"One test fails.","toolRequests":[]},"id":"e6","timestamp":"2026-12-27T15:50:15.000Z"}"#,
    ]
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("copilot-\(UUID().uuidString).jsonl")
    try (lines.joined(separator: "\n") + "\n").write(to: url, atomically: true, encoding: .utf8)
    let transcript = Transcript(url: url)
    #expect(transcript.refresh())
    let messages = transcript.messages
    #expect(messages.map(\.role) == [.you, .tool, .tool, .agent])
    #expect(messages[0].text == "Run the tests")
    #expect(messages[1].tool == "Bash" && messages[1].detail == "npm test" && messages[1].outcome == .failed)
    #expect(messages[2].tool == "Read" && messages[2].text == "src/app.ts")
    #expect(messages[3].text == "One test fails.")
    #expect(Transcript.lastTurn(log: url.path) != nil)
}
