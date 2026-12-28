import Foundation
import CoreGraphics

enum Species: String, CaseIterable, Identifiable {
    case dog, cat
    var id: String { rawValue }
    var title: String { self == .dog ? "Perro" : "Gato" }
    var icon: String { self == .dog ? "dog.fill" : "cat.fill" }
}

struct ReferenceLimits: Decodable {
    let min: Double?
    let max: Double?
    let minInclusive: Bool
    let maxInclusive: Bool
}
struct Parameter: Decodable, Identifiable {
    let id: String
    let category: String
    let name: String
    let unit: String?
    let species: String
    let age: String?
    let context: String
    let referenceText: String
    let limits: ReferenceLimits?
    let causesHigh: [String]
    let causesLow: [String]
    let causesHighEN: [String]?
    let causesLowEN: [String]?
    let evidence: [String]
    let aliases: [String]
}
struct Catalog: Decodable {
    let version: Int
    let parameters: [Parameter]
}
enum Status: String {
    case high = "Alto", low = "Bajo", normal = "Normal", unchecked = "No evaluable"
}
struct Observation: Identifiable {
    let id = UUID()
    let parameter: Parameter
    var value: Double
    let rect: CGRect
    var status: Status
    var sourceValue: Double? = nil
    var sourceUnit: String? = nil
    var issue: String? = nil
    var reportedText: String? = nil
    var manuallyConfirmed = false
    func causes(in language: AppLanguage) -> [String] {
        // These associations use narrower criteria than the catalog limits.
        switch parameter.id {
        case "p0168" where status == .high && value <= 60: return []
        case "p0071" where value >= 50: return []
        case "p0190", "p0195":
            guard value > 6000 else { return [] }
        default: break
        }
        switch status {
        case .high: return language == .en ? (parameter.causesHighEN ?? parameter.causesHigh) : parameter.causesHigh
        case .low: return language == .en ? (parameter.causesLowEN ?? parameter.causesLow) : parameter.causesLow
        default: return []
        }
    }
}


struct PageScan {
    var observations: [Observation] = []
    var patientNames: [String] = []
    var detectedSpecies: [Species] = []
    var failed = false
}
