import Foundation

struct RecognizedLine {
    let text: String
    let rect: CGRect
    var confidence: Float = 1
}

enum LabTable {
    static let aliases = [
        "Hematíes": "RBC|eritrocitos|hematíes|red blood cells",
        "Hematocrito": "HCT|HTO|PCV", "Hemoglobina": "HGB|HB",
        "Leucocitos": "WBC|leucos", "Plaquetas": "PLT|PLQ",
        "Cayados": "BAND", "Segmentados": "NEU|NEUT|neutrófilos",
        "Linfocitos": "LYM|LYMPH|LIN", "Monocitos": "MON|MONO",
        "Eosinófilos": "EOS", "Basófilos": "BASO|BAS",
        "Glucosa": "GLU|glucemia", "Creatinina": "CREA|CRE|CREAT",
        "Proteínas totales": "TP|PROT|total proteins|T PRO",
        "Albúmina": "ALB", "Globulinas totales": "GLOB|globulinas",
        "GOT": "AST|AST GOT|GOT AST", "GPT": "ALT|ALT GPT|GPT ALT",
        "Fosfatasa alcalina total": "ALP|ALKP|FA|fosfatasa alcalina|alkaline phosphatase",
        "CPK": "CK|creatine kinase", "Bilirrubina total": "TBIL|BILT|BIL T",
        "Colesterol total": "CHOL|CHOL T|colesterol|cholesterol",
        "Triglicéridos": "TRIG|TG", "Amilasa": "AMYL", "Lipasa": "LIPA",
        "Calcio total": "Ca|calcio|calcium", "Calcio iónico": "iCa",
        "Fósforo inorgánico": "PHOS|fosforo|phosphorus",
        "Potasio": "K", "Sodio": "Na", "Cloro": "Cl|cloruro",
        "T4 Total": "T4|TT4", "T4 libre": "FT4", "TSH Canina": "TSH",
        "VPM": "MPV", "Densidad": "USG|densidad urinaria"
    ]

    static func key(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .replacingOccurrences(of: "[^a-z0-9]", with: "", options: .regularExpression)
    }

    static func unit(_ raw: String) -> String {
        let s = raw.lowercased().replacingOccurrences(of: "µ", with: "u")
            .replacingOccurrences(of: "μ", with: "u").replacingOccurrences(of: "×", with: "x")
            .replacingOccurrences(of: "³", with: "^3").replacingOccurrences(of: "⁶", with: "^6")
            .replacingOccurrences(of: "⁹", with: "^9").replacingOccurrences(of: "¹²", with: "^12")
            .replacingOccurrences(of: " ", with: "")
        switch s {
        case "k/ul","10^3/ul","x10^3/ul","10^9/l","x10^9/l": return "k/ul"
        case "m/ul","10^6/ul","x10^6/ul","10^12/l","x10^12/l": return "m/ul"
        case "iu/l","ui/l": return "u/l"
        case "s","sec": return "seg"
        default: return s
        }
    }

    // Vision and PDFKit both use bottom-left coordinates here.
    static func rows(_ parts: [RecognizedLine]) -> [[RecognizedLine]] {
        var groups = [[RecognizedLine]]()
        for item in parts.sorted(by: { $0.rect.midY > $1.rect.midY }) {
            if let i = groups.indices.last, let first = groups[i].first,
               abs(first.rect.midY - item.rect.midY) <= min(first.rect.height, item.rect.height) * 0.65 {
                groups[i].append(item)
            } else {
                groups.append([item])
            }
        }
        return groups.map { $0.sorted { $0.rect.minX < $1.rect.minX } }
    }

    static func parse(_ parts: [RecognizedLine], catalog: [Parameter], species: Species, age: String) -> [Observation] {
        var index = [String: Parameter]()
        for p in catalog where p.species == species.rawValue && (p.age == nil || p.age == age) {
            let extra = (aliases[p.name] ?? "").components(separatedBy: "|")
            for title in [p.name, AppLanguage.en(p.name)] + extra + p.aliases {
                let k = key(title)
                if k.isEmpty { continue }
                if let old = index[k], old.limits != nil { continue }
                index[k] = p
            }
        }
        // Never skip over a comparator, a reference interval or another result.
        let pattern = #"(?i)^\s*[:=]*\s*(?:[HL↑↓*]\s*)?([+-]?\d+(?:[.,]\d+)?)(?![\d.,])(?:\s*[HL↑↓*](?=\s|$))?\s*(.*)$"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        var result = [Observation]()
        var seen = Set<String>()
        for cells in rows(parts) {
            let text = cells.map(\.text).joined(separator: " ")
            guard !text.isEmpty else { continue }
            let ns = text as NSString
            // Match the longest known label ending before a number, including T4 and B12.
            var match: (Parameter, Double, String, Int)?
            for offset in 1..<min(ns.length + 1, 84) {
                guard offset < ns.length, (48...57).contains(Int(ns.character(at: offset))) else { continue }
                let prefix = ns.substring(to: offset)
                if prefix.last?.isNumber == true || prefix.hasSuffix(",") || prefix.hasSuffix(".") { continue }
                let label = prefix.replacingOccurrences(of: #"(?i)(?:\s+[HL])?[\s:*↑↓=]+$"#, with: "", options: .regularExpression)
                if prefix.range(of: #"[<>≤≥]|[−–-]\s*$"#, options: .regularExpression) != nil { break }
                if label.contains("/") && !["albuminaglobulinas","albuminglobulinratio","indicealbglob","agratio","astgot","gotast","altgpt","gptalt"].contains(key(label)) { continue }
                guard let p = index[key(label)] else { continue }
                let tail = ns.substring(from: offset)
                guard let m = regex.firstMatch(in: tail, range: NSRange(location: 0, length: (tail as NSString).length)),
                      let v = Double((tail as NSString).substring(with: m.range(at: 1)).replacingOccurrences(of: ",", with: ".")), v.isFinite else { break }
                let rest = (tail as NSString).substring(with: m.range(at: 2))
                let unitFirst = rest.range(of: #"^10(?:\^|³|⁶|⁹|¹²)"#, options: .regularExpression) != nil
                if !unitFirst && rest.range(of: #"^(?:[-–—−]|to\b|a\b|\d)"#, options: [.regularExpression,.caseInsensitive]) != nil {
                    // A result followed by a printed range can be retained for unit checking.
                    guard rest.range(of: #"^\d+(?:[.,]\d+)?\s*[-–—]\s*\d"#, options: .regularExpression) != nil else { break }
                }
                match = (p,v,rest,offset)
                break
            }
            guard let (p,v,rest,offset) = match, !seen.contains(p.id) else { continue }
            var cursor = 0
            let cell = cells.first { item in
                cursor += (item.text as NSString).length + 1
                return cursor > offset
            } ?? cells[0]
            let expected = unit(p.unit ?? "")
            let unitText = rest.replacingOccurrences(of: #"^\d+(?:[.,]\d+)?\s*[-–—]\s*\d+(?:[.,]\d+)?\s+"#, with: "", options: .regularExpression)
            let tokens = unitText.split(whereSeparator: { $0.isWhitespace }).prefix(5)
            let confirmed = !expected.isEmpty && (1...5).contains { n in
                let candidate = tokens.prefix(n).joined().trimmingCharacters(in: CharacterSet(charactersIn: "()[]"))
                return unit(candidate) == expected
            }
            let dimensionless = ["Densidad", "pH", "Índice Alb/Glob", "Albúmina/globulinas"].contains(p.name) && rest.isEmpty
            var status: Status = .unchecked
            if (confirmed || dimensionless), cells.allSatisfy({ $0.confidence >= 0.5 }), let limits = p.limits {
                if let low = limits.min, v < low || (v == low && !limits.minInclusive) { status = .low }
                else if let high = limits.max, v > high || (v == high && !limits.maxInclusive) { status = .high }
                else { status = .normal }
            }
            result.append(Observation(parameter: p, value: v, rect: cell.rect, status: status))
            seen.insert(p.id)
        }
        return result
    }
}
