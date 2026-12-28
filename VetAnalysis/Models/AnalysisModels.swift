import Foundation
import CoreGraphics

enum Species: String, CaseIterable, Identifiable {
    case dog, cat, cow, horse, pig, sheep, goat, rabbit, llama, potbelly, ostrich, pogona, tiliqua, tokay, crested, waterDragon, panther, iguana, lace, savannah, carpet, greenPython, blackHead, boa, rainbow, royal, corn, longNeck, shortNeck, slider, painted, testudo, sulcata, boxTurtle, starTurtle
    var id: String { rawValue }
    var isDogOrCat: Bool { self == .dog || self == .cat }
    var title: String { details.0 }
    var iconAsset: String { "species-\(details.1)" }
    var scientific: String? { details.2 }

    private var details: (String, String, String?) {
        switch self {
        case .dog: return ("Perro", "dog", nil)
        case .cat: return ("Gato", "cat", nil)
        case .cow: return ("Vaca", "cow", nil)
        case .horse: return ("Caballo", "horse", nil)
        case .pig: return ("Cerdo", "pig", nil)
        case .sheep: return ("Oveja", "sheep", nil)
        case .goat: return ("Cabra", "goat", nil)
        case .rabbit: return ("Conejo", "rabbit", nil)
        case .llama: return ("Llama", "llama", nil)
        case .potbelly: return ("Cerdo vietnamita", "potbelly", nil)
        case .ostrich: return ("Avestruz", "ostrich", nil)
        case .pogona: return ("Dragón barbudo", "lizards", "Pogona vitticeps")
        case .tiliqua: return ("Escinco de lengua azul", "lizards", "Tiliqua scincoides")
        case .tokay: return ("Gecko tokay", "lizards", "Gekko gecko")
        case .crested: return ("Gecko crestado", "lizards", "Correlophus ciliatus")
        case .waterDragon: return ("Dragón de agua chino", "lizards", "Physignathus cocincinus")
        case .panther: return ("Camaleón pantera", "chameleon", "Furcifer pardalis")
        case .iguana: return ("Iguana verde", "lizards", "Iguana iguana")
        case .lace: return ("Varano variado", "lizards", "Varanus varius")
        case .savannah: return ("Varano de la sabana", "lizards", "Varanus exanthematicus")
        case .carpet: return ("Pitón alfombra", "snakes", "Morelia spp.")
        case .greenPython: return ("Pitón verde", "snakes", "Morelia viridis")
        case .blackHead: return ("Pitón de cabeza negra", "snakes", "Aspidites melanocephalus")
        case .boa: return ("Boa constrictora", "snakes", "Boa constrictor constrictor")
        case .rainbow: return ("Boa arcoíris", "snakes", "Epicrates cenchria")
        case .royal: return ("Pitón real", "snakes", "Python regius")
        case .corn: return ("Serpiente del maíz", "snakes", "Pantherophis guttatus")
        case .longNeck: return ("Tortuga de cuello largo", "chelonians", "Chelodina spp.")
        case .shortNeck: return ("Tortuga de cuello corto", "chelonians", "Emydura spp.")
        case .slider: return ("Tortuga de orejas rojas", "chelonians", "Trachemys scripta elegans")
        case .painted: return ("Tortuga pintada", "chelonians", "Chrysemys picta")
        case .testudo: return ("Tortuga mediterránea", "chelonians", "Testudo spp.")
        case .sulcata: return ("Tortuga de espolones africana", "chelonians", "Centrochelys sulcata")
        case .boxTurtle: return ("Tortuga de caja", "chelonians", "Terrapene spp.")
        case .starTurtle: return ("Tortuga estrellada india", "chelonians", "Geochelone elegans")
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
