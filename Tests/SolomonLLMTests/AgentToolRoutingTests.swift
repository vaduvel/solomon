import Testing
@testable import SolomonLLM

@Suite struct AgentToolRoutingTests {

    @Test func coachRoutingInstructionsContainPremiumFlows() {
        let instructions = LLMAgentTool.systemInstructions()

        #expect(instructions.contains("run_coach_flow"))
        #expect(instructions.contains("flow=\"diagnostic\""))
        #expect(instructions.contains("flow=\"budget_review\""))
        #expect(instructions.contains("flow=\"daily_action\""))
        #expect(instructions.contains("flow=\"monthly_report\""))
        #expect(instructions.contains("get_data_coverage"))
    }

    @Test func allCoachToolsAreRegistered() {
        let expectedTools = [
            "get_financial_snapshot",
            "get_data_coverage",
            "analyze_budget",
            "detect_risk",
            "suggest_action",
            "education_tip",
            "monthly_report",
            "run_coach_flow"
        ]

        for tool in expectedTools {
            #expect(LLMAgentTool.isKnownTool(tool), "Missing registered tool: \(tool)")
        }
    }

    @Test func parserAcceptsCoachFlowToolCallsForUserScenarios() throws {
        let scenarios: [(userIntent: String, llmOutput: String, expectedFlow: String)] = [
            (
                "cum stau luna asta?",
                "<TOOL>{\"name\":\"run_coach_flow\",\"params\":{\"flow\":\"diagnostic\",\"days\":30}}</TOOL>",
                "diagnostic"
            ),
            (
                "unde se duc banii?",
                "<TOOL>{\"name\":\"run_coach_flow\",\"params\":{\"flow\":\"budget_review\",\"days\":30}}</TOOL>",
                "budget_review"
            ),
            (
                "dă-mi raport lunar",
                "<TOOL>{\"name\":\"run_coach_flow\",\"params\":{\"flow\":\"monthly_report\",\"days\":30}}</TOOL>",
                "monthly_report"
            ),
            (
                "ce fac azi?",
                "<TOOL>{\"name\":\"run_coach_flow\",\"params\":{\"flow\":\"daily_action\",\"days\":30}}</TOOL>",
                "daily_action"
            )
        ]

        for scenario in scenarios {
            let call = try #require(
                AgentToolParser.parse(scenario.llmOutput),
                "No tool call parsed for intent: \(scenario.userIntent)"
            )

            #expect(call.name == "run_coach_flow")
            #expect(call.params["flow"] as? String == scenario.expectedFlow)
            #expect(call.params["days"] as? Int == 30)
        }
    }

    @Test func parserAcceptsDataCoverageToolCall() throws {
        let output = "<TOOL>{\"name\":\"get_data_coverage\",\"params\":{\"days\":30}}</TOOL>"
        let call = try #require(AgentToolParser.parse(output))

        #expect(call.name == "get_data_coverage")
        #expect(call.params["days"] as? Int == 30)
        #expect(call.statusLabel == "Verific ce date vede Solomon…")
    }

    @Test func stripToolTagsKeepsOnlyFinalAnswerText() {
        let response = """
        <TOOL>{"name":"run_coach_flow","params":{"flow":"diagnostic","days":30}}</TOOL>
        Ce văd: luna are presiune, dar există marjă personală.
        """

        let cleaned = AgentToolParser.stripToolTags(response)

        #expect(!cleaned.contains("<TOOL>"))
        #expect(cleaned.contains("Ce văd"))
    }
}
