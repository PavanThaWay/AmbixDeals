import Foundation
import Testing

@testable import AmbixDeals

private func dealJSON(paidBy: String?) -> String {
    let extra = paidBy.map { #","paidBy":\#($0)"# } ?? ""
    return #"{"id":"deal-x","name":"Minimal","discount":{"kind":"flatPercentOff","percent":5}\#(extra)}"#
}

private func decode(_ paidBy: String?) throws -> Deal {
    try JSONDecoder().decode(Deal.self, from: Data(dealJSON(paidBy: paidBy).utf8))
}

@Suite("Deal.paidBy")
struct DealPaidByTests {
    @Test func absentIsNil() throws {
        #expect(try decode(nil).paidBy == nil)
    }

    @Test func storeReads() throws {
        #expect(try decode(#"{"by":"store"}"#).paidBy == .store)
    }

    @Test func makerIsTrimmed() throws {
        let deal = try decode(#"{"by":"maker","maker":"  PM USA ","program":"multiPack"}"#)
        #expect(deal.paidBy == .maker(name: "PM USA", program: .multiPack))
    }

    @Test(arguments: [("buydown", DealPaidByProgram.buydown), ("coupon", .coupon),
                      ("other", .other), ("multiPack", .multiPack)])
    func everyProgramReads(raw: String, program: DealPaidByProgram) throws {
        let deal = try decode(#"{"by":"maker","maker":"Altria","program":"\#(raw)"}"#)
        #expect(deal.paidBy == .maker(name: "Altria", program: program))
    }

    @Test func fortyCharacterMakerIsKept() throws {
        let name = String(repeating: "a", count: 40)
        let deal = try decode(#"{"by":"maker","maker":"\#(name)","program":"coupon"}"#)
        #expect(deal.paidBy == .maker(name: name, program: .coupon))
    }

    static let malformed: [String] = [
        #"{"by":"maker","maker":"","program":"buydown"}"#,
        #"{"by":"maker","maker":"   ","program":"buydown"}"#,
        #"{"by":"maker","maker":"\#(String(repeating: "a", count: 41))","program":"buydown"}"#,
        #"{"by":"maker","maker":"PM USA","program":"loyalty"}"#,
        #"{"by":"maker","maker":"PM USA"}"#,
        #"{"by":"x"}"#,
        #""maker""#,
        "7",
        "[]",
    ]

    @Test(arguments: malformed)
    func malformedDropsOnlyPaidBy(paidBy: String) throws {
        let deal = try decode(paidBy)
        #expect(deal.id == "deal-x")
        #expect(deal.discount == .flatPercentOff(percent: 5))
        #expect(deal.paidBy == nil)
    }

    @Test func sanitizerPassesTheMapThrough() {
        let raw: [String: Any] = [
            "name": "Minimal",
            "discount": ["kind": "flatPercentOff", "percent": 5],
            "paidBy": ["by": "maker", "maker": " RAI ", "program": "buydown"],
        ]
        let deal = DealDocumentSanitizer.decodeDeal(raw, id: "d1")
        #expect(deal?.paidBy == .maker(name: "RAI", program: .buydown))
    }

    @Test func sanitizerStoreAndMalformed() {
        let base: [String: Any] = ["name": "M", "discount": ["kind": "flatPercentOff", "percent": 5]]
        var store = base; store["paidBy"] = ["by": "store"]
        #expect(DealDocumentSanitizer.decodeDeal(store, id: "d1")?.paidBy == .store)
        var bad = base; bad["paidBy"] = ["by": "maker", "maker": "", "program": "other"]
        let deal = DealDocumentSanitizer.decodeDeal(bad, id: "d1")
        #expect(deal?.id == "d1")
        #expect(deal?.paidBy == nil)
    }
}
