import Foundation
import CoreGraphics

enum Species: String, CaseIterable, Identifiable {
    case dog, cat, cow, horse, pig, sheep, goat, rabbit, llama, potbelly, ostrich, pogona, tiliqua, tokay, crested, waterDragon, panther, iguana, lace, savannah, carpet, greenPython, blackHead, boa, rainbow, royal, corn, longNeck, shortNeck, slider, painted, testudo, sulcata, boxTurtle, starTurtle
    var id: String { rawValue }
    var isDogOrCat: Bool { self == .dog || self == .cat }
    var title: String { details.0 }
    var icon: String { details.1 }
    var scientific: String? { details.2 }

    private var details: (String, String, String?) {
        switch self {
        case .dog: return ("Perro", "🐶", nil)
        case .cat: return ("Gato", "🐱", nil)
        case .cow: return ("Vaca", "🐄", nil)
        case .horse: return ("Caballo", "🐴", nil)
        case .pig: return ("Cerdo", "🐷", nil)
        case .sheep: return ("Oveja", "🐑", nil)
        case .goat: return ("Cabra", "🐐", nil)
        case .rabbit: return ("Conejo", "🐰", nil)
        case .llama: return ("Llama", "🦙", nil)
        case .potbelly: return ("Cerdo vietnamita", "🐖", nil)
        case .ostrich: return ("Avestruz", "🐦", nil)
        case .pogona: return ("Dragón barbudo", "🦎", "Pogona vitticeps")
        case .tiliqua: return ("Escinco de lengua azul", "🦎", "Tiliqua scincoides")
        case .tokay: return ("Gecko tokay", "🦎", "Gekko gecko")
        case .crested: return ("Gecko crestado", "🦎", "Correlophus ciliatus")
        case .waterDragon: return ("Dragón de agua chino", "🦎", "Physignathus cocincinus")
        case .panther: return ("Camaleón pantera", "🦎", "Furcifer pardalis")
        case .iguana: return ("Iguana verde", "🦎", "Iguana iguana")
        case .lace: return ("Varano variado", "🦎", "Varanus varius")
        case .savannah: return ("Varano de la sabana", "🦎", "Varanus exanthematicus")
        case .carpet: return ("Pitón alfombra", "🐍", "Morelia spp.")
        case .greenPython: return ("Pitón verde", "🐍", "Morelia viridis")
        case .blackHead: return ("Pitón de cabeza negra", "🐍", "Aspidites melanocephalus")
        case .boa: return ("Boa constrictora", "🐍", "Boa constrictor constrictor")
        case .rainbow: return ("Boa arcoíris", "🐍", "Epicrates cenchria")
        case .royal: return ("Pitón real", "🐍", "Python regius")
        case .corn: return ("Serpiente del maíz", "🐍", "Pantherophis guttatus")
        case .longNeck: return ("Tortuga de cuello largo", "🐢", "Chelodina spp.")
        case .shortNeck: return ("Tortuga de cuello corto", "🐢", "Emydura spp.")
        case .slider: return ("Tortuga de orejas rojas", "🐢", "Trachemys scripta elegans")
        case .painted: return ("Tortuga pintada", "🐢", "Chrysemys picta")
        case .testudo: return ("Tortuga mediterránea", "🐢", "Testudo spp.")
        case .sulcata: return ("Tortuga de espolones africana", "🐢", "Centrochelys sulcata")
        case .boxTurtle: return ("Tortuga de caja", "🐢", "Terrapene spp.")
        case .starTurtle: return ("Tortuga estrellada india", "🐢", "Geochelone elegans")
        }
    }
    static let other: [Species] = [.cow, .horse, .pig, .sheep, .goat, .rabbit, .llama, .potbelly, .ostrich]
    static let chelonians: [Species] = [.longNeck, .shortNeck, .slider, .painted, .testudo, .sulcata, .boxTurtle, .starTurtle]
    static let snakes: [Species] = [.carpet, .greenPython, .blackHead, .boa, .rainbow, .royal, .corn]
    static let lizards: [Species] = [.pogona, .tiliqua, .tokay, .crested, .waterDragon, .panther, .iguana, .lace, .savannah]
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
