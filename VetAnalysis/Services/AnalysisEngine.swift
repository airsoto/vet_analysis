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

    func scan(_ page: LabPage, species: Species, age: String) throws -> [Observation] {
        func parse(_ lines: [RecognizedLine]) -> [Observation] {
            LabTable.parse(lines, catalog: parameters, species: species, age: age)
        }
        let embedded = parse(page.words)
        guard let cg = page.image.cgImage else { return embedded }
        func read(_ image: CGImage) throws -> [Observation] {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.recognitionLanguages = ["es-ES", "en-US"]
            request.minimumTextHeight = 0.004
            request.usesLanguageCorrection = false
            try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
            let lines = (request.results ?? []).compactMap { item -> RecognizedLine? in
                guard let best = item.topCandidates(1).first else { return nil }
                return RecognizedLine(text: best.string, rect: item.boundingBox, confidence: best.confidence)
            }
            return parse(lines)
        }
        var found: [Observation]
        do { found = try read(cg) }
        catch { if !embedded.isEmpty { return embedded }; throw error }
        if embedded.isEmpty && found.count < 3 {
            let input = CIImage(cgImage: cg)
            let enhanced = input.applyingFilter("CIColorControls", parameters: [
                kCIInputSaturationKey: 0, kCIInputContrastKey: 1.22
            ]).applyingFilter("CISharpenLuminance", parameters: [kCIInputSharpnessKey: 0.45])
            if let retry = CIContext().createCGImage(enhanced, from: input.extent),
               let second = try? read(retry), second.count > found.count { found = second }
        }
        // Prefer embedded values. Do not mix values from different pages.
        let ids = Set(embedded.map { $0.parameter.id })
        return (embedded + found.filter { !ids.contains($0.parameter.id) }).sorted { $0.rect.midY > $1.rect.midY }
    }
}
