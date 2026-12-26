import SwiftUI

struct SummaryView: View {
    let observations: [Observation]
    let species: Species
    @Environment(\.dismiss) private var dismiss
    private var abnormal: [Observation] {
        observations.filter { $0.status == .high || $0.status == .low }
    }
    var body: some View {
        NavigationStack {
            List {
                Section("Resumen") {
                    LabeledContent("Especie", value: species.title)
                    LabeledContent("Parámetros reconocidos", value: "\(observations.count)")
                    LabeledContent("Desviaciones", value: "\(abnormal.count)")
                    LabeledContent("No evaluables", value: "\(observations.filter { $0.status == .unchecked }.count)")
                }
                Section("Desviaciones") {
                    if abnormal.isEmpty {
                        Text("No se han confirmado desviaciones con los criterios actuales.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(abnormal) { observation in
                        VStack(alignment: .leading, spacing: 5) {
                            HStack {
                                Text(observation.parameter.name).bold()
                                Spacer()
                                Text(observation.status.rawValue).bold().foregroundStyle(.red)
                            }
                            Text("\(observation.value.formatted()) \(observation.parameter.unit ?? "") · Referencia: \(observation.parameter.referenceText)")
                                .font(.subheadline)
                            Text(observation.causes.isEmpty
                                ? "Causas: pendientes de incorporar al JSON."
                                : observation.causes.joined(separator: "; "))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                Section("Todos los parámetros") {
                    ForEach(observations) { observation in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(observation.parameter.name)
                                Text(observation.parameter.category)
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            VStack(alignment: .trailing) {
                                Text(observation.value.formatted()).monospacedDigit()
                                Text(observation.status.rawValue)
                                    .font(.caption)
                                    .foregroundStyle(observation.status == .normal ? Color.green :
                                                     observation.status == .unchecked ? Color.secondary : Color.red)
                            }
                        }
                    }
                }
                Section {
                    Text("Informe orientativo. Los parámetros no evaluables no se consideran normales. Verifica OCR, unidades y los rangos del laboratorio.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Resumen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cerrar") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    ShareLink(item: report) {
                        Image(systemName: "square.and.arrow.up")
                    }
                }
            }
        }
    }

    private var report: String {
        let lines = abnormal.map { o -> String in
            let causes = o.causes.isEmpty ? "Causas pendientes de documentar" : o.causes.joined(separator: ", ")
            return "• \(o.parameter.name): \(o.value) \(o.parameter.unit ?? "") (\(o.status.rawValue), referencia \(o.parameter.referenceText)). \(causes)."
        }
        return "VET ANALYSIS — Resumen orientativo\nEspecie: \(species.title)\nParámetros reconocidos: \(observations.count)\nDesviaciones: \(abnormal.count)\n\n"
             + lines.joined(separator: "\n")
             + "\n\nRevisar el documento original antes de utilizar estos resultados clínicamente."
    }
}
