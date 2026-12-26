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
    let value: Double
    let rect: CGRect
    let status: Status
    var causes: [String] {
        switch status {
        case .high: return parameter.causesHigh
        case .low: return parameter.causesLow
        default: return []
        }
    }
}
