import Foundation

/// Which program a maker-funded discount belongs to.
public enum DealPaidByProgram: String, Sendable, Equatable, CaseIterable {
    case multiPack, buydown, coupon, other
}

/// Who funds a deal's discount: the store, or a tobacco maker. Read from the deal's top-level
/// `paidBy` map (`{by:"store"}` or `{by:"maker", maker, program}`).
///
/// Lenient on purpose: the Portal wrote it, so anything malformed is DROPPED (`Deal.paidBy`
/// becomes nil) and never fails the deal's decode. Callers treat nil as the store.
public enum DealPaidBy: Sendable, Equatable, Decodable {
    case store
    case maker(name: String, program: DealPaidByProgram)

    /// Longest maker name kept, counted after trimming.
    public static let makerNameLimit = 40

    private enum CodingKeys: String, CodingKey { case by, maker, program }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        switch try container.decode(String.self, forKey: .by) {
        case "store":
            self = .store
        case "maker":
            let name = try container.decode(String.self, forKey: .maker)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty, name.count <= DealPaidBy.makerNameLimit else {
                throw DecodingError.dataCorruptedError(
                    forKey: .maker, in: container, debugDescription: "maker name out of range")
            }
            let raw = try container.decode(String.self, forKey: .program)
            guard let program = DealPaidByProgram(rawValue: raw) else {
                throw DecodingError.dataCorruptedError(
                    forKey: .program, in: container, debugDescription: "unknown program")
            }
            self = .maker(name: name, program: program)
        default:
            throw DecodingError.dataCorruptedError(
                forKey: .by, in: container, debugDescription: "unknown payer")
        }
    }
}
