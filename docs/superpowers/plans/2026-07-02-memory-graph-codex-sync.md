# Memory Graph And Codex Sync Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add editable memory-graph relations, reviewed suggestions, and richer Codex project sync to EverOS Memory Studio.

**Architecture:** `EverOSMemoryCore` owns graph data, normalization, deterministic layout, and suggestion extraction. `EverOSMemoryStudio` owns persistence, backups, SwiftUI editing, project sync rendering, and SceneKit display wiring. The SceneKit view stays rendering-only and receives relation-aware graph edges from app state.

**Tech Stack:** Swift 6 package, SwiftUI, AppKit, SceneKit, XCTest, JSON config files under `~/ai-lab/everos-test`.

## Global Constraints

- Keep the app native macOS; do not introduce a browser dependency.
- Keep `memory-brain.json` backward compatible with existing version 1 keyword-only files.
- Do not write API keys to logs, generated Markdown, generated JSON, or git-tracked files.
- Do not delete default EverOS config or existing memory files.
- Before overwriting `memory-brain.json`, write a timestamped backup under `~/ai-lab/everos-test/backups/memory-brain/`.
- Keep `.codex/everos-memory.md` and `.codex/memory-brain.json` out of git when the selected project has a writable `.gitignore`.
- Do not kill unknown local processes.

---

## File Structure

- Modify `Sources/EverOSMemoryCore/MemoryBrain.swift`
  - Add relation and suggestion models.
  - Extend `MemoryBrainConfiguration` decoding and normalization.
  - Add relation-aware graph generation.
  - Add deterministic suggestion extraction.
- Modify `Tests/EverOSMemoryCoreTests/MemoryBrainTests.swift`
  - Add tests for relation decoding, normalization, layout, and suggestions.
- Modify `Sources/EverOSMemoryStudio/StudioState.swift`
  - Add backup-before-save behavior.
  - Add relation mutation methods.
  - Add suggestion accept/reject methods.
  - Add graph context rendering for Codex project sync.
- Modify `Sources/EverOSMemoryStudio/StudioViews.swift`
  - Add relation list and suggestion queue UI to `MemoryBrainPanel`.
  - Add a relation editor sheet.
  - Add graph sync preview text to Projects view.
- Modify `Sources/EverOSMemoryStudio/MemoryBrainSceneView.swift`
  - Use relation metadata on edges for color and emphasis.
- Create `Tests/EverOSMemoryCoreTests/MemoryGraphCodexContextTests.swift`
  - Test pure formatting helpers if they are placed in `EverOSMemoryCore`.

---

### Task 1: Core Relation Model

**Files:**
- Modify: `Sources/EverOSMemoryCore/MemoryBrain.swift`
- Modify: `Tests/EverOSMemoryCoreTests/MemoryBrainTests.swift`

**Interfaces:**
- Consumes: existing `MemoryKeyword`, `MemoryKeywordCategory`
- Produces:
  - `public enum MemoryRelationType: String, CaseIterable, Codable, Sendable`
  - `public struct MemoryBrainRelation: Identifiable, Equatable, Codable, Sendable`
  - `public struct MemoryBrainSuggestion: Identifiable, Equatable, Codable, Sendable`
  - `public enum MemoryBrainSuggestionKind: String, Codable, Sendable`
  - `MemoryBrainConfiguration(version:keywords:relations:suggestions:)`

- [ ] **Step 1: Write failing tests for backward-compatible decoding and relation normalization**

Add these tests to `Tests/EverOSMemoryCoreTests/MemoryBrainTests.swift`:

```swift
func testBrainConfigurationDecodesVersionOneJSONWithoutRelations() throws {
    let json = """
    {
      "version": 1,
      "keywords": [
        {
          "id": "tencent",
          "title": "Tencent",
          "category": "company",
          "query": "What should be remembered about Tencent?",
          "weight": 0.9,
          "isEnabled": true
        }
      ]
    }
    """.data(using: .utf8)!

    let decoded = try JSONDecoder().decode(MemoryBrainConfiguration.self, from: json).normalized()

    XCTAssertEqual(decoded.version, 2)
    XCTAssertEqual(decoded.keywords.map(\.id), ["tencent"])
    XCTAssertTrue(decoded.relations.isEmpty)
    XCTAssertTrue(decoded.suggestions.isEmpty)
}

func testBrainConfigurationNormalizesRelations() {
    let configuration = MemoryBrainConfiguration(
        version: 2,
        keywords: [
            MemoryKeyword(id: "tencent", title: "Tencent", category: .company, query: "Tencent memory", weight: 0.9),
            MemoryKeyword(id: "risk", title: "downside risk", category: .risk, query: "Risk memory", weight: 0.8)
        ],
        relations: [
            MemoryBrainRelation(id: "", fromID: "tencent", toID: "risk", type: .constrains, weight: 2.0, note: "  Watch valuation drawdown  "),
            MemoryBrainRelation(id: "bad", fromID: "missing", toID: "risk", type: .related, weight: 0.5, note: "Invalid source"),
            MemoryBrainRelation(id: "self", fromID: "risk", toID: "risk", type: .related, weight: 0.5, note: "Self link")
        ],
        suggestions: []
    ).normalized()

    XCTAssertEqual(configuration.relations.count, 1)
    XCTAssertEqual(configuration.relations[0].id, "tencent-risk-constrains")
    XCTAssertEqual(configuration.relations[0].fromID, "tencent")
    XCTAssertEqual(configuration.relations[0].toID, "risk")
    XCTAssertEqual(configuration.relations[0].weight, 1.0)
    XCTAssertEqual(configuration.relations[0].note, "Watch valuation drawdown")
}
```

- [ ] **Step 2: Run tests and verify they fail**

Run:

```bash
swift test --filter MemoryBrainTests/testBrainConfigurationDecodesVersionOneJSONWithoutRelations
swift test --filter MemoryBrainTests/testBrainConfigurationNormalizesRelations
```

Expected result: both fail because `relations`, `suggestions`, `MemoryBrainRelation`, and `MemoryRelationType` do not exist yet.

- [ ] **Step 3: Add relation and suggestion types**

Add this code in `Sources/EverOSMemoryCore/MemoryBrain.swift` after `MemoryKeyword`:

```swift
public enum MemoryRelationType: String, CaseIterable, Codable, Sendable {
    case supports
    case tracks
    case constrains
    case uses
    case recalls
    case related
}

public struct MemoryBrainRelation: Identifiable, Equatable, Codable, Sendable {
    public var id: String
    public var fromID: String
    public var toID: String
    public var type: MemoryRelationType
    public var weight: Float
    public var note: String
    public var isEnabled: Bool

    public init(
        id: String,
        fromID: String,
        toID: String,
        type: MemoryRelationType,
        weight: Float,
        note: String = "",
        isEnabled: Bool = true
    ) {
        self.id = id
        self.fromID = fromID
        self.toID = toID
        self.type = type
        self.weight = weight
        self.note = note
        self.isEnabled = isEnabled
    }
}

public enum MemoryBrainSuggestionKind: String, Codable, Sendable {
    case keyword
    case relation
}

public struct MemoryBrainSuggestion: Identifiable, Equatable, Codable, Sendable {
    public var id: String
    public var kind: MemoryBrainSuggestionKind
    public var keyword: MemoryKeyword?
    public var relation: MemoryBrainRelation?
    public var source: String
    public var confidence: Float
    public var createdAt: String

    public init(
        id: String,
        kind: MemoryBrainSuggestionKind,
        keyword: MemoryKeyword? = nil,
        relation: MemoryBrainRelation? = nil,
        source: String,
        confidence: Float,
        createdAt: String
    ) {
        self.id = id
        self.kind = kind
        self.keyword = keyword
        self.relation = relation
        self.source = source
        self.confidence = confidence
        self.createdAt = createdAt
    }
}
```

- [ ] **Step 4: Extend `MemoryBrainConfiguration`**

Replace the existing `MemoryBrainConfiguration` struct with a version that has these stored properties and initializer:

```swift
public struct MemoryBrainConfiguration: Equatable, Codable, Sendable {
    public var version: Int
    public var keywords: [MemoryKeyword]
    public var relations: [MemoryBrainRelation]
    public var suggestions: [MemoryBrainSuggestion]

    public init(
        version: Int = 2,
        keywords: [MemoryKeyword],
        relations: [MemoryBrainRelation] = [],
        suggestions: [MemoryBrainSuggestion] = []
    ) {
        self.version = version
        self.keywords = keywords
        self.relations = relations
        self.suggestions = suggestions
    }

    enum CodingKeys: String, CodingKey {
        case version
        case keywords
        case relations
        case suggestions
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        version = try container.decodeIfPresent(Int.self, forKey: .version) ?? 1
        keywords = try container.decode([MemoryKeyword].self, forKey: .keywords)
        relations = try container.decodeIfPresent([MemoryBrainRelation].self, forKey: .relations) ?? []
        suggestions = try container.decodeIfPresent([MemoryBrainSuggestion].self, forKey: .suggestions) ?? []
    }

    public static let defaultInvestmentAgent = MemoryBrainConfiguration(
        version: 2,
        keywords: MemoryKeyword.defaultInvestmentAgentKeywords,
        relations: MemoryBrainRelation.defaultInvestmentAgentRelations,
        suggestions: []
    )

    public func normalized() -> MemoryBrainConfiguration {
        var usedIDs = Set<String>()
        let cleanedKeywords = keywords.compactMap { keyword -> MemoryKeyword? in
            let title = keyword.title.trimmingCharacters(in: .whitespacesAndNewlines)
            let query = keyword.query.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty, !query.isEmpty else { return nil }

            let baseID = slug(keyword.id).isEmpty ? slug(title) : slug(keyword.id)
            var uniqueID = baseID.isEmpty ? "keyword" : baseID
            var suffix = 2
            while usedIDs.contains(uniqueID) {
                uniqueID = "\(baseID)-\(suffix)"
                suffix += 1
            }
            usedIDs.insert(uniqueID)

            return MemoryKeyword(
                id: uniqueID,
                title: title,
                category: keyword.category,
                query: query,
                weight: min(max(keyword.weight, 0.1), 1.0),
                isEnabled: keyword.isEnabled
            )
        }

        let keywordIDs = Set(cleanedKeywords.map(\.id))
        var usedRelationIDs = Set<String>()
        let cleanedRelations = relations.compactMap { relation -> MemoryBrainRelation? in
            let fromID = slug(relation.fromID)
            let toID = slug(relation.toID)
            guard fromID != toID else { return nil }
            guard keywordIDs.contains(fromID), keywordIDs.contains(toID) else { return nil }
            let baseID = slug(relation.id).isEmpty ? "\(fromID)-\(toID)-\(relation.type.rawValue)" : slug(relation.id)
            var uniqueID = baseID
            var suffix = 2
            while usedRelationIDs.contains(uniqueID) {
                uniqueID = "\(baseID)-\(suffix)"
                suffix += 1
            }
            usedRelationIDs.insert(uniqueID)

            return MemoryBrainRelation(
                id: uniqueID,
                fromID: fromID,
                toID: toID,
                type: relation.type,
                weight: min(max(relation.weight, 0.1), 1.0),
                note: relation.note.trimmingCharacters(in: .whitespacesAndNewlines),
                isEnabled: relation.isEnabled
            )
        }

        let cleanedSuggestions = suggestions.map { suggestion in
            MemoryBrainSuggestion(
                id: slug(suggestion.id).isEmpty
                    ? (slug("\(suggestion.kind.rawValue)-\(suggestion.source)").isEmpty ? "suggestion" : slug("\(suggestion.kind.rawValue)-\(suggestion.source)"))
                    : slug(suggestion.id),
                kind: suggestion.kind,
                keyword: suggestion.keyword,
                relation: suggestion.relation,
                source: suggestion.source.trimmingCharacters(in: .whitespacesAndNewlines),
                confidence: min(max(suggestion.confidence, 0.0), 1.0),
                createdAt: suggestion.createdAt
            )
        }

        return MemoryBrainConfiguration(
            version: max(version, 2),
            keywords: cleanedKeywords,
            relations: cleanedRelations,
            suggestions: cleanedSuggestions
        )
    }

    private func slug(_ text: String) -> String {
        let lower = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        var scalars: [Character] = []
        var previousWasDash = false
        for character in lower {
            if character.isLetter || character.isNumber {
                scalars.append(character)
                previousWasDash = false
            } else if !previousWasDash {
                scalars.append("-")
                previousWasDash = true
            }
        }
        return String(scalars).trimmingCharacters(in: CharacterSet(charactersIn: "-"))
    }
}
```

- [ ] **Step 5: Add default investment-agent relations**

Add this extension after `MemoryBrainRelation`:

```swift
public extension MemoryBrainRelation {
    static let defaultInvestmentAgentRelations: [MemoryBrainRelation] = [
        MemoryBrainRelation(id: "value-investing-hong-kong-equities-supports", fromID: "value-investing", toID: "hong-kong-equities", type: .supports, weight: 0.92, note: "Primary market preference"),
        MemoryBrainRelation(id: "value-investing-core-pe-uses", fromID: "value-investing", toID: "core-pe", type: .uses, weight: 0.86, note: "Valuation discipline"),
        MemoryBrainRelation(id: "value-investing-dividend-yield-uses", fromID: "value-investing", toID: "dividend-yield", type: .uses, weight: 0.82, note: "Income and shareholder return check"),
        MemoryBrainRelation(id: "value-investing-business-moat-uses", fromID: "value-investing", toID: "business-moat", type: .uses, weight: 0.84, note: "Quality filter"),
        MemoryBrainRelation(id: "downside-risk-position-sizing-constrains", fromID: "downside-risk", toID: "position-sizing", type: .constrains, weight: 0.90, note: "Risk controls sizing"),
        MemoryBrainRelation(id: "tencent-hong-kong-equities-tracks", fromID: "tencent", toID: "hong-kong-equities", type: .tracks, weight: 0.78, note: "Tracked Hong Kong equity"),
        MemoryBrainRelation(id: "cspc-pharmaceutical-hong-kong-equities-tracks", fromID: "cspc-pharmaceutical", toID: "hong-kong-equities", type: .tracks, weight: 0.70, note: "Tracked Hong Kong equity"),
        MemoryBrainRelation(id: "cmb-hong-kong-equities-tracks", fromID: "cmb", toID: "hong-kong-equities", type: .tracks, weight: 0.70, note: "Tracked Hong Kong equity"),
        MemoryBrainRelation(id: "bochk-hong-kong-equities-tracks", fromID: "bochk", toID: "hong-kong-equities", type: .tracks, weight: 0.70, note: "Tracked Hong Kong equity"),
        MemoryBrainRelation(id: "power-utilities-dividend-yield-supports", fromID: "power-utilities", toID: "dividend-yield", type: .supports, weight: 0.74, note: "Utility income screen"),
        MemoryBrainRelation(id: "codex-everos-uses", fromID: "codex", toID: "everos", type: .uses, weight: 0.88, note: "Codex reads local memory context"),
        MemoryBrainRelation(id: "investment-agent-project-sync-uses", fromID: "investment-agent", toID: "project-sync", type: .uses, weight: 0.80, note: "Agent receives project memory")
    ]
}
```

- [ ] **Step 6: Run focused and full tests**

Run:

```bash
swift test --filter MemoryBrainTests/testBrainConfigurationDecodesVersionOneJSONWithoutRelations
swift test --filter MemoryBrainTests/testBrainConfigurationNormalizesRelations
swift test
```

Expected result: all tests pass.

---

### Task 2: Relation-Aware Graph Layout

**Files:**
- Modify: `Sources/EverOSMemoryCore/MemoryBrain.swift`
- Modify: `Tests/EverOSMemoryCoreTests/MemoryBrainTests.swift`
- Modify: `Sources/EverOSMemoryStudio/StudioState.swift`

**Interfaces:**
- Consumes:
  - `MemoryBrainConfiguration.relations`
  - `MemoryBrainRelation`
- Produces:
  - `MemoryBrainEdge.relationType: MemoryRelationType?`
  - `MemoryBrainEdge.note: String`
  - `MemoryBrainEdge.isExplicit: Bool`
  - `MemoryBrainLayout.generate(configuration:) -> MemoryBrainGraph`

- [ ] **Step 1: Write failing layout tests**

Add these tests:

```swift
func testExplicitRelationsBecomeGraphEdges() {
    let configuration = MemoryBrainConfiguration(
        keywords: [
            MemoryKeyword(id: "tencent", title: "Tencent", category: .company, query: "Tencent memory", weight: 0.9),
            MemoryKeyword(id: "risk", title: "downside risk", category: .risk, query: "Risk memory", weight: 0.8)
        ],
        relations: [
            MemoryBrainRelation(id: "tencent-risk", fromID: "tencent", toID: "risk", type: .constrains, weight: 0.95, note: "Risk check")
        ]
    )

    let graph = MemoryBrainLayout.generate(configuration: configuration)

    XCTAssertEqual(graph.nodes.count, 2)
    XCTAssertTrue(graph.edges.contains { edge in
        edge.fromID == "tencent"
            && edge.toID == "risk"
            && edge.relationType == .constrains
            && edge.isExplicit
            && edge.note == "Risk check"
    })
}

func testDisabledKeywordRemovesExplicitRelationEdge() {
    let configuration = MemoryBrainConfiguration(
        keywords: [
            MemoryKeyword(id: "visible", title: "Visible", category: .memory, query: "Visible memory", weight: 0.8),
            MemoryKeyword(id: "hidden", title: "Hidden", category: .memory, query: "Hidden memory", weight: 0.8, isEnabled: false)
        ],
        relations: [
            MemoryBrainRelation(id: "visible-hidden", fromID: "visible", toID: "hidden", type: .related, weight: 0.8)
        ]
    )

    let graph = MemoryBrainLayout.generate(configuration: configuration)

    XCTAssertEqual(graph.nodes.map(\.id), ["visible"])
    XCTAssertTrue(graph.edges.isEmpty)
}
```

- [ ] **Step 2: Run tests and verify they fail**

Run:

```bash
swift test --filter MemoryBrainTests/testExplicitRelationsBecomeGraphEdges
swift test --filter MemoryBrainTests/testDisabledKeywordRemovesExplicitRelationEdge
```

Expected result: both fail because `generate(configuration:)`, `relationType`, `note`, and `isExplicit` do not exist yet.

- [ ] **Step 3: Extend `MemoryBrainEdge`**

Replace `MemoryBrainEdge` with:

```swift
public struct MemoryBrainEdge: Equatable, Sendable {
    public let fromID: String
    public let toID: String
    public let weight: Float
    public let relationType: MemoryRelationType?
    public let note: String
    public let isExplicit: Bool
}
```

- [ ] **Step 4: Add `generate(configuration:)` and update fallback edge creation**

Add this public method to `MemoryBrainLayout`:

```swift
public static func generate(configuration: MemoryBrainConfiguration) -> MemoryBrainGraph {
    let normalized = configuration.normalized()
    let enabledKeywords = normalized.keywords.filter(\.isEnabled)
    let enabledIDs = Set(enabledKeywords.map(\.id))
    let nodes = enabledKeywords.enumerated().map { index, keyword in
        MemoryBrainNode(
            id: keyword.id,
            keyword: keyword,
            position: position(for: index, count: enabledKeywords.count),
            radius: 0.055 + keyword.weight * 0.055,
            visualGroup: MemoryKeywordCategory.allCases.firstIndex(of: keyword.category) ?? 0
        )
    }
    let explicitEdges = normalized.relations.compactMap { relation -> MemoryBrainEdge? in
        guard relation.isEnabled else { return nil }
        guard enabledIDs.contains(relation.fromID), enabledIDs.contains(relation.toID) else { return nil }
        return MemoryBrainEdge(
            fromID: relation.fromID,
            toID: relation.toID,
            weight: relation.weight,
            relationType: relation.type,
            note: relation.note,
            isExplicit: true
        )
    }
    let fallbackEdges = edges(for: enabledKeywords, excluding: explicitEdges)
    return MemoryBrainGraph(nodes: nodes, edges: explicitEdges + fallbackEdges)
}
```

Change the old `generate(keywords:)` to call the new configuration path:

```swift
public static func generate(keywords: [MemoryKeyword]) -> MemoryBrainGraph {
    generate(configuration: MemoryBrainConfiguration(version: 2, keywords: keywords, relations: [], suggestions: []))
}
```

Change the private fallback method signature to:

```swift
private static func edges(for keywords: [MemoryKeyword], excluding explicitEdges: [MemoryBrainEdge]) -> [MemoryBrainEdge]
```

Inside `add(_:_:)`, create fallback edges with:

```swift
edges.append(MemoryBrainEdge(fromID: a, toID: b, weight: weight, relationType: nil, note: "", isExplicit: false))
```

Seed the `seen` set before fallback creation:

```swift
var seen = Set(explicitEdges.map { edge -> String in
    edge.fromID < edge.toID ? "\(edge.fromID)|\(edge.toID)" : "\(edge.toID)|\(edge.fromID)"
})
```

- [ ] **Step 5: Update `StudioState.brainGraph`**

Change:

```swift
MemoryBrainLayout.generate(keywords: brainConfiguration.keywords)
```

to:

```swift
MemoryBrainLayout.generate(configuration: brainConfiguration)
```

- [ ] **Step 6: Run tests**

Run:

```bash
swift test --filter MemoryBrainTests/testExplicitRelationsBecomeGraphEdges
swift test --filter MemoryBrainTests/testDisabledKeywordRemovesExplicitRelationEdge
swift test
```

Expected result: all tests pass.

---

### Task 3: Suggestion Queue

**Files:**
- Modify: `Sources/EverOSMemoryCore/MemoryBrain.swift`
- Modify: `Tests/EverOSMemoryCoreTests/MemoryBrainTests.swift`
- Modify: `Sources/EverOSMemoryStudio/StudioState.swift`

**Interfaces:**
- Consumes:
  - `MemoryBrainKeywordSuggester.suggest(from:existingTitles:limit:)`
  - `MemoryBrainConfiguration.suggestions`
- Produces:
  - `MemoryBrainKeywordSuggester.suggestChanges(from:configuration:createdAt:limit:) -> [MemoryBrainSuggestion]`
  - `StudioState.generateBrainSuggestionsFromMemory() async`
  - `StudioState.acceptBrainSuggestion(_:)`
  - `StudioState.rejectBrainSuggestion(_:)`

- [ ] **Step 1: Write failing suggestion test**

Add this test:

```swift
func testBrainSuggesterCreatesRelationSuggestionsForCoOccurringKnownKeywords() {
    let text = """
    Wes studies Tencent through Hong Kong equities, core PE, dividend yield,
    downside risk, and position sizing.
    """
    let configuration = MemoryBrainConfiguration.defaultInvestmentAgent.normalized()

    let suggestions = MemoryBrainKeywordSuggester.suggestChanges(
        from: text,
        configuration: configuration,
        createdAt: "2026-07-02T00:00:00Z",
        limit: 10
    )

    XCTAssertTrue(suggestions.contains { suggestion in
        suggestion.kind == .relation
            && suggestion.relation?.fromID == "tencent"
            && suggestion.relation?.toID == "downside-risk"
            && suggestion.relation?.type == .constrains
    })
    XCTAssertTrue(suggestions.allSatisfy { $0.confidence >= 0.4 && $0.confidence <= 1.0 })
}
```

- [ ] **Step 2: Run test and verify it fails**

Run:

```bash
swift test --filter MemoryBrainTests/testBrainSuggesterCreatesRelationSuggestionsForCoOccurringKnownKeywords
```

Expected result: fails because `suggestChanges` does not exist.

- [ ] **Step 3: Implement deterministic suggestions**

Add this method inside `MemoryBrainKeywordSuggester`:

```swift
public static func suggestChanges(
    from text: String,
    configuration: MemoryBrainConfiguration,
    createdAt: String,
    limit: Int
) -> [MemoryBrainSuggestion] {
    let normalizedText = text.lowercased()
    let normalizedConfiguration = configuration.normalized()
    let existingTitles = Set(normalizedConfiguration.keywords.map(\.title))
    let existingRelationPairs = Set(normalizedConfiguration.relations.map { "\($0.fromID)|\($0.toID)|\($0.type.rawValue)" })
    var output: [MemoryBrainSuggestion] = []

    for keyword in suggest(from: text, existingTitles: existingTitles, limit: limit) {
        output.append(
            MemoryBrainSuggestion(
                id: "keyword-\(keyword.id)",
                kind: .keyword,
                keyword: keyword,
                source: "Current memory search results",
                confidence: 0.72,
                createdAt: createdAt
            )
        )
        if output.count >= limit { return output }
    }

    let present = normalizedConfiguration.keywords.filter { keyword in
        normalizedText.contains(keyword.title.lowercased())
    }
    let keywordByID = Dictionary(uniqueKeysWithValues: normalizedConfiguration.keywords.map { ($0.id, $0) })

    func relationType(from: MemoryKeyword, to: MemoryKeyword) -> MemoryRelationType {
        if from.category == .company && to.id == "hong-kong-equities" { return .tracks }
        if from.category == .risk || to.category == .risk { return .constrains }
        if from.category == .agent || to.category == .model || to.category == .memory { return .uses }
        if from.category == .investing || to.category == .investing { return .supports }
        return .related
    }

    for leftIndex in present.indices {
        for rightIndex in present.indices where rightIndex > leftIndex {
            let left = present[leftIndex]
            let right = present[rightIndex]
            let type = relationType(from: left, to: right)
            let pairKey = "\(left.id)|\(right.id)|\(type.rawValue)"
            let reversePairKey = "\(right.id)|\(left.id)|\(type.rawValue)"
            guard !existingRelationPairs.contains(pairKey), !existingRelationPairs.contains(reversePairKey) else { continue }
            guard keywordByID[left.id] != nil, keywordByID[right.id] != nil else { continue }
            let relation = MemoryBrainRelation(
                id: "\(left.id)-\(right.id)-\(type.rawValue)",
                fromID: left.id,
                toID: right.id,
                type: type,
                weight: min(0.9, max(0.45, (left.weight + right.weight) / 2)),
                note: "Suggested from co-occurring memory text"
            )
            output.append(
                MemoryBrainSuggestion(
                    id: "relation-\(relation.id)",
                    kind: .relation,
                    relation: relation,
                    source: "Current memory search results",
                    confidence: relation.weight,
                    createdAt: createdAt
                )
            )
            if output.count >= limit { return output }
        }
    }

    return output
}
```

- [ ] **Step 4: Add state methods**

In `StudioState`, replace the body of `suggestBrainKeywordsFromMemory()` with a call that stores suggestions instead of immediately appending keywords:

```swift
func suggestBrainKeywordsFromMemory() async {
    await generateBrainSuggestionsFromMemory()
}

func generateBrainSuggestionsFromMemory() async {
    if searchResults.isEmpty {
        await searchMemory()
    }
    let memoryText = searchResults.map { "\($0.subject)\n\($0.body)" }.joined(separator: "\n\n")
    guard !memoryText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
        log("Brain suggestion generation skipped: no memory search text available.")
        return
    }
    let createdAt = ISO8601DateFormatter().string(from: Date())
    let suggestions = MemoryBrainKeywordSuggester.suggestChanges(
        from: memoryText,
        configuration: brainConfiguration,
        createdAt: createdAt,
        limit: 12
    )
    guard !suggestions.isEmpty else {
        log("No new brain graph suggestions found in current memory results.")
        return
    }
    let existingIDs = Set(brainConfiguration.suggestions.map(\.id))
    brainConfiguration.suggestions.append(contentsOf: suggestions.filter { !existingIDs.contains($0.id) })
    brainConfiguration = brainConfiguration.normalized()
    saveBrainConfiguration()
    log("Queued \(suggestions.count) brain graph suggestion(s) for review.")
}

func acceptBrainSuggestion(_ suggestion: MemoryBrainSuggestion) {
    switch suggestion.kind {
    case .keyword:
        if let keyword = suggestion.keyword {
            upsertBrainKeyword(keyword)
        }
    case .relation:
        if let relation = suggestion.relation {
            upsertBrainRelation(relation)
        }
    }
    brainConfiguration.suggestions.removeAll { $0.id == suggestion.id }
    saveBrainConfiguration()
    log("Accepted brain suggestion: \(suggestion.id)")
}

func rejectBrainSuggestion(_ suggestion: MemoryBrainSuggestion) {
    brainConfiguration.suggestions.removeAll { $0.id == suggestion.id }
    saveBrainConfiguration()
    log("Rejected brain suggestion: \(suggestion.id)")
}
```

- [ ] **Step 5: Run tests**

Run:

```bash
swift test --filter MemoryBrainTests/testBrainSuggesterCreatesRelationSuggestionsForCoOccurringKnownKeywords
swift test
```

Expected result: all tests pass.

---

### Task 4: Persistence, Relations, And Codex Graph Context

**Files:**
- Modify: `Sources/EverOSMemoryStudio/StudioState.swift`
- Create: `Tests/EverOSMemoryCoreTests/MemoryGraphCodexContextTests.swift`
- Modify: `Sources/EverOSMemoryCore/MemoryBrain.swift`

**Interfaces:**
- Consumes:
  - `MemoryBrainConfiguration.normalized()`
  - `MemoryBrainRelation`
- Produces:
  - `StudioState.upsertBrainRelation(_:)`
  - `StudioState.deleteBrainRelation(id:)`
  - `StudioState.backupBrainConfigurationIfNeeded()`
  - `MemoryBrainCodexRenderer.render(configuration:query:userID:appID:projectID:) -> String`

- [ ] **Step 1: Write failing renderer tests**

Create `Tests/EverOSMemoryCoreTests/MemoryGraphCodexContextTests.swift`:

```swift
import XCTest
@testable import EverOSMemoryCore

final class MemoryGraphCodexContextTests: XCTestCase {
    func testCodexRendererGroupsKeywordsAndRelations() {
        let configuration = MemoryBrainConfiguration(
            keywords: [
                MemoryKeyword(id: "value-investing", title: "value investing", category: .investing, query: "Value memory", weight: 1.0),
                MemoryKeyword(id: "tencent", title: "Tencent", category: .company, query: "Tencent memory", weight: 0.9),
                MemoryKeyword(id: "downside-risk", title: "downside risk", category: .risk, query: "Risk memory", weight: 0.8)
            ],
            relations: [
                MemoryBrainRelation(id: "tencent-risk", fromID: "tencent", toID: "downside-risk", type: .constrains, weight: 0.9, note: "Check drawdown risk")
            ]
        )

        let text = MemoryBrainCodexRenderer.render(
            configuration: configuration,
            query: "What matters for Tencent?",
            userID: "wes",
            appID: "ai-investment-agent",
            projectID: "value-risk-system"
        )

        XCTAssertTrue(text.contains("# Memory Graph"))
        XCTAssertTrue(text.contains("- User: wes"))
        XCTAssertTrue(text.contains("## Keywords"))
        XCTAssertTrue(text.contains("### 投资"))
        XCTAssertTrue(text.contains("- value investing"))
        XCTAssertTrue(text.contains("### 股票"))
        XCTAssertTrue(text.contains("- Tencent"))
        XCTAssertTrue(text.contains("## Relations"))
        XCTAssertTrue(text.contains("- Tencent --constrains--> downside risk"))
        XCTAssertTrue(text.contains("Check drawdown risk"))
    }
}
```

- [ ] **Step 2: Run renderer test and verify it fails**

Run:

```bash
swift test --filter MemoryGraphCodexContextTests/testCodexRendererGroupsKeywordsAndRelations
```

Expected result: fails because `MemoryBrainCodexRenderer` does not exist.

- [ ] **Step 3: Add renderer**

Add this enum to `Sources/EverOSMemoryCore/MemoryBrain.swift`:

```swift
public enum MemoryBrainCodexRenderer {
    public static func render(
        configuration: MemoryBrainConfiguration,
        query: String,
        userID: String,
        appID: String,
        projectID: String
    ) -> String {
        let normalized = configuration.normalized()
        let enabledKeywords = normalized.keywords.filter(\.isEnabled)
        let keywordByID = Dictionary(uniqueKeysWithValues: enabledKeywords.map { ($0.id, $0) })
        var lines: [String] = [
            "# Memory Graph",
            "",
            "- User: \(userID)",
            "- App: \(appID)",
            "- Project: \(projectID)",
            "- Query: \(query)",
            "- Use this graph as local context. Verify facts against source data before investment decisions.",
            "",
            "## Keywords"
        ]

        for category in MemoryKeywordCategory.allCases {
            let items = enabledKeywords.filter { $0.category == category }.sorted { $0.weight > $1.weight }
            guard !items.isEmpty else { continue }
            lines.append("")
            lines.append("### \(categoryTitle(category))")
            for keyword in items {
                lines.append(String(format: "- %@ (weight %.2f): %@", keyword.title, keyword.weight, keyword.query))
            }
        }

        lines.append("")
        lines.append("## Relations")
        let relationLines = normalized.relations
            .filter { $0.isEnabled && keywordByID[$0.fromID] != nil && keywordByID[$0.toID] != nil }
            .sorted { $0.weight > $1.weight }
            .map { relation -> String in
                let from = keywordByID[relation.fromID]?.title ?? relation.fromID
                let to = keywordByID[relation.toID]?.title ?? relation.toID
                let note = relation.note.isEmpty ? "" : " - \(relation.note)"
                return String(format: "- %@ --%@--> %@ (weight %.2f)%@", from, relation.type.rawValue, to, relation.weight, note)
            }

        if relationLines.isEmpty {
            lines.append("- No explicit relations yet.")
        } else {
            lines.append(contentsOf: relationLines)
        }

        return lines.joined(separator: "\n")
    }

    private static func categoryTitle(_ category: MemoryKeywordCategory) -> String {
        switch category {
        case .investing: return "投资"
        case .company: return "股票"
        case .risk: return "风控"
        case .agent: return "Agent"
        case .model: return "模型"
        case .memory: return "记忆"
        }
    }
}
```

- [ ] **Step 4: Add relation mutation methods and backup before save**

In `StudioState`, add:

```swift
func upsertBrainRelation(_ relation: MemoryBrainRelation) {
    var relations = brainConfiguration.relations
    if let index = relations.firstIndex(where: { $0.id == relation.id }) {
        relations[index] = relation
    } else {
        relations.append(relation)
    }
    brainConfiguration = MemoryBrainConfiguration(
        version: brainConfiguration.version,
        keywords: brainConfiguration.keywords,
        relations: relations,
        suggestions: brainConfiguration.suggestions
    ).normalized()
    saveBrainConfiguration()
    log("Updated brain relation: \(relation.fromID) -> \(relation.toID)")
}

func deleteBrainRelation(id: String) {
    brainConfiguration.relations.removeAll { $0.id == id }
    saveBrainConfiguration()
    log("Deleted brain relation: \(id)")
}

private func backupBrainConfigurationIfNeeded() {
    let source = URL(fileURLWithPath: brainConfigurationPath)
    guard FileManager.default.fileExists(atPath: source.path) else { return }
    do {
        let backupRoot = URL(fileURLWithPath: everosRoot)
            .appendingPathComponent("backups")
            .appendingPathComponent("memory-brain")
        try FileManager.default.createDirectory(at: backupRoot, withIntermediateDirectories: true)
        let backup = backupRoot.appendingPathComponent("memory-brain-\(Self.compactTimestamp()).json")
        if !FileManager.default.fileExists(atPath: backup.path) {
            try FileManager.default.copyItem(at: source, to: backup)
            log("Backed up memory brain config: \(backup.path)")
        }
    } catch {
        log("Brain config backup failed: \(error.localizedDescription)")
    }
}
```

At the start of `saveBrainConfiguration(logSuccess:)`, before encoding new data, call:

```swift
backupBrainConfigurationIfNeeded()
```

- [ ] **Step 5: Render graph context in project preview**

Change `previewForSelectedProject()` to:

```swift
func previewForSelectedProject() async {
    await searchMemory()
    codexPreview = renderCodexProjectContext()
}
```

Add:

```swift
private func renderCodexProjectContext() -> String {
    [
        MemoryBrainCodexRenderer.render(
            configuration: brainConfiguration,
            query: searchQuery,
            userID: userID,
            appID: appID,
            projectID: projectID
        ),
        "",
        renderSearchResults()
    ].joined(separator: "\n")
}
```

- [ ] **Step 6: Extend project sync output without changing the existing CLI contract**

After `pullMemoryToSelectedProject()` runs the existing Python command successfully, write a graph snapshot next to the generated memory file:

```swift
try writeProjectBrainSnapshot(projectRoot: project.path)
codexPreview = renderCodexProjectContext()
```

Add:

```swift
private func writeProjectBrainSnapshot(projectRoot: String) throws {
    let codexURL = URL(fileURLWithPath: projectRoot).appendingPathComponent(".codex")
    try FileManager.default.createDirectory(at: codexURL, withIntermediateDirectories: true)

    let markdownURL = codexURL.appendingPathComponent("memory-brain.md")
    try MemoryBrainCodexRenderer.render(
        configuration: brainConfiguration,
        query: searchQuery,
        userID: userID,
        appID: appID,
        projectID: projectID
    ).write(to: markdownURL, atomically: true, encoding: .utf8)

    let jsonURL = codexURL.appendingPathComponent("memory-brain.json")
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    let data = try encoder.encode(brainConfiguration.normalized())
    try data.write(to: jsonURL, options: [.atomic])

    try ensureProjectGitignore(projectRoot: projectRoot)
}
```

Add:

```swift
private func ensureProjectGitignore(projectRoot: String) throws {
    let url = URL(fileURLWithPath: projectRoot).appendingPathComponent(".gitignore")
    let requiredLines = [".codex/everos-memory.md", ".codex/memory-brain.md", ".codex/memory-brain.json"]
    let existing = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
    var lines = existing.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    var changed = false
    for line in requiredLines where !lines.contains(line) {
        lines.append(line)
        changed = true
    }
    if changed {
        try lines.joined(separator: "\n").appending("\n").write(to: url, atomically: true, encoding: .utf8)
    }
}
```

- [ ] **Step 7: Run tests**

Run:

```bash
swift test --filter MemoryGraphCodexContextTests/testCodexRendererGroupsKeywordsAndRelations
swift test
```

Expected result: all tests pass.

---

### Task 5: Dashboard Relation And Suggestion UI

**Files:**
- Modify: `Sources/EverOSMemoryStudio/StudioViews.swift`
- Modify: `Sources/EverOSMemoryStudio/MemoryBrainSceneView.swift`

**Interfaces:**
- Consumes:
  - `StudioState.upsertBrainRelation(_:)`
  - `StudioState.deleteBrainRelation(id:)`
  - `StudioState.acceptBrainSuggestion(_:)`
  - `StudioState.rejectBrainSuggestion(_:)`
  - `MemoryBrainEdge.relationType`
- Produces:
  - `BrainRelationDraft`
  - `BrainRelationEditorSheet`
  - Relation list in `MemoryBrainPanel`
  - Suggestion review list in `MemoryBrainPanel`

- [ ] **Step 1: Add UI state to `MemoryBrainPanel`**

Add these state properties next to the existing `editorDraft`:

```swift
@State private var relationDraft: BrainRelationDraft?
@State private var selectedBrainPanelTab: BrainPanelTab = .details

private enum BrainPanelTab: String, CaseIterable, Identifiable {
    case details = "详情"
    case relations = "关联"
    case suggestions = "候选"

    var id: String { rawValue }
}
```

- [ ] **Step 2: Add relation helper computed values**

Inside `MemoryBrainPanel`, add:

```swift
private var selectedRelations: [MemoryBrainRelation] {
    guard let selected = state.selectedBrainKeyword else { return [] }
    return state.brainConfiguration.relations
        .filter { $0.fromID == selected.id || $0.toID == selected.id }
        .sorted { $0.weight > $1.weight }
}

private func keywordTitle(_ id: String) -> String {
    state.brainConfiguration.keywords.first { $0.id == id }?.title ?? id
}
```

- [ ] **Step 3: Replace the right-side details area with tabs**

Use this structure inside the existing right panel after the selected keyword header:

```swift
Picker("", selection: $selectedBrainPanelTab) {
    ForEach(BrainPanelTab.allCases) { tab in
        Text(tab.rawValue).tag(tab)
    }
}
.pickerStyle(.segmented)

switch selectedBrainPanelTab {
case .details:
    brainDetailsControls
case .relations:
    brainRelationControls
case .suggestions:
    brainSuggestionControls
}
```

Add these private views:

```swift
private var brainRelationControls: some View {
    VStack(alignment: .leading, spacing: 8) {
        Button {
            if let selected = state.selectedBrainKeyword {
                relationDraft = BrainRelationDraft.new(fromID: selected.id, keywords: state.brainConfiguration.keywords)
            }
        } label: {
            Label("新增关联", systemImage: "link.badge.plus")
        }
        .disabled(state.selectedBrainKeyword == nil)

        ForEach(selectedRelations) { relation in
            VStack(alignment: .leading, spacing: 4) {
                Text("\(keywordTitle(relation.fromID)) -> \(keywordTitle(relation.toID))")
                    .font(.caption.weight(.semibold))
                Text("\(relation.type.rawValue) · \(String(format: "%.2f", relation.weight))")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                if !relation.note.isEmpty {
                    Text(relation.note)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                HStack {
                    Button("编辑") {
                        relationDraft = BrainRelationDraft(relation: relation)
                    }
                    Button("删除") {
                        state.deleteBrainRelation(id: relation.id)
                    }
                }
                .font(.caption)
            }
            .padding(8)
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8))
        }
    }
}

private var brainSuggestionControls: some View {
    VStack(alignment: .leading, spacing: 8) {
        Button {
            Task { await state.generateBrainSuggestionsFromMemory() }
        } label: {
            Label("从记忆生成候选", systemImage: "sparkles")
        }

        ForEach(state.brainConfiguration.suggestions) { suggestion in
            VStack(alignment: .leading, spacing: 4) {
                Text(suggestionTitle(suggestion))
                    .font(.caption.weight(.semibold))
                Text("\(suggestion.source) · \(String(format: "%.0f%%", suggestion.confidence * 100))")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                HStack {
                    Button("接受") {
                        state.acceptBrainSuggestion(suggestion)
                    }
                    Button("忽略") {
                        state.rejectBrainSuggestion(suggestion)
                    }
                }
                .font(.caption)
            }
            .padding(8)
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8))
        }
    }
}
```

Add:

```swift
private func suggestionTitle(_ suggestion: MemoryBrainSuggestion) -> String {
    switch suggestion.kind {
    case .keyword:
        return "新增节点：\(suggestion.keyword?.title ?? suggestion.id)"
    case .relation:
        guard let relation = suggestion.relation else { return "新增关联：\(suggestion.id)" }
        return "新增关联：\(keywordTitle(relation.fromID)) -> \(keywordTitle(relation.toID))"
    }
}
```

- [ ] **Step 4: Add relation editor draft and sheet**

Add after `BrainKeywordEditorSheet`:

```swift
private struct BrainRelationDraft: Identifiable {
    let editorID = UUID()
    var relationID: String
    var fromID: String
    var toID: String
    var type: MemoryRelationType
    var weight: Double
    var note: String
    var isEnabled: Bool

    var id: UUID { editorID }

    static func new(fromID: String, keywords: [MemoryKeyword]) -> BrainRelationDraft {
        let toID = keywords.first { $0.id != fromID }?.id ?? fromID
        return BrainRelationDraft(
            relationID: "",
            fromID: fromID,
            toID: toID,
            type: .related,
            weight: 0.7,
            note: "",
            isEnabled: true
        )
    }

    init(relation: MemoryBrainRelation) {
        relationID = relation.id
        fromID = relation.fromID
        toID = relation.toID
        type = relation.type
        weight = Double(relation.weight)
        note = relation.note
        isEnabled = relation.isEnabled
    }

    private init(
        relationID: String,
        fromID: String,
        toID: String,
        type: MemoryRelationType,
        weight: Double,
        note: String,
        isEnabled: Bool
    ) {
        self.relationID = relationID
        self.fromID = fromID
        self.toID = toID
        self.type = type
        self.weight = weight
        self.note = note
        self.isEnabled = isEnabled
    }

    var canSave: Bool {
        fromID != toID
    }

    var relation: MemoryBrainRelation {
        MemoryBrainRelation(
            id: relationID,
            fromID: fromID,
            toID: toID,
            type: type,
            weight: Float(weight),
            note: note,
            isEnabled: isEnabled
        )
    }
}
```

Add:

```swift
private struct BrainRelationEditorSheet: View {
    @State private var draft: BrainRelationDraft
    let keywords: [MemoryKeyword]
    let onSave: (MemoryBrainRelation) -> Void
    let onCancel: () -> Void

    init(
        initialDraft: BrainRelationDraft,
        keywords: [MemoryKeyword],
        onSave: @escaping (MemoryBrainRelation) -> Void,
        onCancel: @escaping () -> Void
    ) {
        _draft = State(initialValue: initialDraft)
        self.keywords = keywords
        self.onSave = onSave
        self.onCancel = onCancel
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label(draft.relationID.isEmpty ? "新增关联" : "编辑关联", systemImage: "link")
                .font(.title3.weight(.semibold))

            Picker("起点", selection: $draft.fromID) {
                ForEach(keywords) { keyword in
                    Text(keyword.title).tag(keyword.id)
                }
            }
            Picker("终点", selection: $draft.toID) {
                ForEach(keywords) { keyword in
                    Text(keyword.title).tag(keyword.id)
                }
            }
            Picker("类型", selection: $draft.type) {
                ForEach(MemoryRelationType.allCases, id: \.rawValue) { type in
                    Text(type.rawValue).tag(type)
                }
            }
            HStack {
                Slider(value: $draft.weight, in: 0.1...1.0, step: 0.05)
                Text(String(format: "%.2f", draft.weight))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .frame(width: 42, alignment: .trailing)
            }
            Toggle("启用", isOn: $draft.isEnabled)
            TextField("备注", text: $draft.note, axis: .vertical)
                .lineLimit(2...4)
                .textFieldStyle(.roundedBorder)

            HStack {
                Spacer()
                Button("取消") { onCancel() }
                Button("保存") { onSave(draft.relation) }
                    .buttonStyle(.borderedProminent)
                    .disabled(!draft.canSave)
            }
        }
        .padding(20)
        .frame(width: 520)
    }
}
```

- [ ] **Step 5: Attach relation sheet**

Add a second sheet modifier to `MemoryBrainPanel`:

```swift
.sheet(item: $relationDraft) { draft in
    BrainRelationEditorSheet(
        initialDraft: draft,
        keywords: state.brainConfiguration.keywords
    ) { relation in
        state.upsertBrainRelation(relation)
        relationDraft = nil
    } onCancel: {
        relationDraft = nil
    }
}
```

- [ ] **Step 6: Color explicit relation edges in SceneKit**

In `MemoryBrainSceneView`, change edge color selection to use `edge.relationType`:

```swift
private func color(for relationType: MemoryRelationType?, isExplicit: Bool) -> NSColor {
    guard isExplicit else {
        return NSColor(calibratedRed: 0.56, green: 0.68, blue: 0.78, alpha: 0.22)
    }
    switch relationType {
    case .supports: return NSColor(calibratedRed: 0.20, green: 0.72, blue: 0.54, alpha: 0.62)
    case .tracks: return NSColor(calibratedRed: 0.18, green: 0.58, blue: 0.92, alpha: 0.64)
    case .constrains: return NSColor(calibratedRed: 0.95, green: 0.52, blue: 0.22, alpha: 0.68)
    case .uses: return NSColor(calibratedRed: 0.58, green: 0.44, blue: 0.94, alpha: 0.62)
    case .recalls: return NSColor(calibratedRed: 0.18, green: 0.78, blue: 0.82, alpha: 0.60)
    case .related: return NSColor(calibratedRed: 0.62, green: 0.66, blue: 0.72, alpha: 0.54)
    case .none: return NSColor(calibratedRed: 0.56, green: 0.68, blue: 0.78, alpha: 0.22)
    }
}
```

Use explicit edges to increase curve tube radius:

```swift
let tubeRadius: CGFloat = edge.isExplicit ? 0.006 : 0.0035
```

- [ ] **Step 7: Build and run tests**

Run:

```bash
swift test
swift build
```

Expected result: tests and build pass.

---

### Task 6: Verification And Packaging

**Files:**
- Modify: `INSTALL_REPORT.md` if the user wants installation docs updated after implementation.
- No source changes required after successful Task 5 unless verification exposes a defect.

**Interfaces:**
- Consumes: completed Tasks 1-5
- Produces: verified local app with relation editing and graph sync

- [ ] **Step 1: Run full tests**

Run:

```bash
swift test
```

Expected result: all XCTest cases pass.

- [ ] **Step 2: Build release app**

Run:

```bash
swift build -c release
```

Expected result: release build succeeds.

- [ ] **Step 3: Launch app from existing desktop bundle process**

If the Desktop app bundle build script exists in this project, run the existing packaging command used by the prior release. If no script exists, launch the debug binary directly:

```bash
.build/debug/EverOSMemoryStudio
```

Expected result: app opens and dashboard renders the memory brain.

- [ ] **Step 4: Manual smoke test**

Perform these UI actions:

```text
1. Open Dashboard.
2. Select Tencent.
3. Open the 关联 tab.
4. Add a relation from Tencent to downside risk with type constrains and note "Valuation and drawdown check".
5. Save.
6. Confirm a curved explicit edge appears or becomes emphasized.
7. Open 候选 tab.
8. Generate candidates from current memory search results.
9. Accept one relation suggestion.
10. Confirm memory-brain.json contains relations and suggestions changed as expected.
```

Expected result: relation changes persist after app relaunch.

- [ ] **Step 5: Codex sync smoke test**

Select a small local Codex project and run project sync from the Projects view.

Expected files:

```text
.codex/everos-memory.md
.codex/memory-brain.md
.codex/memory-brain.json
AGENTS.md
```

Expected content:

```text
.codex/memory-brain.md includes "# Memory Graph"
.codex/memory-brain.md includes "## Keywords"
.codex/memory-brain.md includes "## Relations"
AGENTS.md includes "If .codex/everos-memory.md exists, read it"
.gitignore includes ".codex/everos-memory.md"
.gitignore includes ".codex/memory-brain.md"
.gitignore includes ".codex/memory-brain.json"
```

- [ ] **Step 6: Security check**

Run:

```bash
rg -n "sk-|api_key|API_KEY|EVEROS_LLM__API_KEY|EVEROS_MULTIMODAL__API_KEY|EVEROS_EMBEDDING__API_KEY|EVEROS_RERANK__API_KEY" .codex docs Sources Tests
```

Expected result: no real API key values appear. Placeholder environment variable names may appear in documentation only.

---

## Self-Review

- Spec coverage: relation model, relation rendering, suggestion queue, project sync, backups, and safety checks are covered by Tasks 1-6.
- Placeholder scan: no unresolved placeholders are present.
- Type consistency: relation, suggestion, renderer, state, and UI names match across tasks.
- Scope check: this plan is one coherent feature because each task supports the same memory graph and Codex sync workflow.
