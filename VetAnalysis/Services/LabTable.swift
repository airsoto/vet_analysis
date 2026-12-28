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
        "Leucocitos": "WBC|leucos", "Plaquetas": "PLT|PLQ|Platelet Count|Thrombocytes",
        "Cayados": "BAND", "Segmentados": "NEU|NEUT|neutrófilos",
        "Linfocitos": "LYM|LYMPH|LIN", "Monocitos": "MON|MONO",
        "Eosinófilos": "EOS", "Basófilos": "BASO|BAS",
        "Glucosa": "GLU|glucemia", "Creatinina": "CREA|CRE|CREAT",
        "Proteínas totales": "TP|PROT|total proteins|T PRO",
        "Albúmina": "ALB", "Globulinas totales": "GLOB|globulinas|Globulin",
        "GOT": "AST|AST SGOT|SGOT|AST GOT|GOT AST", "GPT": "ALT|ALT SGPT|SGPT|ALT GPT|GPT ALT",
        "Fosfatasa alcalina total": "ALP|ALKP|Alk Phosphatase|ALK PHOS|FA|fosfatasa alcalina|alkaline phosphatase",
        "CPK": "CK|creatine kinase", "Bilirrubina total": "TBIL|BILT|BIL T",
        "Colesterol total": "CHOL|CHOL T|colesterol|cholesterol",
        "Triglicéridos": "TRIG|TG|Triglyceride", "Amilasa": "AMYL", "Lipasa": "LIPA",
        "Calcio total": "Ca|calcio|calcium", "Calcio iónico": "iCa",
        "Fósforo inorgánico": "PHOS|fosforo|phosphorus",
        "Potasio": "K", "Sodio": "Na", "Cloro": "Cl|cloruro",
        "T4 Total": "T4|TT4", "T4 libre": "FT4", "TSH Canina": "TSH",
        "VCM": "MCV|volumen corpuscular medio", "HCM": "MCH|hemoglobina corpuscular media", "CHCM": "MCHC|concentración de hemoglobina corpuscular media",
        "Magnesio total": "Mg|Magnesium|Magnesio", "Índice Alb/Glob": "A/G ratio|A/G|Alb/Glob",
        "VPM": "MPV|volumen plaquetario medio", "Densidad": "USG|densidad urinaria|urine specific gravity|specific gravity"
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

    static func factor(from source: String, to target: String) -> Double? {
        let a = unit(source), b = unit(target)
        guard !a.isEmpty, !b.isEmpty else { return nil }
        if a == b { return 1 }
        switch (a,b) {
        case ("g/l","g/dl"): return 0.1
        case ("g/dl","g/l"): return 10
        case ("mg/l","mg/dl"): return 0.1
        case ("mg/dl","mg/l"): return 10
        default: return nil
        }
    }

    static func classify(_ v: Double, _ limits: ReferenceLimits) -> Status {
        if let low = limits.min, v < low || (v == low && !limits.minInclusive) { return .low }
        if let high = limits.max, v > high || (v == high && !limits.maxInclusive) { return .high }
        return .normal
    }

    static func confirmUnit(_ observation: Observation, as chosen: String) -> Observation {
        guard observation.issue == "Unidad no confirmada",
              let limits = observation.parameter.limits,
              let expected = observation.parameter.unit,
              let f = factor(from: chosen, to: expected) else { return observation }
        var copy = observation
        copy.sourceValue = observation.sourceValue ?? observation.value
        copy.sourceUnit = chosen
        copy.value = (copy.sourceValue ?? observation.value) * f
        copy.status = classify(copy.value, limits)
        copy.issue = nil
        copy.manuallyConfirmed = true
        return copy
    }

    static func metadata(_ parts: [RecognizedLine]) -> (names: [String], species: [Species]) {
        let lines = rows(parts.filter { $0.confidence >= 0.5 }).map { $0.map(\.text).joined(separator: " ") }
        var names = [String](), species = [Species]()
        func capture(_ pattern: String, _ line: String) -> String? {
            guard let regex = try? NSRegularExpression(pattern: pattern),
                  let match = regex.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)),
                  let range = Range(match.range(at: 1), in: line) else { return nil }
            return String(line[range]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        for (position, line) in lines.prefix(35).enumerated() {
            if !key(line).contains("propietario"), !key(line).contains("owner"), let value = capture(#"(?i)(?:^|\s)(?:nombre\s+(?:del\s+)?paciente|patient\s+name|animal\s+name|nombre\s+(?:del\s+)?animal|paciente|patient|nombre)\s*[:=]\s*(.+?)(?=\s+(?:especie|species|raza|breed|sexo|sex|edad|age|propietario|owner|id|fecha|date)\s*:|$)"#, line),
               !value.isEmpty, value.count <= 80, !names.contains(where: { key($0) == key(value) }) {
                names.append(value)
            }
            if let raw = capture(#"(?i)(?:^|\s)(?:especie|species)\s*[:=]\s*(.+?)(?=\s+(?:raza|breed|sex|sexo|edad|age|fecha|date)\s*:|$)"#, line) {
                let name = key(raw)
                let synonyms: [String: Species] = ["cattle": .cow, "bovine": .cow, "bovino": .cow,
                    "equine": .horse, "equino": .horse, "porcino": .pig, "swine": .pig, "porcine": .pig,
                    "ovine": .sheep, "ovino": .sheep, "caprine": .goat, "caprino": .goat,
                    "potbelliedpig": .potbelly, "struthiocamelus": .ostrich, "lamaglama": .llama]
                let known = synonyms[name] ?? Species.allCases.first { item in
                    name == key(item.title) || name == key(AppLanguage.en(item.title)) ||
                    (item.scientific.map { key($0) == name } ?? false)
                }
                if let known, !species.contains(known) { species.append(known) }
            }
            let headerSpecies = position < 4 ? capture(#"(?i)\b(canine|feline|canina|felina|canino|felino)\b"#, line) : nil
            if let value = capture(#"(?i)(?:^|\s)(?:especie|species)\s*[:=]?\s*(canino|canina|canine|perro|dog|felino|felina|feline|gato|cat)\b"#, line) ?? headerSpecies {
                let found: Species = ["canino","canina","canine","perro","dog"].contains(key(value)) ? .dog : .cat
                if !species.contains(found) { species.append(found) }
            }
        }
        return (names, species)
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

    static func parse(_ parts: [RecognizedLine], catalog: [Parameter], species: Species, age: String, urineHint: Bool = false) -> [Observation] {
        let grouped = rows(parts)
        // When panels share a page, keep urine findings out of blood reference ranges.
        var urinary = urineHint || isUrine(parts)
        if urinary, let firstPanel = grouped.compactMap({ panel($0) }).first { urinary = firstPanel }
        var urineParameters = [String: Parameter]()
        var percentages = [String: Parameter]()
        var index = [String: Parameter]()
        let isGasometry = parts.contains {
            let s = key($0.text)
            return s.contains("gasometr") || s.contains("bloodgas") || s.contains("arterial") || s.contains("pco2") || s.contains("paco2")
        }
        for p in catalog where p.species == species.rawValue && (p.age == nil || p.age == age) {
            let extra = (aliases[p.name] ?? "").components(separatedBy: "|")
            for title in [p.name, AppLanguage.en(p.name)] + extra + p.aliases {
                let k = key(title)
                if p.category == "Urianálisis" && !k.isEmpty {
                    urineParameters[k] = p
                    if !species.isDogOrCat && (isGasometry || p.name == "pH") { continue }
                }
                if !species.isDogOrCat && p.unit == "%" && !k.isEmpty {
                    if percentages[k] == nil { percentages[k] = p }
                    if index[k] != nil { continue }
                }
                if !species.isDogOrCat && p.unit != "%" && index[k]?.unit == "%" {
                    index[k] = p
                    continue
                }
                if k == "ag" && p.name == "Índice Alb/Glob" && isGasometry { continue }
                if k.isEmpty || (p.name == "pH arterial" && k == "ph" && !isGasometry) { continue }
                if isGasometry && k == "ph" && p.name == "pH arterial" { index[k] = p; continue }
                if let old = index[k], old.limits != nil { continue }
                index[k] = p
            }
        }
        // Never skip over a comparator, a reference interval or another result.
        let pattern = #"(?i)^\s*[:=]*\s*(?:[HL↑↓*]\s*)?([+-]?\d+(?:[.,]\d+)?)(?![\d.,])(?:\s*[HL↑↓*](?=\s|$))?\s*(.*)$"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        var result = [Observation]()
        var seen = Set<String>()
        let bloodParameters = index
        for cells in grouped {
            if let section = panel(cells) { urinary = section }
            index = urinary ? urineParameters : bloodParameters
            let original = cells.map(\.text).joined(separator: " ")
            let text = original.replacingOccurrences(of: #"(?:[.·…]\s*){2,}"#, with: " ", options: .regularExpression)
                .trimmingCharacters(in: .whitespaces)
            if let extra = supplemental(text, cells: cells, species: species, urine: urinary),
               !(extra.parameter.name == "BUN" && index["bun"] != nil) {
                if seen.insert(extra.parameter.id).inserted { result.append(extra) }
                continue
            }
            guard !text.isEmpty else { continue }
            let ns = text as NSString
            // Match the longest known label ending before a number, including T4 and B12.
            var match: (Parameter, Double, String, Int, String?)?
            for offset in 1..<min(ns.length + 1, 84) {
                guard offset < ns.length, (48...57).contains(Int(ns.character(at: offset))) else { continue }
                let prefix = ns.substring(to: offset)
                if prefix.last?.isNumber == true || prefix.hasSuffix(",") || prefix.hasSuffix(".") { continue }
                let label = prefix.replacingOccurrences(of: #"(?i)(?:\s+[HL])?[\s:*↑↓=]+$"#, with: "", options: .regularExpression)
                if prefix.range(of: #"[<>≤≥]|[−–-]\s*$"#, options: .regularExpression) != nil { break }
                var lookup = label
                var prefixUnit: String? = nil
                if let range = label.range(of: #"\s*[\(\[][^()\[\]]+[\)\]]\s*$"#, options: .regularExpression) {
                    let possible = String(label[range]).trimmingCharacters(in: CharacterSet(charactersIn: " ()[]"))
                    let shortened = String(label[..<range.lowerBound])
                    if let candidate = index[key(shortened)], factor(from: possible, to: candidate.unit ?? "") != nil {
                        lookup = shortened
                        prefixUnit = possible
                    }
                }
                if lookup.contains("/") && !["albuminaglobulinas","albuminglobulinratio","indicealbglob","agratio","ag","albglob","astsgot","altsgpt","astgot","gotast","altgpt","gptalt"].contains(key(lookup)) { continue }
                let labelKey = key(lookup)
                guard var p = index[labelKey] else { continue }
                if !urinary, (prefix.contains("%") || ns.substring(from: offset).range(of: #"^\d+(?:[.,]\d+)?\s*(?:[HL↑↓*]\s*)?%"#, options: .regularExpression) != nil), let percentage = percentages[labelKey] {
                    p = percentage
                    if prefix.contains("%") { prefixUnit = "%" }
                }
                let tail = ns.substring(from: offset)
                guard let m = regex.firstMatch(in: tail, range: NSRange(location: 0, length: (tail as NSString).length)),
                      let v = Double((tail as NSString).substring(with: m.range(at: 1)).replacingOccurrences(of: ",", with: ".")), v.isFinite else { break }
                let rest = (tail as NSString).substring(with: m.range(at: 2))
                let unitFirst = rest.range(of: #"^10(?:\^|³|⁶|⁹|¹²)"#, options: .regularExpression) != nil
                if !unitFirst && rest.range(of: #"^(?:[-–—−]|to\b|a\b|\d)"#, options: [.regularExpression,.caseInsensitive]) != nil {
                    // A result followed by a printed range can be retained for unit checking.
                    guard rest.range(of: #"^\d+(?:[.,]\d+)?\s*[-–—]\s*\d"#, options: .regularExpression) != nil else { break }
                }
                match = (p,v,rest,offset,prefixUnit)
                break
            }
            guard let (p,v,rest,offset,prefixUnit) = match, !seen.contains(p.id) else { continue }
            var cursor = 0
            let actualOffset = max(offset, (original as NSString).length - ns.length + offset)
            let cell = cells.first { item in
                cursor += (item.text as NSString).length + 1
                return cursor > actualOffset
            } ?? cells[0]
            let expected = p.name == "Densidad" ? "" : (p.unit ?? "")
            let unitText = rest.replacingOccurrences(of: #"^\d+(?:[.,]\d+)?\s*[-–—]\s*\d+(?:[.,]\d+)?\s+"#, with: "", options: .regularExpression)
            let tokens = unitText.split(whereSeparator: { $0.isWhitespace }).prefix(5)
            var foundUnit: String? = prefixUnit
            if foundUnit == nil {
                for n in 1...min(5, max(1, tokens.count)) {
                    let candidate = tokens.prefix(n).joined().trimmingCharacters(in: CharacterSet(charactersIn: "()[]"))
                    if factor(from: candidate, to: expected) != nil { foundUnit = candidate; break }
                }
            }
            let dimensionless = ["UPC", "M:E", "Densidad", "pH", "pH arterial", "Índice Alb/Glob", "Albúmina/globulinas"].contains(p.name) &&
                expected.isEmpty && (rest.isEmpty || rest.range(of: #"^\d+(?:[.,]\d+)?\s*[-–—]\s*\d+(?:[.,]\d+)?$"#, options: .regularExpression) != nil)
            let multiplier = foundUnit.flatMap { factor(from: $0, to: expected) }
            var value = v
            var status: Status = .unchecked
            var issue: String? = nil
            if p.name == "Densidad" && v >= 1000 && v < 1100 { value = v / 1000 }
            if !cells.allSatisfy({ $0.confidence >= 0.5 }) {
                issue = "OCR de baja confianza"
            } else if let limits = p.limits {
                if let multiplier {
                    value = v * multiplier
                    status = classify(value, limits)
                } else if dimensionless {
                    status = classify(value, limits)
                } else {
                    issue = "Unidad no confirmada"
                }
            } else {
                issue = "Sin intervalo numérico aplicable"
            }
            result.append(Observation(parameter: p, value: value, rect: cell.rect, status: status,
                                      sourceValue: v, sourceUnit: foundUnit, issue: issue))
            seen.insert(p.id)
        }
        return result
    }
}

extension LabTable {
    private static let urineLabels = [
        "Obtención de la muestra": "Obtención de la muestra|Collection method|metodo de obtencion|collection method",
        "Nitritos": "Nitritos|Nitrites|nitrite|nit",
        "Proteínas en orina": "Proteínas en orina|Urine protein|proteinas|proteina|protein|pro",
        "Glucosa en orina": "Glucosa en orina|Urine glucose|glucosa|glucose|glu",
        "Cuerpos cetónicos": "Cuerpos cetónicos|Ketones|cetonas|ketones|ket|ketone bodies",
        "Urobilinógeno": "Urobilinógeno|Urobilinogen|urobilinogen|uro",
        "Bilirrubina en orina": "Bilirrubina en orina|Urine bilirubin|bilirrubina|bilirubin|bil",
        "Sangre / hemoglobina / mioglobina": "Sangre / hemoglobina / mioglobina|Blood / hemoglobin / myoglobin|sangre|blood|hemoglobina|hemoglobin|blo",
        "Cilindros hialinos": "Cilindros hialinos|Hyaline casts|hyaline casts",
        "Cilindros granulosos": "Cilindros granulosos|Granular casts|granular casts",
        "Otros cilindros": "Otros cilindros|Other casts|other casts",
        "Leucocitos en orina": "Leucocitos en orina|Urine WBC|leucocitos|wbc|leukocytes|piocitos",
        "Hematíes en orina": "Hematíes en orina|Urine RBC|hematies|eritrocitos|rbc|red blood cells",
        "Células escamosas": "Células escamosas|Squamous cells|squamous cells|celulas epiteliales escamosas",
        "Células transicionales": "Células transicionales|Transitional cells|transitional cells|celulas de transicion",
        "Células tubulares": "Células tubulares|Tubular cells|tubular cells",
        "Cristales": "Cristales|Crystals|crystals",
        "Bacterias": "Bacterias|Bacteria|bacteria",
        "Glóbulos de grasa": "Glóbulos de grasa|Fat droplets|fat droplets|gotas de grasa",
        "Otros": "Otros|Other findings|others",
    ]
    private static let additionalLabels = [
        "BUN": "BUN|blood urea nitrogen|nitrogeno ureico",
        "SDMA": "SDMA|dimetilarginina simetrica",
        "BUN/CREAT ratio": "BUN/CREAT ratio|bun/crea|bun/creatinine ratio",
        "Na/K ratio": "Na/K ratio|na/k|sodium/potassium ratio",
        "PrecisionPSL": "PrecisionPSL|precisionpsltm|precision psl",
    ]

    private static func panel(_ cells: [RecognizedLine]) -> Bool? {
        let title = key(cells.map(\.text).joined(separator: " "))
        if ["analisisenorina","analisisdeorina","urianalisis","uroanalisis","urinalysis","sedimentourinario","urinarysediment","analisisquimicotirareactiva"].contains(title) { return true }
        if ["hemograma","hematologia","completebloodcount","bioquimica","bloodchemistry","serumchemistry","bioquimicaserica","superchemwsdma"].contains(title) { return false }
        return nil
    }

    static func isUrine(_ parts: [RecognizedLine]) -> Bool {
        let header = rows(parts).map { key($0.map(\.text).joined(separator: " ")) }
        let markers = ["analisisenorina","analisisdeorina","urianalisis","uroanalisis","urinalysis","sedimentourinario","densidadurinaria","tirareactiva","urinarysediment","cilindroshialinos","urinespecificgravity","leucocitos400x","hematies400x"]
        return header.contains { row in markers.contains { row.contains($0) } }
    }

    private static func makeLookup(_ names: [String:String]) -> [String:String] {
        var result = [String:String]()
        for (name, labels) in names {
            for label in labels.components(separatedBy: "|") { result[key(label)] = name }
        }
        return result
    }
    private static let urineIndex = makeLookup(urineLabels)
    private static let extraIndex = makeLookup(additionalLabels)

    static func supplemental(_ text: String, cells: [RecognizedLine], species: Species, urine: Bool) -> Observation? {
        let table = urine ? urineIndex : extraIndex
        let words = text.replacingOccurrences(of: "™", with: "").split(whereSeparator: { $0.isWhitespace })
        guard words.count > 1 else { return nil }
        for n in (1...min(7, words.count - 1)).reversed() {
            guard words[n-1].contains(where: { $0.isLetter || $0.isNumber }),
                  let name = table[key(words.prefix(n).joined())] else { continue }
            var raw = words.dropFirst(n).joined(separator: " ")
                .replacingOccurrences(of: #"(?i)^\s*[\(\[]?\s*tira\s+reactiva[\)\]]?\s*"#, with: "", options: .regularExpression)
                .trimmingCharacters(in: CharacterSet(charactersIn: ": .·"))
            var field = ""
            if let range = raw.range(of: #"(?i)^\(\s*(?:100|400)\s*[x×]\s*\)\s*"#, options: .regularExpression) {
                field = " " + String(raw[range]).trimmingCharacters(in: .whitespaces)
                raw.removeSubrange(range)
            }
            guard !raw.isEmpty else { return nil }
            if !urine && raw.range(of: #"^[<>≤≥]?\s*\d"#, options: .regularExpression) == nil { return nil }
            let original = cells.map(\.text).joined(separator: " ") as NSString
            let start = original.range(of: raw, options: .backwards).location
            var cursor = 0
            let cell = cells.first {
                cursor += ($0.text as NSString).length + 1
                return cursor > start
            } ?? cells.last!
            let p = Parameter(id: (urine ? "urine-" : "extra-") + key(name),
                category: urine ? "Urianálisis" : "Bioquímica", name: name, unit: nil,
                species: species.rawValue, age: nil, context: "", referenceText: "—", limits: nil,
                causesHigh: [], causesLow: [], causesHighEN: nil, causesLowEN: nil, evidence: [], aliases: [])
            return Observation(parameter: p, value: .nan, rect: cell.rect, status: .unchecked,
                               issue: "Sin intervalo numérico aplicable", reportedText: raw + field)
        }
        return nil
    }
}
