import Foundation
import simd

public enum MemoryKeywordCategory: String, CaseIterable, Codable, Sendable {
    case investing
    case company
    case risk
    case agent
    case model
    case memory
}

public struct MemoryKeyword: Identifiable, Equatable, Codable, Sendable {
    public var id: String
    public var title: String
    public var category: MemoryKeywordCategory
    public var query: String
    public var weight: Float
    public var isEnabled: Bool

    public init(
        id: String,
        title: String,
        category: MemoryKeywordCategory,
        query: String,
        weight: Float,
        isEnabled: Bool = true
    ) {
        self.id = id
        self.title = title
        self.category = category
        self.query = query
        self.weight = weight
        self.isEnabled = isEnabled
    }

    enum CodingKeys: String, CodingKey {
        case id
        case title
        case category
        case query
        case weight
        case isEnabled
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        title = try container.decode(String.self, forKey: .title)
        category = try container.decode(MemoryKeywordCategory.self, forKey: .category)
        query = try container.decode(String.self, forKey: .query)
        weight = try container.decode(Float.self, forKey: .weight)
        isEnabled = try container.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? true
    }

    public static let defaultInvestmentAgentKeywords: [MemoryKeyword] = [
        MemoryKeyword(id: "value-investing", title: "value investing", category: .investing, query: "What value investing principles should the agent remember for Wes?", weight: 1.00),
        MemoryKeyword(id: "hong-kong-equities", title: "Hong Kong equities", category: .investing, query: "Which Hong Kong equity preferences and market habits should the agent remember?", weight: 0.94),
        MemoryKeyword(id: "core-pe", title: "core PE", category: .investing, query: "What core PE valuation constraints does Wes use?", weight: 0.78),
        MemoryKeyword(id: "dividend-yield", title: "dividend yield", category: .investing, query: "What dividend yield preferences should the investment agent remember?", weight: 0.84),
        MemoryKeyword(id: "buybacks", title: "buybacks", category: .investing, query: "How does Wes think about buybacks in investment research?", weight: 0.72),
        MemoryKeyword(id: "business-moat", title: "business moat", category: .investing, query: "What business moat criteria should be remembered for Wes?", weight: 0.82),
        MemoryKeyword(id: "Tencent", title: "Tencent", category: .company, query: "What should the agent remember about Wes tracking Tencent?", weight: 0.95),
        MemoryKeyword(id: "CSPC-Pharmaceutical", title: "CSPC Pharmaceutical", category: .company, query: "What should the agent remember about Wes tracking CSPC Pharmaceutical?", weight: 0.78),
        MemoryKeyword(id: "CMB", title: "CMB", category: .company, query: "What should the agent remember about Wes tracking CMB?", weight: 0.76),
        MemoryKeyword(id: "BOCHK", title: "BOCHK", category: .company, query: "What should the agent remember about Wes tracking BOCHK?", weight: 0.75),
        MemoryKeyword(id: "power-utilities", title: "power utilities", category: .company, query: "What should the agent remember about Wes tracking power utilities?", weight: 0.73),
        MemoryKeyword(id: "downside-risk", title: "downside risk", category: .risk, query: "What downside risks should the agent remember for Wes?", weight: 0.92),
        MemoryKeyword(id: "position-sizing", title: "position sizing", category: .risk, query: "What position sizing rules or preferences should the agent remember for Wes?", weight: 0.90),
        MemoryKeyword(id: "margin-of-safety", title: "margin of safety", category: .risk, query: "What margin of safety rules should be remembered for Wes?", weight: 0.78),
        MemoryKeyword(id: "drawdown-control", title: "drawdown control", category: .risk, query: "What drawdown control preferences should the agent remember?", weight: 0.68),
        MemoryKeyword(id: "portfolio-risk", title: "portfolio risk", category: .risk, query: "What portfolio risk context should be remembered for Wes?", weight: 0.70),
        MemoryKeyword(id: "Codex", title: "Codex", category: .agent, query: "What memory should Codex load for this project?", weight: 0.88),
        MemoryKeyword(id: "investment-agent", title: "investment agent", category: .agent, query: "What should the local investment agent remember about Wes?", weight: 0.86),
        MemoryKeyword(id: "quant-risk", title: "quant risk", category: .agent, query: "What quant risk system context should the agent remember?", weight: 0.82),
        MemoryKeyword(id: "dashboard", title: "dashboard", category: .agent, query: "What dashboard and workflow context should be remembered?", weight: 0.60),
        MemoryKeyword(id: "Ollama", title: "Ollama", category: .model, query: "What local Ollama configuration should be remembered?", weight: 0.78),
        MemoryKeyword(id: "Qwen", title: "Qwen", category: .model, query: "What local Qwen model preferences should be remembered?", weight: 0.82),
        MemoryKeyword(id: "vLLM", title: "vLLM", category: .model, query: "What vLLM endpoint preferences should be remembered?", weight: 0.62),
        MemoryKeyword(id: "LM-Studio", title: "LM Studio", category: .model, query: "What LM Studio endpoint preferences should be remembered?", weight: 0.62),
        MemoryKeyword(id: "EverOS", title: "EverOS", category: .memory, query: "What EverOS memory-layer configuration and usage should be remembered?", weight: 0.95),
        MemoryKeyword(id: "memory-search", title: "memory search", category: .memory, query: "What should be remembered about memory search and retrieval?", weight: 0.80),
        MemoryKeyword(id: "memory-editing", title: "memory editing", category: .memory, query: "What should be remembered about editing and syncing memory files?", weight: 0.74),
        MemoryKeyword(id: "project-sync", title: "project sync", category: .memory, query: "What should be remembered about syncing EverOS memory into Codex projects?", weight: 0.82)
    ]
}

public struct MemoryBrainConfiguration: Equatable, Codable, Sendable {
    public var version: Int
    public var keywords: [MemoryKeyword]

    public init(version: Int = 1, keywords: [MemoryKeyword]) {
        self.version = version
        self.keywords = keywords
    }

    public static let defaultInvestmentAgent = MemoryBrainConfiguration(
        keywords: MemoryKeyword.defaultInvestmentAgentKeywords
    )

    public func normalized() -> MemoryBrainConfiguration {
        var usedIDs = Set<String>()
        let cleaned = keywords.compactMap { keyword -> MemoryKeyword? in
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

        return MemoryBrainConfiguration(version: version, keywords: cleaned)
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

public struct MemoryBrainNode: Identifiable, Equatable, Sendable {
    public let id: String
    public let keyword: MemoryKeyword
    public let position: SIMD3<Float>
    public let radius: Float
    public let visualGroup: Int
}

public struct MemoryBrainEdge: Equatable, Sendable {
    public let fromID: String
    public let toID: String
    public let weight: Float
}

public struct MemoryBrainGraph: Equatable, Sendable {
    public let nodes: [MemoryBrainNode]
    public let edges: [MemoryBrainEdge]
}

public enum MemoryBrainLayout {
    public static func generate(keywords: [MemoryKeyword]) -> MemoryBrainGraph {
        let enabledKeywords = keywords.filter(\.isEnabled)
        let radii = enabledKeywords.map { 0.055 + $0.weight * 0.055 }
        var positions = enabledKeywords.indices.map { position(for: $0, count: enabledKeywords.count) }
        relax(&positions, radii: radii)

        let nodes = enabledKeywords.enumerated().map { index, keyword in
            MemoryBrainNode(
                id: keyword.id,
                keyword: keyword,
                position: positions[index],
                radius: radii[index],
                visualGroup: MemoryKeywordCategory.allCases.firstIndex(of: keyword.category) ?? 0
            )
        }
        return MemoryBrainGraph(nodes: nodes, edges: edges(for: enabledKeywords))
    }

    /// Deterministic pairwise repulsion: the parametric spiral above can drop
    /// two nodes almost on top of each other (orbs and labels then blur into
    /// one clump), so push any pair closer than a minimum separation apart
    /// until the layout settles.
    private static func relax(_ positions: inout [SIMD3<Float>], radii: [Float]) {
        guard positions.count > 1 else { return }
        for _ in 0..<60 {
            var moved = false
            for i in positions.indices {
                for j in (i + 1)..<positions.count {
                    let minDistance = (radii[i] + radii[j]) * 2.0 + 0.34
                    var delta = positions[j] - positions[i]
                    var distance = simd_length(delta)
                    if distance < 1e-4 {
                        delta = SIMD3<Float>(0.02 * Float(i + 1), 0.015, -0.02)
                        distance = simd_length(delta)
                    }
                    guard distance < minDistance else { continue }
                    let push = (minDistance - distance) / 2
                    let direction = delta / distance
                    positions[i] -= direction * push
                    positions[j] += direction * push
                    moved = true
                }
            }
            if !moved { break }
        }
    }

    private static func position(for index: Int, count: Int) -> SIMD3<Float> {
        guard count > 0 else { return .zero }

        let hemisphere: Float = index.isMultiple(of: 2) ? -1 : 1
        let lobeIndex = index / 2
        let lobeCount = max(1, (count + 1) / 2)
        let turn = Float(lobeIndex) / Float(lobeCount)
        let angle = turn * Float.pi * 2
        let layer = Float(index % 5) / 4
        let shell = 0.64 + layer * 0.30

        let x = hemisphere * (0.78 + 0.74 * cos(angle) * shell)
        let y = 1.18 * sin(angle) * shell + 0.16 * sin(angle * 2)
        let z = 0.86 * cos(angle * 1.7 + hemisphere * 0.35) * shell

        return SIMD3<Float>(x, y, z)
    }

    private static func edges(for keywords: [MemoryKeyword]) -> [MemoryBrainEdge] {
        guard keywords.count > 1 else { return [] }

        var edges: [MemoryBrainEdge] = []
        var seen = Set<String>()

        func add(_ from: Int, _ to: Int, weight: Float) {
            guard from != to, keywords.indices.contains(from), keywords.indices.contains(to) else { return }
            let a = keywords[from].id
            let b = keywords[to].id
            let key = a < b ? "\(a)|\(b)" : "\(b)|\(a)"
            guard !seen.contains(key) else { return }
            seen.insert(key)
            edges.append(MemoryBrainEdge(fromID: a, toID: b, weight: weight))
        }

        for index in keywords.indices {
            add(index, (index + 1) % keywords.count, weight: 0.48)
            add(index, (index + 3) % keywords.count, weight: 0.30)
        }

        for category in MemoryKeywordCategory.allCases {
            let categoryIndices = keywords.indices.filter { keywords[$0].category == category }
            for pairIndex in 0..<max(0, categoryIndices.count - 1) {
                add(categoryIndices[pairIndex], categoryIndices[pairIndex + 1], weight: 0.74)
            }
        }

        return edges
    }
}

public enum MemoryBrainCurvePath {
    public static func sample(
        from: SIMD3<Float>,
        to: SIMD3<Float>,
        seed: String,
        weight: Float,
        segments: Int
    ) -> [SIMD3<Float>] {
        let segmentCount = max(2, segments)
        let control = controlPoint(from: from, to: to, seed: seed, weight: weight)
        return (0...segmentCount).map { index in
            let t = Float(index) / Float(segmentCount)
            let inverse = 1 - t
            return inverse * inverse * from + 2 * inverse * t * control + t * t * to
        }
    }

    private static func controlPoint(
        from: SIMD3<Float>,
        to: SIMD3<Float>,
        seed: String,
        weight: Float
    ) -> SIMD3<Float> {
        let chord = to - from
        let distance = max(simd_length(chord), 0.001)
        let direction = chord / distance
        let hash = stableHash(seed)
        let sign: Float = hash.isMultiple(of: 2) ? 1 : -1
        let twist = Float(Int(hash % 1000)) / 1000 - 0.5

        var side = simd_cross(direction, SIMD3<Float>(0, 1, 0))
        if simd_length(side) < 0.001 {
            side = simd_cross(direction, SIMD3<Float>(0, 0, 1))
        }
        side = simd_normalize(side)
        let lift = simd_normalize(simd_cross(side, direction))

        let clampedWeight = min(max(weight, 0), 1)
        let bend = min(0.72, max(0.08, distance * (0.12 + clampedWeight * 0.08)))
        let liftAmount = bend * (0.74 + abs(twist) * 0.32)
        let sideAmount = bend * (0.24 + abs(twist) * 0.30) * sign

        return (from + to) / 2 + lift * liftAmount + side * sideAmount
    }

    private static func stableHash(_ text: String) -> UInt64 {
        var hash: UInt64 = 14_695_981_039_346_656_037
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash &*= 1_099_511_628_211
        }
        return hash
    }
}

public enum MemoryBrainKeywordSuggester {
    public static func suggest(
        from text: String,
        existingTitles: Set<String>,
        limit: Int
    ) -> [MemoryKeyword] {
        let normalizedText = text.lowercased()
        let existing = Set(existingTitles.map { $0.lowercased() })
        let seedKeywords = MemoryKeyword.defaultInvestmentAgentKeywords
        var suggestions: [MemoryKeyword] = []
        var seen = existing

        for keyword in seedKeywords {
            let titleKey = keyword.title.lowercased()
            guard !seen.contains(titleKey) else { continue }
            guard normalizedText.contains(titleKey) else { continue }
            suggestions.append(keyword)
            seen.insert(titleKey)
            if suggestions.count >= limit { break }
        }

        return suggestions
    }
}
