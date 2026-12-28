import Foundation

let url = URL(fileURLWithPath: "VetAnalysis/Resources/parametros.json")
let catalog = try JSONDecoder().decode(Catalog.self, from: Data(contentsOf: url))
func cell(_ text: String, _ x: CGFloat = 0, _ y: CGFloat = 0.6) -> RecognizedLine {
    RecognizedLine(text: text, rect: CGRect(x: x, y: y, width: 0.15, height: 0.02))
}
func read(_ parts: [RecognizedLine], _ species: Species = .dog) -> [Observation] {
    LabTable.parse(parts, catalog: catalog.parameters, species: species, age: "adult")
}
let sample = [cell("mg/dL",0.6),cell("1,6",0.4,0.602),cell("CREA"),cell("0.3–1.4",0.8),cell("HCT 45 %",0,0.54)]
let dog = read(sample)
precondition(dog.count == 2 && dog[0].value == 1.6 && dog[0].status == .high && dog[1].status == .normal)
precondition(read(sample,.cat).first?.status == .normal)
precondition(read([cell("WBC 5 K/µL")]).first?.status == .low)
precondition(read([cell("RBC 6.4 x10^6/μl")]).first?.status == .normal)
precondition(read([cell("Glucose 130 70-125 mg/dL")]).first?.status == .high)
precondition(read([cell("GLU 5 mmol/L")]).first?.status == .unchecked)
precondition(read([cell("Glucosa 130")]).first?.status == .unchecked)
precondition(read([cell("ALT 75 U/L")]).first?.status == .high)
for label in ["GLU 70-125 mg/dl", "CREA <0.3 mg/dL", "GLU 70 – 125 mg/dL"] {
    precondition(read([cell(label)]).isEmpty, label)
}
print("Lab table tests passed")


let hgb = read([cell("HGB 152 g/L")]).first!
precondition(abs(hgb.value - 15.2) < 0.00001 && hgb.status == .normal)
let mchc = read([cell("CHCM 386 g/L")]).first!
precondition(abs(mchc.value - 38.6) < 0.00001 && mchc.status == .high)
precondition(read([cell("HGB (g/L) 152")]).first?.status == .normal)
precondition(read([cell("MCV 61.3 fL")]).first?.status == .normal)
precondition(read([cell("MCH 23.7 pg")]).first?.status == .normal)
precondition(read([cell("MPV 9.1 fL")]).first?.status == .normal)
let unknown = read([cell("HGB 152")]).first!
precondition(unknown.status == .unchecked)
precondition(LabTable.confirmUnit(unknown, as: "g/L").status == .normal)
let header = LabTable.metadata([cell("Paciente: Luna Especie: felino")])
precondition(header.names == ["Luna"] && header.species == [.cat])
print("Unit conversion and metadata tests passed")

for (label, name) in [
    ("AST (SGOT) 34 15-66 IU/L", "GOT"), ("ALT (SGPT) 33 IU/L", "GPT"),
    ("Alk Phosphatase 68 IU/L", "Fosfatasa alcalina total"),
    ("Platelet Count 372 170-400 10³/µL", "Plaquetas"),
    ("Triglyceride 62 mg/dL", "Triglicéridos")
] {
    precondition(read([cell(label)]).first?.parameter.name == name, label)
}
for label in ["BUN 40 mg/dL", "PrecisionPSL™ 193 24-140 U/L HIGH", "SDMA 12.1 <14.0 UG/dL", "BUN/CREAT RATIO 23 4-27"] {
    let extra = read([cell(label)]).first
    precondition(extra?.reportedText != nil && extra?.status == .unchecked, label)
}
let urinaryRows = ["ANÁLISIS EN ORINA", "pH . . . . . 7,5", "DENSIDAD URINARIA . . 1.031",
                   "LEUCOCITOS (400 X) . . . 20-30", "PROTEÍNAS . . < 30,0 mg/dl",
                   "NITRITOS (Tira reactiva) . . NEGATIVO", "SANGRE / HEMOGLOBINA / MIOGLOBINA +",
                   "CILINDROS HIALINOS (100 X) . . -", "GLUCOSA NEGATIVO"]
let urineResults = read(urinaryRows.enumerated().map { cell($0.element, 0, 0.9 - CGFloat($0.offset) * 0.06) })
precondition(urineResults.count == 8 && urineResults.allSatisfy { $0.parameter.category == "Urianálisis" })
precondition(urineResults.contains { $0.parameter.name == "pH" && $0.value == 7.5 })
precondition(urineResults.contains { $0.parameter.name == "Densidad" && $0.value == 1.031 })
for raw in ["20-30 (400 X)", "< 30,0 mg/dl", "NEGATIVO", "+", "- (100 X)"] {
    precondition(urineResults.contains { $0.reportedText == raw && $0.status == .unchecked }, raw)
}
precondition(LabTable.metadata([cell("Canine Mixed")]).species == [.dog])
precondition(LabTable.metadata([cell("GLU 85 mg/dL")]).species.isEmpty)
print("Synonym and urinalysis tests passed")

let mixedPanels = read([cell("Hemograma", 0, 0.9), cell("WBC 5 K/µL", 0, 0.8),
                        cell("Urinalysis", 0, 0.7), cell("WBC 1-3", 0, 0.6)])
precondition(mixedPanels.count == 2 && mixedPanels[0].status == .low && mixedPanels[1].reportedText == "1-3")

let available = Set(Species.allCases.map { $0.rawValue })
precondition(Set(catalog.parameters.map { $0.species }) == available)
precondition(Set(catalog.parameters.map { $0.id }).count == catalog.parameters.count)
precondition(catalog.parameters.filter { ["dog","cat"].contains($0.species) }.count == 289)
for species in Species.allCases {
    precondition(catalog.parameters.contains { $0.species == species.rawValue && $0.limits != nil })
}
let speciesExamples: [(Species, String, Status)] = [(Species.cow, "HCT 34 %", Status.high),
                                  (.horse, "HCT 34 %", .normal),
                                  (.pig, "PCV 30 %", .low),
                                  (.potbelly, "PCV 30 %", .normal),
                                  (.ostrich, "PCV 44 %", .low),
                                  (.llama, "BUN 13 mg/dL", .normal),
                                  (.pogona, "HET 40 %", .normal),
                                  (.pogona, "HET 5 x10^9/L", .high),
                                  (.pogona, "Glucose 9 mmol/L", .normal),
                                  (.pogona, "Glucose 9 mg/dL", .unchecked),
                                  (.royal, "PCV 31 %", .high),
                                  (.slider, "PCV 31 %", .normal),
                                  (.shortNeck, "Uric acid 100 µmol/L", .unchecked)]
for (species, label, expected) in speciesExamples {
    let found = read([cell(label)], species).first
    precondition(found?.parameter.species == species.rawValue && found?.status == expected, label)
}
precondition(LabTable.metadata([cell("Species: Horse")]).species == [.horse])
precondition(LabTable.metadata([cell("Especie: Pogona vitticeps")]).species == [.pogona])
precondition(AppLanguage.en(Species.potbelly.title) == "Vietnamese Potbellied Pig")
print("Additional species tests passed")

// All selectable profiles must resolve to a local, packaged animal icon.
let speciesIconAssets = Set(Species.allCases.map(\.iconAsset))
precondition(speciesIconAssets.count == 15)
precondition(Species.dog.iconAsset == "species-dog" && Species.cat.iconAsset == "species-cat")
precondition(Species.pig.iconAsset != Species.potbelly.iconAsset)
precondition(Species.chelonians.allSatisfy { $0.iconAsset == "species-chelonians" })
precondition(Species.snakes.allSatisfy { $0.iconAsset == "species-snakes" })
precondition(Species.lizards.allSatisfy { $0.iconAsset == ($0 == .panther ? "species-chameleon" : "species-lizards") })
for asset in speciesIconAssets {
    let directory = URL(fileURLWithPath: "VetAnalysis/Assets.xcassets/\(asset).imageset", isDirectory: true)
    let manifest = try Data(contentsOf: directory.appendingPathComponent("Contents.json"))
    let info = try JSONSerialization.jsonObject(with: manifest) as? [String: Any]
    let images = info?["images"] as? [[String: Any]] ?? []
    precondition(!images.isEmpty, asset)
    for image in images {
        guard let filename = image["filename"] as? String else { preconditionFailure("Missing filename in \(asset)") }
        precondition(FileManager.default.fileExists(atPath: directory.appendingPathComponent(filename).path), asset)
    }
}
print("Species icon resource tests passed")
