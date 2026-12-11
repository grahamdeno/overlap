import Foundation

/// Reads Army address book names like "George A MAJ USARMY T2COM HQ (USA) Kilgore".
/// Only names that clearly follow that pattern (they contain "USARMY" and "(USA)") are read;
/// anything else is left as it is.
struct DirectoryName: Equatable {
    var first: String
    var last: String
    /// A military rank like "MAJ", or nil.
    var rank: String?
    /// "US Army", "US Army (CTR)" or "US Army (CIV)".
    var org: String

    /// "George Kilgore"
    var plainName: String { "\(first) \(last)" }

    /// "MAJ George Kilgore, US Army"
    var label: String { (rank.map { "\($0) " } ?? "") + plainName + ", " + org }

    static let ranks: Set<String> = [
        "PVT", "PV1", "PV2", "PFC", "SPC", "CPL", "SGT", "SSG", "SFC", "MSG", "1SG", "SGM", "CSM", "SMA",
        "WO1", "CW2", "CW3", "CW4", "CW5",
        "2LT", "1LT", "CPT", "MAJ", "LTC", "COL", "BG", "MG", "LTG", "GEN",
    ]

    static func parse(_ raw: String) -> DirectoryName? {
        let text = raw.trimmingCharacters(in: .whitespaces)
        guard let usaRange = text.range(of: "(USA)") else { return nil }
        let before = text[..<usaRange.lowerBound]
        let last = text[usaRange.upperBound...].trimmingCharacters(in: .whitespaces)
        var tokens = before.split(separator: " ").map(String.init)
        guard let armyIndex = tokens.firstIndex(of: "USARMY"), armyIndex > 0, !last.isEmpty else { return nil }
        tokens = Array(tokens[..<armyIndex])
        // The word just before USARMY is the rank, or CTR / CIV.
        var rank: String? = nil
        var org = "US Army"
        if let tag = tokens.last?.uppercased() {
            if ranks.contains(tag) {
                rank = tag
                tokens.removeLast()
            } else if tag == "CTR" || tag == "CIV" {
                org = "US Army (\(tag))"
                tokens.removeLast()
            }
        }
        guard let firstToken = tokens.first else { return nil }
        // A name in parentheses is the one they go by: "Marvin Kevin (Kevin)" -> Kevin.
        let goesBy = tokens.first { $0.hasPrefix("(") && $0.hasSuffix(")") && $0.count > 2 }
            .map { String($0.dropFirst().dropLast()) }
        let first = goesBy ?? firstToken
        return DirectoryName(first: first, last: last, rank: rank, org: org)
    }
}
