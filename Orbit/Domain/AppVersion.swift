nonisolated struct AppVersion: Comparable, Hashable, Codable, CustomStringConvertible {
    let description: String
    private let numbers: [Int]

    init?(_ text: String) {
        let parts = text.split(separator: ".", omittingEmptySubsequences: false)
        var numbers = parts.compactMap { $0.allSatisfy(\.isWholeNumber) ? Int($0) : nil }
        guard numbers.count == parts.count, !numbers.isEmpty else { return nil }
        while numbers.last == 0 { numbers.removeLast() }
        description = text
        self.numbers = numbers
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        guard let version = Self(try container.decode(String.self)) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Not a version")
        }
        self = version
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(description)
    }

    static func == (left: Self, right: Self) -> Bool { left.numbers == right.numbers }

    static func < (left: Self, right: Self) -> Bool { left.numbers.lexicographicallyPrecedes(right.numbers) }

    func hash(into hasher: inout Hasher) { hasher.combine(numbers) }
}
