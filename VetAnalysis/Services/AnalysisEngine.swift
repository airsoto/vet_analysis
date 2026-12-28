import Foundation
import UIKit
import Vision
import CoreImage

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

    func scan(_ page: LabPage, species: Species, age: String) throws -> PageScan {
        let urinePage = LabTable.isUrine(page.words)
        func parse(_ lines: [RecognizedLine]) -> [Observation] {
            LabTable.parse(lines, catalog: parameters, species: species, age: age, urineHint: urinePage)
        }
        let embedded = parse(page.words)
        var metadata = LabTable.metadata(page.words)
        func combine(_ lines: [RecognizedLine]) {
            let other = LabTable.metadata(lines)
            for name in other.names where !metadata.names.contains(where: { LabTable.key($0) == LabTable.key(name) }) { metadata.names.append(name) }
            for item in other.species where !metadata.species.contains(item) { metadata.species.append(item) }
        }
        func finish(_ observations: [Observation]) -> PageScan {
            PageScan(observations: observations, patientNames: metadata.names, detectedSpecies: metadata.species)
        }
        guard let cg = page.image.cgImage else { return finish(embedded) }
        func read(_ image: CGImage) throws -> [Observation] {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.recognitionLanguages = ["es-ES", "en-US"]
            request.minimumTextHeight = 0.004
            request.usesLanguageCorrection = false
            try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
            let lines = (request.results ?? []).flatMap { item -> [RecognizedLine] in
                guard let best = item.topCandidates(1).first else { return [] }
                let text = best.string
                let regex = try? NSRegularExpression(pattern: #"\S+"#)
                let words = (regex?.matches(in: text, range: NSRange(text.startIndex..., in: text)) ?? []).compactMap { match -> RecognizedLine? in
                    guard let range = Range(match.range, in: text),
                          let rect = try? best.boundingBox(for: range) else { return nil }
                    return RecognizedLine(text: String(text[range]), rect: rect.boundingBox, confidence: best.confidence)
                }
                return words.isEmpty ? [RecognizedLine(text: text, rect: item.boundingBox, confidence: best.confidence)] : words
            }
            combine(lines)
            return parse(lines)
        }
        var found: [Observation]
        do { found = try read(cg) }
        catch { if !embedded.isEmpty { return finish(embedded) }; throw error }
        if embedded.isEmpty && (found.count < 3 || found.contains(where: { $0.status == .unchecked })) {
            let input = CIImage(cgImage: cg)
            let enhanced = input.applyingFilter("CIColorControls", parameters: [
                kCIInputSaturationKey: 0, kCIInputContrastKey: 1.22
            ]).applyingFilter("CISharpenLuminance", parameters: [kCIInputSharpnessKey: 0.45])
            if let retry = CIContext().createCGImage(enhanced, from: input.extent),
               let second = try? read(retry) {
                // Prefer the original OCR; use the retry to add missing labels only.
                let known = Set(found.map { $0.parameter.id })
                found += second.filter { !known.contains($0.parameter.id) }
            }
        }
        // Prefer embedded values. Do not mix values from different pages.
        let ids = Set(embedded.map { $0.parameter.id })
        let merged = embedded.map { item -> Observation in
            guard item.status == .unchecked, let other = found.first(where: { $0.parameter.id == item.parameter.id && $0.status != .unchecked && abs(($0.sourceValue ?? $0.value) - (item.sourceValue ?? item.value)) < 0.000001 && abs($0.rect.midY - item.rect.midY) < 0.03 }) else { return item }
            return other
        } + found.filter { !ids.contains($0.parameter.id) }
        return finish(merged.sorted { $0.rect.midY > $1.rect.midY })
    }
}
