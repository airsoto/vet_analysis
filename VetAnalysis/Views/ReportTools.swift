import SwiftUI

struct SavedReport: Codable, Identifiable {
    let id: UUID
    let date: Date
    let title: String
    let text: String
}

@MainActor
final class Favorites: ObservableObject {
    @Published private(set) var items: [SavedReport] = []
    @Published var failed = false

    private func file() throws -> URL {
        let fm = FileManager.default
        var dir = try fm.url(for: .applicationSupportDirectory, in: .userDomainMask,
                             appropriateFor: nil, create: true).appendingPathComponent("Favorites", isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try dir.setResourceValues(values)
        return dir.appendingPathComponent("reports.json")
    }

    private func read() throws -> [SavedReport] {
        do { return try JSONDecoder().decode([SavedReport].self, from: Data(contentsOf: try file())) }
        catch let error as CocoaError where error.code == .fileReadNoSuchFile { return [] }
    }

    func reload() {
        do { items = try read() }
        catch { failed = true }
    }

    private func write(_ reports: [SavedReport]) throws {
        try JSONEncoder().encode(reports).write(to: file(), options: [.atomic, .completeFileProtection])
        items = reports
    }

    func save(title: String, text: String) throws {
        var reports = try read()
        guard !reports.contains(where: { $0.text == text }) else { items = reports; return }
        reports.insert(SavedReport(id: UUID(), date: Date(), title: title, text: text), at: 0)
        try write(reports)
    }

    func remove(_ offsets: IndexSet) {
        let ids = Set(offsets.map { items[$0].id })
        do { try write(read().filter { !ids.contains($0.id) }) }
        catch { failed = true }
    }
}

struct FavoritesView: View {
    @AppStorage("appLanguage") private var tr: AppLanguage = .es
    @EnvironmentObject private var favorites: Favorites
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(favorites.items) { item in
                    NavigationLink {
                        ScrollView {
                            Text(item.text).font(.callout).textSelection(.enabled).padding()
                        }
                        .navigationTitle(item.title)
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar { ShareLink(item: item.text) }
                    } label: {
                        VStack(alignment: .leading) {
                            Text(item.title).bold()
                            Text(item.date.formatted(date: .abbreviated, time: .shortened))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                .onDelete { favorites.remove($0) }
            }
            .overlay {
                if favorites.items.isEmpty && !favorites.failed {
                    ContentUnavailableView(tr("Sin favoritos"), systemImage: "star",
                        description: Text(tr("Pulsa la estrella del resumen para guardarlo.")))
                }
            }
            .navigationTitle(tr("Favoritos"))
            .toolbar { Button(tr("Cerrar")) { dismiss() } }
            .onAppear { favorites.reload() }
            .alert(tr("Error al acceder a favoritos"), isPresented: $favorites.failed) {
                Button("OK", role: .cancel) {}
            }
        }
    }
}

struct HelpView: View {
    let tr: AppLanguage
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section(tr("1. Paciente")) {
                    Text(tr("Selecciona la especie. En reptiles, elige también el perfil concreto. Para perros y gatos, indica la edad. Usa un solo paciente por análisis."))
                }
                Section(tr("2. Foto o archivo")) {
                    Text(tr("Pulsa Cámara. Sitúa el móvil paralelo al papel, sin reflejos. Enfoca e incluye nombres, resultados, unidades y rangos."))
                    Text(tr("También puedes añadir fotos desde Fototeca o imágenes y PDF desde Archivos. Admite hasta 12 páginas en total."))
                }
                Section(tr("3. Revisar la imagen")) {
                    Text(tr("Separa dos dedos para ampliar y arrastra para desplazarte. Toca dos veces para restablecer. Usa las flechas para cambiar de página y la papelera para quitarla."))
                }
                Section(tr("4. Analizar")) {
                    Text(tr("Pulsa Analizar imágenes. Comprueba el paciente, la especie y las unidades del resumen con el original. Si la especie no coincide, corrígela y repite el análisis."))
                    Text(tr("Rojo indica desviación, verde indica un valor en rango y gris indica que no se pudo evaluar. Revisa los totales al final."))
                }
                Section(tr("5. Guardar y compartir")) {
                    Text(tr("Corrige el nombre si es necesario. Pulsa la estrella del resumen para guardar una copia local del texto sin imágenes. Si lo modificas, puedes guardar otra versión."))
                    Text(tr("Abre la estrella de inicio para consultar favoritos. Desliza una fila a la izquierda para eliminarla. Usa Compartir en el resumen para exportar texto o PDF."))
                }
                Section(tr("Créditos de iconos")) {
                    Link("Animals 19 / Animals 30 · SVG Repo", destination: URL(string: "https://www.svgrepo.com/page/licensing/#SVG%20Repo")!)
                    Link("Piglet · vectordoodle (CC BY)", destination: URL(string: "https://www.svgrepo.com/svg/452924/piglet/")!)
                    Link(tr("Licencia CC BY"), destination: URL(string: "https://www.svgrepo.com/page/licensing/#CC%20Attribution")!)
                    Text(tr("Icono Piglet adaptado de tamaño y color para el modo oscuro.")).font(.footnote)
                }
                Section(tr("Referencias bibliográficas")) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Ettinger SJ, Feldman EC, Côté E (eds). Ettinger’s Textbook of Veterinary Internal Medicine. 9th ed. Elsevier; 2024.")
                        Link(tr("Enlace oficial (9.ª edición)"), destination: URL(string: "https://shop.elsevier.com/books/ettinger-s-textbook-of-veterinary-internal-medicine/ettinger/978-0-323-77931-9")!)
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Ettinger SJ, Feldman EC, Côté E (eds). Textbook of Veterinary Internal Medicine. 8th ed. Elsevier; 2016.")
                        Link(tr("Enlace oficial (8.ª edición)"), destination: URL(string: "https://shop.elsevier.com/books/textbook-of-veterinary-internal-medicine-expert-consult/ettinger/978-0-323-31211-0")!)
                    }
                    Text(tr("Nota: Los intervalos de referencia pueden variar entre laboratorios y deben interpretarse en el contexto clínico de cada paciente."))
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle(tr("Cómo usar Vet Analysis"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button(tr("Cerrar")) { dismiss() } }
        }
    }
}
