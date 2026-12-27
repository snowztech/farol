import Foundation
import Testing
@testable import FarolCore

private let claude = AgentFolder(kind: .claude, directory: URL(fileURLWithPath: "/h/.claude"))
private let work = AgentFolder(kind: .claude, directory: URL(fileURLWithPath: "/h/.claude-work"))
private let gemini = CustomAgent(name: "Gemini", command: "gemini -i \"$FAROL_TASK\"")
private let aider = CustomAgent(name: "Aider", command: "aider --model sonnet")

@Test func aTaskReachesEachAgentWhereItTakesAFirstPrompt() {
    let opencode = AgentFolder(kind: .opencode, directory: URL(fileURLWithPath: "/h/.config/opencode"))
    #expect(AgentChoice.folder(claude).taskCommand == "claude \"$FAROL_TASK\"")
    #expect(AgentChoice.folder(work).taskCommand == "CLAUDE_CONFIG_DIR='/h/.claude-work' claude \"$FAROL_TASK\"")
    // A bare word is the project to open for OpenCode.
    #expect(AgentChoice.folder(opencode).taskCommand == "opencode --prompt \"$FAROL_TASK\"")
    #expect(AgentChoice.custom(gemini).taskCommand == "gemini -i \"$FAROL_TASK\"")
    #expect(AgentChoice.custom(aider).taskCommand == "aider --model sonnet \"$FAROL_TASK\"")
    #expect(AgentChoice.custom(aider).command == "aider --model sonnet")
}

@Test func aShortPromptIsWrittenIntoTheCommand() {
    #expect(AgentChoice.folder(claude).command(task: "Fix it") == "claude 'Fix it'")
    #expect(AgentChoice.custom(aider).command(task: "Fix it") == "aider --model sonnet 'Fix it'")
    #expect(AgentChoice.custom(gemini).command(task: "it's") == "FAROL_TASK='it'\\''s' && gemini -i \"$FAROL_TASK\"")
}

@Test func aSavedChoiceComesBackOrFallsBackToTheFirstFolder() {
    let choices = AgentChoice.all(folders: [claude, work], custom: [gemini, aider])
    #expect(choices.map(\.label) == ["Claude Code", "Claude Code (work)", "Gemini", "Aider"])
    #expect(AgentChoice.choice("custom:Aider", in: choices)?.label == "Aider")
    #expect(AgentChoice.choice("claude", in: choices)?.label == "Claude Code")
    #expect(AgentChoice.choice("/h/.claude-work", in: choices)?.label == "Claude Code (work)")
    #expect(AgentChoice.choice("custom:Removed", in: choices) == nil)
    #expect(AgentChoice.customName("custom:Removed") == "Removed" && AgentChoice.customName("claude") == nil)
    #expect(choices.map(\.saved) == ["claude", "/h/.claude-work", "custom:Gemini", "custom:Aider"])
    #expect(AgentChoice.choice("anything", in: AgentChoice.all(folders: [], custom: [aider]))?.label == "Aider")
}

@Test func farolTaskFindsAnAgentByKindFolderOrName() {
    let choices = AgentChoice.all(folders: [claude, work], custom: [gemini])
    #expect(AgentChoice.named("claude", in: choices)?.label == "Claude Code")
    #expect(AgentChoice.named("Claude Code (work)", in: choices)?.label == "Claude Code (work)")
    #expect(AgentChoice.named("gemini", in: choices)?.label == "Gemini")
    #expect(AgentChoice.named("amp", in: choices) == nil)
}

@Test func customAgentsAreKept() throws {
    let defaults = try #require(UserDefaults(suiteName: "farol-test-\(UUID().uuidString)"))
    #expect(CustomAgent.saved(in: defaults).isEmpty)
    CustomAgent.save([gemini, aider], in: defaults)
    #expect(CustomAgent.saved(in: defaults) == [gemini, aider])
}

@Test func aCommandThatStartsAKnownAgentIsThatAgent() {
    #expect(CustomAgent(name: "Opus", command: "claude --model opus").kind == .claude)
    #expect(CustomAgent(name: "Work", command: "CODEX_HOME=~/.codex-work /opt/homebrew/bin/codex").kind == .codex)
    #expect(AgentChoice.custom(CustomAgent(name: "Opus", command: "claude --model opus")).kind == .claude)
    #expect(gemini.kind == nil)
    #expect(CustomAgent(name: "Claudish", command: "claude-wrapper").kind == nil)
}

@Test func thePreviewShowsWhereTheTaskGoes() {
    #expect(aider.preview(task: "Fix it") == "aider --model sonnet \"Fix it\"")
    #expect(gemini.preview(task: "Fix it") == "gemini -i \"Fix it\"")
    #expect(CustomAgent(name: "Bare", command: "agent --prompt $FAROL_TASK").preview(task: "Fix it") == "agent --prompt \"Fix it\"")
}
