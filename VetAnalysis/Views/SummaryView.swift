import SwiftUI

struct SummaryView: View {
    @AppStorage("appLanguage") private var tr: AppLanguage = .es
    let observations: [Observation]
    let species: Species
    @Environment(\.dismiss) private var dismiss
    private var abnormal: [Observation] {
        observations.filter { $0.status == .high || $0.status == .low }
    }
    var body: some View {
        NavigationStack {
            List {
                Section(tr("Resumen")) {
                    LabeledContent(tr("Especie"), value: tr(species.title))
                    LabeledContent(tr("Parámetros reconocidos"), value: "\(observations.count)")
                    LabeledContent(tr("Desviaciones"), value: "\(abnormal.count)")
                    LabeledContent(tr("No evaluables"), value: "\(observations.filter { $0.status == .unchecked }.count)")
                }
                Section(tr("Desviaciones")) {
                    if abnormal.isEmpty {
                        Text(tr("No se han confirmado desviaciones con los criterios actuales."))
                            .foregroundStyle(.secondary)
                    }
                    ForEach(abnormal) { observation in
                        VStack(alignment: .leading, spacing: 5) {
                            HStack {
                                Text(tr(observation.parameter.name)).bold()
                                Spacer()
                                Text(tr(observation.status.rawValue)).bold().foregroundStyle(.red)
                            }
                            Text("\(tr.number(observation.value)) \(tr(observation.parameter.unit ?? "")) · \(tr("Referencia")): \(tr.reference(observation.parameter.referenceText))")
                                .font(.subheadline)
                            Text(causeText(observation))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                Section(tr("Todos los parámetros")) {
                    ForEach(observations) { observation in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(tr(observation.parameter.name))
                                Text(tr(observation.parameter.category))
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            VStack(alignment: .trailing) {
                                Text(tr.number(observation.value)).monospacedDigit()
                                Text(tr(observation.status.rawValue))
                                    .font(.caption)
                                    .foregroundStyle(observation.status == .normal ? Color.green :
                                                     observation.status == .unchecked ? Color.secondary : Color.red)
                            }
                        }
                    }
                }
                Section {
                    Text(tr("Informe orientativo. Los parámetros no evaluables no se consideran normales. Verifica OCR, unidades y los rangos del laboratorio."))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .navigationTitle(tr("Resumen"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(tr("Cerrar")) { dismiss() }
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    LanguageButton()
                    ShareLink(item: report) {
                        Image(systemName: "square.and.arrow.up").accessibilityLabel(Text(tr("Compartir informe")))
                    }
                }
            }
        }
    }

    private func causeText(_ observation: Observation) -> String {
        let items = observation.causes(in: tr)
        guard !items.isEmpty else { return tr("Sin causas documentadas para este resultado.") }
        return tr("Posibles causas o asociaciones, no diagnósticas") + ":\n• " + items.joined(separator: "\n• ")
    }

    private var report: String {
        let lines = abnormal.map { o -> String in
            let causes = causeText(o)
            return "• \(tr(o.parameter.name)): \(tr.number(o.value)) \(tr(o.parameter.unit ?? "")) (\(tr(o.status.rawValue)), \(tr("Referencia")) \(tr.reference(o.parameter.referenceText))). \(causes)"
        }
        return "VET ANALYSIS — \(tr("Resumen orientativo"))\n\(tr("Especie")): \(tr(species.title))\n\(tr("Parámetros reconocidos")): \(observations.count)\n\(tr("Desviaciones")): \(abnormal.count)\n\n"
             + lines.joined(separator: "\n")
             + "\n\n\(tr("Revisar el documento original antes de utilizar estos resultados clínicamente."))"
    }
}
