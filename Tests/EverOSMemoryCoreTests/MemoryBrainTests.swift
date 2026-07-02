import XCTest
@testable import EverOSMemoryCore

final class MemoryBrainTests: XCTestCase {
    func testDefaultKeywordsCoverInvestmentAndLocalAgentMemory() {
        let keywords = MemoryKeyword.defaultInvestmentAgentKeywords
        let titles = Set(keywords.map(\.title))

        XCTAssertGreaterThanOrEqual(keywords.count, 24)
        XCTAssertTrue(titles.contains("value investing"))
        XCTAssertTrue(titles.contains("Tencent"))
        XCTAssertTrue(titles.contains("dividend yield"))
        XCTAssertTrue(titles.contains("downside risk"))
        XCTAssertTrue(titles.contains("position sizing"))
        XCTAssertTrue(titles.contains("Codex"))
        XCTAssertTrue(titles.contains("Ollama"))
        XCTAssertTrue(titles.contains("Qwen"))
        XCTAssertTrue(titles.contains("EverOS"))
    }

    func testBrainLayoutIsDeterministicBoundedAndConnected() {
        let keywords = MemoryKeyword.defaultInvestmentAgentKeywords
        let first = MemoryBrainLayout.generate(keywords: keywords)
        let second = MemoryBrainLayout.generate(keywords: keywords)

        XCTAssertEqual(first.nodes, second.nodes)
        XCTAssertEqual(first.edges, second.edges)
        XCTAssertEqual(first.nodes.count, keywords.count)
        XCTAssertGreaterThan(first.edges.count, first.nodes.count)

        let ids = Set(first.nodes.map(\.id))
        XCTAssertTrue(first.edges.allSatisfy { ids.contains($0.fromID) && ids.contains($0.toID) })
        XCTAssertTrue(first.edges.allSatisfy { $0.fromID != $0.toID })

        XCTAssertTrue(first.nodes.contains { $0.position.x < -0.15 })
        XCTAssertTrue(first.nodes.contains { $0.position.x > 0.15 })
        XCTAssertTrue(first.nodes.allSatisfy { abs($0.position.x) <= 3.2 })
        XCTAssertTrue(first.nodes.allSatisfy { abs($0.position.y) <= 1.9 })
        XCTAssertTrue(first.nodes.allSatisfy { abs($0.position.z) <= 1.4 })
    }

    func testCurvePathBendsLongEdgesDeterministically() {
        let from = SIMD3<Float>(-2, 0, 0)
        let to = SIMD3<Float>(2, 0, 0)

        let first = MemoryBrainCurvePath.sample(
            from: from,
            to: to,
            seed: "value-investing|Tencent",
            weight: 0.74,
            segments: 12
        )
        let second = MemoryBrainCurvePath.sample(
            from: from,
            to: to,
            seed: "value-investing|Tencent",
            weight: 0.74,
            segments: 12
        )

        XCTAssertEqual(first, second)
        XCTAssertEqual(first.count, 13)
        XCTAssertEqual(first.first, from)
        XCTAssertEqual(first.last, to)

        let midpoint = first[6]
        XCTAssertGreaterThan(abs(midpoint.y) + abs(midpoint.z), 0.10)
        XCTAssertTrue(first.allSatisfy { point in
            point.x.isFinite && point.y.isFinite && point.z.isFinite
        })
    }

    func testBrainConfigurationRoundTripsThroughJSON() throws {
        let configuration = MemoryBrainConfiguration.defaultInvestmentAgent
        let data = try JSONEncoder().encode(configuration)
        let decoded = try JSONDecoder().decode(MemoryBrainConfiguration.self, from: data)

        XCTAssertEqual(decoded, configuration)
        XCTAssertGreaterThanOrEqual(decoded.keywords.count, 24)
        XCTAssertTrue(decoded.keywords.contains { $0.title == "Tencent" && $0.isEnabled })
    }

    func testBrainConfigurationNormalizesEditableKeywords() {
        let configuration = MemoryBrainConfiguration(
            keywords: [
                MemoryKeyword(id: "", title: "  New Risk Rule  ", category: .risk, query: "  How should risk be handled?  ", weight: 2.0),
                MemoryKeyword(id: "duplicate", title: "Alpha", category: .investing, query: "Query A", weight: -1.0),
                MemoryKeyword(id: "duplicate", title: "Beta", category: .company, query: "Query B", weight: 0.4),
                MemoryKeyword(id: "empty", title: "   ", category: .memory, query: "No title", weight: 0.5)
            ]
        ).normalized()

        XCTAssertEqual(configuration.keywords.count, 3)
        XCTAssertEqual(configuration.keywords[0].id, "new-risk-rule")
        XCTAssertEqual(configuration.keywords[0].title, "New Risk Rule")
        XCTAssertEqual(configuration.keywords[0].query, "How should risk be handled?")
        XCTAssertEqual(configuration.keywords[0].weight, 1.0)
        XCTAssertEqual(configuration.keywords[1].id, "duplicate")
        XCTAssertEqual(configuration.keywords[1].weight, 0.1)
        XCTAssertEqual(configuration.keywords[2].id, "duplicate-2")
    }

    func testDisabledKeywordsAreNotPlacedInGraph() {
        let configuration = MemoryBrainConfiguration(
            keywords: [
                MemoryKeyword(id: "visible", title: "Visible", category: .memory, query: "Find visible memory", weight: 0.8),
                MemoryKeyword(id: "hidden", title: "Hidden", category: .memory, query: "Find hidden memory", weight: 0.8, isEnabled: false)
            ]
        )

        let graph = MemoryBrainLayout.generate(keywords: configuration.keywords)

        XCTAssertEqual(graph.nodes.map(\.id), ["visible"])
        XCTAssertTrue(graph.edges.isEmpty)
    }

    func testKeywordSuggesterFindsMissingNodesFromMemoryText() {
        let text = """
        Wes reviews Tencent and BOCHK, focusing on margin of safety,
        dividend yield, position sizing, local Qwen, and Ollama.
        """
        let suggestions = MemoryBrainKeywordSuggester.suggest(
            from: text,
            existingTitles: ["Tencent", "Ollama"],
            limit: 5
        )
        let titles = suggestions.map(\.title)

        XCTAssertFalse(titles.contains("Tencent"))
        XCTAssertFalse(titles.contains("Ollama"))
        XCTAssertTrue(titles.contains("BOCHK"))
        XCTAssertTrue(titles.contains("margin of safety"))
        XCTAssertTrue(titles.contains("dividend yield"))
        XCTAssertLessThanOrEqual(suggestions.count, 5)
    }
}
