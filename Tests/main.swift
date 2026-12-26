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
for label in ["GLU 70-125 mg/dl", "CREA <0.3 mg/dL", "GLU 70 – 125 mg/dL", "BUN 40 mg/dL"] {
    precondition(read([cell(label)]).isEmpty, label)
}
print("Lab table tests passed")
