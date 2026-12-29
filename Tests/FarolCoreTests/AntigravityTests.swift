import Foundation
import Testing
@testable import FarolCore

@Test func antigravityStartsOpenOnATaskAndResumesItsConversation() {
    let agy = AgentFolder(kind: .agy, directory: URL(fileURLWithPath: "/h/.gemini/config"))
    // It refuses a bare prompt.
    #expect(agy.command(task: "Fix it") == "agy -i 'Fix it'")
    #expect(agy.resume("b00e") == "agy --conversation 'b00e'")
    #expect(AgentFolder(log: "/h/.gemini/antigravity-cli/brain/b00e/.system_generated/logs/transcript_full.jsonl") == agy)
}

@Test func antigravitysHookSitsBesideYoursInItsFile() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("agy-\(UUID().uuidString)")
    let plugin = AgentPlugin.agy(in: AgentFolder(kind: .agy, directory: folder))
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let yours = #"{"mine":{"Stop":[{"type":"command","command":"say done"}]}}"#
    try yours.write(to: plugin.file, atomically: true, encoding: .utf8)
    #expect(!plugin.isInstalled)

    try plugin.install()
    let entries = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: plugin.file)) as? [String: [String: Any]])
    #expect(Set(entries.keys) == ["mine", "farol"])
    #expect(plugin.isInstalled && plugin.isCurrent)
    let farol = try #require(entries["farol"])
    #expect(((farol["Stop"] as? [[String: Any]])?.first?["command"] as? String)?.hasSuffix("status done") == true)
    // Only tool events take a matcher, with their handlers under it.
    #expect((farol["PostToolUse"] as? [[String: Any]])?.first?["matcher"] as? String == ".*")

    try plugin.remove()
    #expect(try String(contentsOf: plugin.file, encoding: .utf8).contains("say done"))
    #expect(!plugin.isInstalled)
}

@Test func aSharedHooksFileThatIsNotJSONIsLeftAlone() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("agy-\(UUID().uuidString)")
    let plugin = AgentPlugin.agy(in: AgentFolder(kind: .agy, directory: folder))
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    try "{ half written".write(to: plugin.file, atomically: true, encoding: .utf8)
    #expect(throws: (any Error).self) { try plugin.install() }
    #expect(try String(contentsOf: plugin.file, encoding: .utf8) == "{ half written")
}

/// Inputs as Antigravity 1.6 sent them to hooks.
@Test func antigravitysHookInputGivesThePromptOnceAndTheConversation() {
    let first = #"{"hookEventName":"PreInvocation","invocationNum":0,"conversationId":"b00e","transcriptPath":"/h/t.jsonl","lastUserInput":"Fix the login bug"}"#
    let next = #"{"hookEventName":"PreInvocation","invocationNum":1,"conversationId":"b00e","transcriptPath":"/h/t.jsonl","lastUserInput":"Fix the login bug"}"#
    let message = StatusMessage(pane: "p", arguments: ["working"], hookInput: Data(first.utf8))
    #expect(message?.prompt == "Fix the login bug")
    #expect(message?.conversation == AgentConversation(id: "b00e", log: "/h/t.jsonl"))
    // Later calls in the same turn repeat it, and aren't a new prompt.
    #expect(StatusMessage(pane: "p", arguments: ["working"], hookInput: Data(next.utf8))?.prompt == nil)
}

/// Steps shaped like Antigravity 1.6's transcript_full.jsonl.
@Test func readsAnAntigravityConversation() throws {
    let lines = [
        #"{"step_index":0,"source":"USER_EXPLICIT","type":"USER_INPUT","status":"DONE","created_at":"2026-12-27T16:10:20Z","content":"<USER_REQUEST>\nRun the tests\n</USER_REQUEST>\n<ADDITIONAL_METADATA>\nThe current local time is: 2026-12-27T17:10:20+01:00.\n</ADDITIONAL_METADATA>"}"#,
        #"{"step_index":1,"source":"MODEL","type":"PLANNER_RESPONSE","status":"DONE","created_at":"2026-12-27T16:10:20Z","tool_calls":[{"name":"run_command","args":{"CommandLine":"npm test","toolSummary":"Run the tests"}}]}"#,
        #"{"step_index":2,"source":"MODEL","type":"GENERIC","status":"DONE","exit_code":1,"created_at":"2026-12-27T16:10:22Z","content":"Command exited with code 1."}"#,
        #"{"step_index":3,"source":"MODEL","type":"PLANNER_RESPONSE","status":"DONE","created_at":"2026-12-27T16:10:22Z","content":"One test fails."}"#,
    ]
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("agy-\(UUID().uuidString).jsonl")
    try (lines.joined(separator: "\n") + "\n").write(to: url, atomically: true, encoding: .utf8)
    let transcript = Transcript(url: url)
    #expect(transcript.refresh())
    let messages = transcript.messages
    #expect(messages.map(\.role) == [.you, .tool, .agent])
    #expect(messages[0].text == "Run the tests")
    #expect(messages[1].tool == "Bash" && messages[1].text == "Run the tests" && messages[1].detail == "npm test" && messages[1].outcome == .failed)
    #expect(messages[2].text == "One test fails.")
    #expect(Transcript.lastTurn(log: url.path) == ISO8601DateFormatter().date(from: "2026-12-27T16:10:22Z"))
}
