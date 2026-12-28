import SwiftUI
import UIKit

struct SummaryView: View {
    @AppStorage("appLanguage") private var tr: AppLanguage = .es
    @EnvironmentObject private var favorites: Favorites
    @State private var saveError = false
    @Binding var scans: [PageScan]
    let species: Species
    @Environment(\.dismiss) private var dismiss
    @State private var editedName: String? = nil
    @State private var export: ReportExport? = nil
    @State private var exportError = false

    private var observations: [Observation] { scans.flatMap(\.observations) }
    private var abnormal: [Observation] { observations.filter { $0.status == .high || $0.status == .low } }
    private var detectedNames: [String] {
        var seen = Set<String>()
        return scans.flatMap(\.patientNames).filter { seen.insert(LabTable.key($0)).inserted }
    }
    private var detectedSpecies: [Species] { Species.allCases.filter { value in scans.contains { $0.detectedSpecies.contains(value) } } }
    private var speciesLabel: String {
        tr(species.title) + (species.scientific.map { " · " + $0 } ?? "")
    }
    private var mismatch: Bool { detectedSpecies.contains { $0 != species } }
    private var patient: String { editedName ?? (detectedNames.count == 1 ? detectedNames[0] : "") }
    private var warnings: [String] {
        var items = [String]()
        if species == .longNeck || species == .shortNeck {
            items.append(tr("Datos publicados en hembras grávidas."))
        }
        if mismatch {
            items.append(tr("Aviso: la especie detectada no coincide con la seleccionada. Verifica la especie y vuelve a analizar."))
        }
        if detectedNames.count > 1 { items.append(tr("Se han detectado distintos nombres de paciente. Comprueba que todas las imágenes pertenecen al mismo animal.")) }
        if scans.contains(where: { $0.failed }) { items.append(tr("Una o más páginas no se pudieron analizar.")) }
        return items
    }
    private func color(_ status: Status) -> Color {
        status == .normal ? .green : status == .unchecked ? .gray : .red
    }
    private func valueText(_ o: Observation) -> String {
        if let raw = o.reportedText { return raw }
        if o.status == .unchecked {
            return tr.number(o.value) + (o.sourceUnit.map { " " + $0 } ?? "")
        }
        return tr.number(o.value) + (o.parameter.unit.map { " " + tr($0) } ?? "")
    }
    private func sourceText(_ o: Observation) -> String? {
        guard let original = o.sourceValue, let unit = o.sourceUnit else { return nil }
        if abs(original - o.value) > 0.000001 {
            return "\(tr("Original")): \(tr.number(original)) \(unit)"
        }
        return o.manuallyConfirmed ? tr("Unidad confirmada manualmente") : nil
    }
    private func causeText(_ o: Observation) -> String {
        let items = o.causes(in: tr)
        return items.isEmpty ? tr("Sin causas documentadas para este resultado.") :
            tr("Posibles causas o asociaciones, no diagnósticas") + ":\n• " + items.joined(separator: "\n• ")
    }
    var body: some View {
        NavigationStack {
            List {
                Section(tr("Resumen")) {
                    TextField(tr("Nombre del paciente"), text: Binding(get: { patient }, set: { editedName = $0 }))
                    if !detectedNames.isEmpty {
                        LabeledContent(tr("Nombre detectado"), value: detectedNames.joined(separator: ", "))
                    }
                    LabeledContent(tr("Especie"), value: speciesLabel)
                    if !detectedSpecies.isEmpty {
                        LabeledContent(tr("Especie detectada"), value: detectedSpecies.map { tr($0.title) }.joined(separator: ", "))
                    }
                    ForEach(warnings, id: \.self) { warning in
                        Label(warning, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    }
                }
                if observations.isEmpty {
                    Section { Text(tr("No se reconocieron parámetros evaluables; revisa nitidez, formato y unidades.")) }
                }
                Section(tr("Desviaciones")) {
                    if abnormal.isEmpty {
                        Text(tr("No se han confirmado desviaciones con los criterios actuales.")).foregroundStyle(.secondary)
                    }
                    ForEach(abnormal) { o in
                        VStack(alignment: .leading, spacing: 5) {
                            HStack {
                                Circle().fill(.red).frame(width: 10, height: 10)
                                Text(tr(o.parameter.name)).bold()
                                Spacer()
                                Text(tr(o.status.rawValue)).bold().foregroundStyle(.red)
                            }
                            Text("\(valueText(o)) · \(tr("Referencia")): \(tr.reference(o.parameter.referenceText))").font(.subheadline)
                            Text(causeText(o)).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                ForEach(scans.indices, id: \.self) { i in
                    Section("\(tr("Todos los parámetros")) · \(tr("Página")) \(i + 1)") {
                        if scans[i].failed { Text(tr("Error de reconocimiento de texto.")).foregroundStyle(.orange) }
                        else if scans[i].observations.isEmpty { Text(tr("Sin parámetros reconocidos")) }
                        ForEach(scans[i].observations.indices, id: \.self) { j in
                            observationRow(scans[i].observations[j], page: i, index: j)
                        }
                    }
                }
                Section {
                    Text(tr("Informe orientativo. Los parámetros no evaluables no se consideran normales. Verifica OCR, unidades y los rangos del laboratorio.")).font(.caption).foregroundStyle(.secondary)
                }
                Section(tr("Totales")) {
                    LabeledContent(tr("Parámetros reconocidos"), value: "\(observations.count)")
                    LabeledContent(tr("Desviaciones"), value: "\(abnormal.count)")
                    LabeledContent(tr("Normal"), value: "\(observations.filter { $0.status == .normal }.count)")
                    LabeledContent(tr("No evaluables"), value: "\(observations.filter { $0.status == .unchecked }.count)")
                }
            }
            .navigationTitle(tr("Resumen"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button(tr("Cerrar")) { dismiss() } }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    let snapshot = report
                    let saved = favorites.items.contains { $0.text == snapshot }
                    Button {
                        do { try favorites.save(title: patient.isEmpty ? tr(species.title) : patient, text: snapshot) }
                        catch { saveError = true }
                    } label: {
                        Image(systemName: saved ? "star.fill" : "star")
                    }
                    .disabled(saved || observations.isEmpty)
                    .accessibilityLabel(Text(tr(saved ? "Guardado en favoritos" : "Guardar en favoritos")))
                    LanguageButton()
                    Menu {
                        Button { makeExport(pdf: false) } label: { Label(tr("Exportar texto"), systemImage: "doc.plaintext") }
                        Button { makeExport(pdf: true) } label: { Label(tr("Exportar PDF"), systemImage: "doc.richtext") }
                    } label: { Image(systemName: "square.and.arrow.up").accessibilityLabel(Text(tr("Compartir informe"))) }
                }
            }
            .alert(tr("No se pudieron guardar los favoritos"), isPresented: $saveError) { Button("OK", role: .cancel) {} }
            .sheet(item: $export, onDismiss: {}) { item in ReportShare(url: item.url) }
            .alert(tr("No se pudo exportar el informe"), isPresented: $exportError) { Button("OK", role: .cancel) {} }
        }
    }

    private func observationRow(_ o: Observation, page: Int, index: Int) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .top) {
                Circle().fill(color(o.status)).frame(width: 11, height: 11).padding(.top, 5)
                VStack(alignment: .leading) {
                    Text(tr(o.parameter.name))
                    Text(tr(o.parameter.category)).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                VStack(alignment: .trailing) {
                    Text(valueText(o)).monospacedDigit()
                    Text(tr(o.status.rawValue)).font(.caption).foregroundStyle(color(o.status))
                }
            }
            Text("\(tr("Referencia")): \(tr.reference(o.parameter.referenceText)) \(tr(o.parameter.unit ?? ""))")
                .font(.caption).foregroundStyle(.secondary)
            if let source = sourceText(o) { Text(source).font(.caption).foregroundStyle(.secondary) }
            if let issue = o.issue { Text(tr(issue)).font(.caption).foregroundStyle(.secondary) }
            if o.issue == "Unidad no confirmada", let expected = o.parameter.unit, !expected.isEmpty {
                Menu(tr("Confirmar unidad del documento")) {
                    Button(expected) { confirm(page, index, expected) }
                    if LabTable.unit(expected) == "g/dl" { Button("g/L") { confirm(page, index, "g/L") } }
                    if LabTable.unit(expected) == "mg/dl" { Button("mg/L") { confirm(page, index, "mg/L") } }
                }.font(.caption)
            }
        }
    }

    private func confirm(_ page: Int, _ index: Int, _ unit: String) {
        scans[page].observations[index] = LabTable.confirmUnit(scans[page].observations[index], as: unit)
    }

    private var report: String {
        var lines = ["VET ANALYSIS — \(tr("Resumen orientativo"))",
                     "\(tr("Nombre del paciente")): \(patient.isEmpty ? tr("No identificada") : patient)",
                     "\(tr("Nombre detectado")): \(detectedNames.joined(separator: ", "))",
                     "\(tr("Especie")): \(speciesLabel)"]
        if !detectedSpecies.isEmpty {
            lines.append("\(tr("Especie detectada")): \(detectedSpecies.map { tr($0.title) }.joined(separator: ", "))")
        }
        lines += warnings
        for (i, scan) in scans.enumerated() {
            lines += ["", "\(tr("Página")) \(i + 1)"]
            if scan.failed { lines.append(tr("Error de reconocimiento de texto.")) }
            if scan.observations.isEmpty { lines.append(tr("Sin parámetros reconocidos")) }
            for o in scan.observations {
                lines.append("\(tr(o.parameter.name)): \(valueText(o)) — \(tr(o.status.rawValue))")
                lines.append("  \(tr("Referencia")): \(tr.reference(o.parameter.referenceText)) \(tr(o.parameter.unit ?? ""))")
                if let source = sourceText(o) { lines.append("  \(source)") }
                if let issue = o.issue { lines.append("  \(tr(issue))") }
                if o.status == .high || o.status == .low { lines.append(causeText(o)) }
            }
        }
        lines += ["", tr("Informe orientativo. Los parámetros no evaluables no se consideran normales. Verifica OCR, unidades y los rangos del laboratorio.")]
        lines += ["", tr("Totales"),
                  "\(tr("Parámetros reconocidos")): \(observations.count)",
                  "\(tr("Desviaciones")): \(abnormal.count)",
                  "\(tr("Normal")): \(observations.filter { $0.status == .normal }.count)",
                  "\(tr("No evaluables")): \(observations.filter { $0.status == .unchecked }.count)"]
        return lines.joined(separator: "\n")
    }

    private func makeExport(pdf: Bool) {
        do {
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let url = folder.appendingPathComponent(pdf ? "VetAnalysis.pdf" : "VetAnalysis.txt")
            if pdf {
                let bounds = CGRect(x: 0, y: 0, width: 595, height: 842)
                let renderer = UIGraphicsPDFRenderer(bounds: bounds)
                let attrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 11), .foregroundColor: UIColor.black]
                let text = report
                try renderer.writePDF(to: url) { context in
                    let width: CGFloat = 507, top: CGFloat = 44, bottom: CGFloat = 798
                    var y = top
                    context.beginPage()
                    for line in text.components(separatedBy: "\n") {
                        // Wrap long paragraphs into small pieces by words; avoid clipping across pages.
                        var wrapped = [String](), current = ""
                        for word in line.split(separator: " ", omittingEmptySubsequences: true) {
                            let next = current.isEmpty ? String(word) : current + " " + word
                            if (next as NSString).size(withAttributes: attrs).width > width && !current.isEmpty {
                                wrapped.append(current); current = String(word)
                            } else { current = next }
                        }
                        wrapped.append(current)
                        for part in wrapped {
                            let h = max(15, ceil((part as NSString).boundingRect(with: CGSize(width: width, height: 10000), options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: attrs, context: nil).height) + 3)
                            if y + h > bottom { context.beginPage(); y = top }
                            (part as NSString).draw(with: CGRect(x: 44, y: y, width: width, height: h), options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: attrs, context: nil)
                            y += h
                        }
                    }
                }
            } else {
                try report.write(to: url, atomically: true, encoding: .utf8)
            }
            export = ReportExport(url: url)
        } catch { exportError = true }
    }
}

private struct ReportExport: Identifiable {
    let url: URL
    var id: URL { url }
}
private struct ReportShare: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
