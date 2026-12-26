import Foundation
import UIKit
import Vision

struct RecognizedLine {
    let text: String
    let rect: CGRect
}

final class AnalysisEngine {
    static let shared = AnalysisEngine()
    let parameters: [Parameter]

    private init() {
        guard let url = Bundle.main.url(forResource: "parametros", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let catalog = try? JSONDecoder().decode(Catalog.self, from: data) else {
            parameters = []
            return
        }
        parameters = catalog.parameters
    }

    func recognize(_ image: UIImage) async throws -> [RecognizedLine] {
        guard let cgImage = image.cgImage else { return [] }
        return try await withCheckedThrowingContinuation { continuation in
            let request = VNRecognizeTextRequest { request, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                let results = request.results as? [VNRecognizedTextObservation] ?? []
                let lines = results.compactMap { observation -> RecognizedLine? in
                    guard let text = observation.topCandidates(1).first?.string else { return nil }
                    return RecognizedLine(text: text, rect: observation.boundingBox)
                }
                continuation.resume(returning: lines)
            }
            request.recognitionLevel = .accurate
            request.recognitionLanguages = ["es-ES", "en-US"]
            request.usesLanguageCorrection = false
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    try VNImageRequestHandler(cgImage: cgImage, options: [:]).perform([request])
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    private func normalize(_ s: String) -> String {
        let folded = s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es_ES"))
        return folded.replacingOccurrences(of: "[^a-z0-9]+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
    }

    func analyze(_ lines: [RecognizedLine], species: Species, age: String) -> [Observation] {
        let options = parameters.filter { $0.species == species.rawValue && ($0.age == nil || $0.age == age) }
        var result: [Observation] = []
        var used = Set<String>()
        for line in lines {
            let text = normalize(line.text)
            let matching = options.flatMap { p -> [(Parameter, String)] in
                ([p.name] + p.aliases).filter { !$0.isEmpty }.map { (p, normalize($0)) }
            }.filter { p, name in
                !used.contains(p.id) && !name.isEmpty && (text == name || text.hasPrefix(name + " "))
            }.sorted { $0.1.count > $1.1.count }
            guard let (p, name) = matching.first else { continue }
            // Only parse an immediate result after the parameter name. A full table parser will follow.
            let words = line.text.split(whereSeparator: { $0.isWhitespace })
            let offset = name.split(separator: " ").count
            guard words.count > offset else { continue }
            let tail = words.dropFirst(offset).joined(separator: " ")
            guard let regex = try? NSRegularExpression(pattern: #"^\s*([-+]?\d+(?:[.,]\d+)?)"#),
                  let match = regex.firstMatch(in: tail, range: NSRange(tail.startIndex..., in: tail)),
                  let range = Range(match.range(at: 1), in: tail),
                  let number = Double(tail[range].replacingOccurrences(of: ",", with: ".")) else { continue }

            // Do not classify unconfirmed units or conditional thresholds as normal.
            var status: Status = .unchecked
            let hasCompatibleUnit: Bool
            if let unit = p.unit, !unit.isEmpty {
                hasCompatibleUnit = normalize(tail).contains(normalize(unit))
            } else {
                hasCompatibleUnit = true
            }
            if hasCompatibleUnit, let limits = p.limits {
                if let min = limits.min, number < min || (!limits.minInclusive && number == min) {
                    status = .low
                } else if let max = limits.max, number > max || (!limits.maxInclusive && number == max) {
                    status = .high
                } else {
                    status = .normal
                }
            }
            result.append(Observation(parameter: p, value: number, rect: line.rect, status: status))
            used.insert(p.id)
        }
        return result
    }
}
