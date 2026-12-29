import SwiftUI
import PhotosUI
import UIKit
import UniformTypeIdentifiers

struct ContentView: View {
    @AppStorage("appLanguage") private var tr: AppLanguage = .es
    @State private var species: Species = .dog
    @State private var age = "adult"
    @State private var selection: [PhotosPickerItem] = []
    @State private var pages: [LabPage] = []
    @State private var selectedPage = 0
    @State private var scans: [PageScan] = []
    @State private var scanProgress = 0
    private let maxPages = 12
    @State private var loading = false
    private var results: [Observation] { scans.flatMap(\.observations) }
    private var currentObservations: [Observation] { scans.indices.contains(selectedPage) ? scans[selectedPage].observations : [] }
    @State private var analyzing = false
    @State private var notice: String?
    @StateObject private var favorites = Favorites()
    @State private var showHelp = false
    @State private var showFavorites = false
    @State private var showCamera = false
    @State private var showFiles = false
    @State private var showSummary = false


    private func select(_ choice: Species) {
        guard choice != species else { return }
        if !choice.isDogOrCat { age = "adult" }
        species = choice
        scans = []
        notice = nil
    }

    private func speciesImage(_ asset: String) -> Image {
        Image(asset).renderingMode(.original)
    }

    private func tile(_ icon: Image, _ name: String, selected: Bool) -> some View {
        VStack(spacing: 3) {
            icon.resizable().scaledToFit()
                .frame(width: 54, height: 54)
                .foregroundStyle(Color.indigo)
                .padding(2)
                .background(Color(uiColor: .systemBackground), in: RoundedRectangle(cornerRadius: 12))
                .accessibilityHidden(true)
            Text(name).font(.subheadline.bold()).lineLimit(2, reservesSpace: true)
                .minimumScaleFactor(0.75).multilineTextAlignment(.center)
        }
        .padding(.horizontal, 3).padding(.vertical, 4)
        .frame(maxWidth: .infinity)
        .foregroundStyle(selected ? Color.white : Color.primary)
        .background(selected ? Color.indigo : Color(uiColor: .secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func choices(_ list: [Species]) -> some View {
        ForEach(list) { item in
            Button { select(item) } label: {
                Label {
                    Text(tr(item.title) + (item == species ? " ✓" : ""))
                } icon: {
                    speciesImage(item.iconAsset)
                }
                if let latin = item.scientific { Text(latin) }
            }
        }
    }

    private func speciesMenu(_ title: String, icon: String, list: [Species]) -> some View {
        Menu {
            choices(list)
        } label: {
            Label {
                Text(tr(title))
            } icon: {
                speciesImage(icon)
            }
        }
    }

    @ViewBuilder private var speciesPicker: some View {
        HStack(spacing: 8) {
            ForEach([Species.dog, Species.cat]) { choice in
                Button { select(choice) } label: {
                    tile(speciesImage(choice.iconAsset), tr(choice.title), selected: choice == species)
                }.buttonStyle(.plain)
            }
            Menu {
                choices(Species.other)
                Divider()
                speciesMenu("Quelonios", icon: Species.longNeck.iconAsset, list: Species.chelonians)
                speciesMenu("Serpientes", icon: Species.carpet.iconAsset, list: Species.snakes)
                speciesMenu("Lagartos", icon: Species.pogona.iconAsset, list: Species.lizards)
            } label: {
                tile(species.isDogOrCat ? Image(systemName: "pawprint.fill") : speciesImage(species.iconAsset),
                     tr(species.isDogOrCat ? "Otras especies" : species.title) + " ˅",
                     selected: !species.isDogOrCat)
            }.buttonStyle(.plain)
        }
        if species.isDogOrCat {
            Picker(tr("Edad"), selection: $age) {
                Text(tr("Adulto")).tag("adult")
                Text(tr(species == .cat ? "Gatito" : "Cachorro")).tag("puppy")
            }.pickerStyle(.segmented)
                .onChange(of: age) { _, _ in scans = []; notice = nil }
        } else {
            VStack(alignment: .leading, spacing: 4) {
                Text(tr(species.title)).bold()
                if let latin = species.scientific { Text(latin).italic() }
                Text(tr("Comprueba los intervalos del laboratorio, la edad y el método antes de interpretar el informe."))
                    .foregroundStyle(.secondary)
                if species == .longNeck || species == .shortNeck {
                    Text(tr("Datos publicados en hembras grávidas.")).foregroundStyle(.orange)
                }
            }.font(.footnote)
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text(tr("Analítica veterinaria")).font(.title2.bold())
                    Text(tr("Importa o fotografía una analítica para revisar sus parámetros."))
                        .foregroundStyle(.secondary).font(.subheadline)

                    speciesPicker

                    HStack(spacing: 5) { importButtons }
                        .font(.caption.weight(.semibold))
                        .controlSize(.small)
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)

                    if loading { ProgressView() }
                    if pages.indices.contains(selectedPage) {
                        HStack {
                            Button { selectedPage -= 1 } label: { Image(systemName: "chevron.left") }
                                .disabled(selectedPage == 0)
                            Spacer()
                            Text("\(tr("Página")) \(selectedPage + 1) / \(pages.count)").monospacedDigit()
                            Spacer()
                            Button { selectedPage += 1 } label: { Image(systemName: "chevron.right") }
                                .disabled(selectedPage + 1 >= pages.count)
                            Button(role: .destructive) {
                                pages.remove(at: selectedPage)
                                selectedPage = max(0, min(selectedPage, pages.count - 1))
                                scans = []
                                notice = nil
                            } label: { Image(systemName: "trash") }
                                .accessibilityLabel(Text(tr("Eliminar imagen")))
                        }.buttonStyle(.bordered)
                        ImageOverlay(image: pages[selectedPage].image, observations: currentObservations)
                            .id(ObjectIdentifier(pages[selectedPage].image))
                            .overlay { if analyzing { ScanSweep() } }
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                    } else {
                        ContentUnavailableView {
                            Label(tr("Añade una analítica"), systemImage: "doc.text.viewfinder")
                        } description: {
                            Text(tr("Usa la cámara, Fotos o Archivos (imagen o PDF)."))
                        }
                    }

                    if let notice {
                        Text(tr(notice)).font(.footnote).foregroundStyle(.orange)
                    }

                    if !results.isEmpty {
                        Button { showSummary = true } label: {
                            Label(tr("Ver resumen"), systemImage: "list.bullet.rectangle")
                                .frame(maxWidth: .infinity)
                        }.buttonStyle(.borderedProminent)
                    }
                    Text(tr("Prototipo experimental: comprueba cada valor, unidad y rango antes del uso clínico."))
                        .font(.caption).foregroundStyle(.secondary)
                }.padding(20).disabled(loading || analyzing)
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                if !pages.isEmpty {
                    Button {
                        Task { await run() }
                    } label: {
                        HStack {
                            Spacer()
                            if analyzing { ProgressView().tint(.white) }
                            Text(analyzing ? "\(tr("Analizando…")) \(scanProgress)/\(pages.count)" :
                                 "\(tr("Analizar imágenes")) (\(pages.count))")
                            Spacer()
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(loading || analyzing)
                    .padding(.horizontal, 20).padding(.vertical, 8)
                    .background(.regularMaterial)
                }
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("Vet Analysis")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .topBarLeading) {
                    Button { showHelp = true } label: { Image(systemName: "info.circle") }
                        .accessibilityLabel(Text(tr("Cómo usar Vet Analysis")))
                    Button { showFavorites = true } label: { Image(systemName: "star") }
                        .accessibilityLabel(Text(tr("Favoritos")))
                }
                ToolbarItem(placement: .topBarTrailing) { LanguageButton() }
            }
            .sheet(isPresented: $showCamera) { CameraPicker { photo in load { [LabPage.photo(photo)] } } }
            .onAppear { favorites.reload() }
            .sheet(isPresented: $showHelp) { HelpView(tr: tr) }
            .sheet(isPresented: $showFavorites) { FavoritesView().environmentObject(favorites) }
            .sheet(isPresented: $showSummary) { SummaryView(scans: $scans, species: species).environmentObject(favorites) }
            .fileImporter(isPresented: $showFiles, allowedContentTypes: [.image, .pdf], allowsMultipleSelection: true) { response in
                switch response {
                case .success(let urls):
                    load {
                        var imported = [LabPage]()
                        for url in urls {
                            let first = try LabPage.file(url)
                            imported.append(contentsOf: try Self.expand(first))
                            if imported.count > 12 { throw ImportLimit.exceeded }
                        }
                        return imported
                    }
                case .failure: notice = "No se pudo abrir la imagen o el PDF."
                }
            }
            .onChange(of: selection) { _, items in
                guard !items.isEmpty else { return }
                load {
                    var imported = [LabPage]()
                    for item in items {
                        guard let data = try await item.loadTransferable(type: Data.self) else {
                            throw CocoaError(.fileReadUnknown)
                        }
                        imported.append(contentsOf: try Self.expand(LabPage.open(data)))
                        if imported.count > 12 { throw ImportLimit.exceeded }
                    }
                    return imported
                }
                selection = []
            }
        }.tint(.indigo)
    }


    @ViewBuilder private var importButtons: some View {
        Button { showCamera = true } label: {
            HStack(spacing: 3) { Image(systemName: "camera"); Text(tr("Cámara")) }
                .frame(maxWidth: .infinity, minHeight: 34)
        }.buttonStyle(.borderedProminent)
        PhotosPicker(selection: $selection, maxSelectionCount: max(1, maxPages - pages.count), matching: .images) {
            HStack(spacing: 3) { Image(systemName: "photo"); Text(tr("Fototeca")) }
                .frame(maxWidth: .infinity, minHeight: 34)
        }.buttonStyle(.bordered)
        Button { showFiles = true } label: {
            HStack(spacing: 3) { Image(systemName: "folder"); Text(tr("Archivos")) }
                .frame(maxWidth: .infinity, minHeight: 34)
        }.buttonStyle(.bordered)
    }

    private enum ImportLimit: Error { case exceeded }

    nonisolated private static func expand(_ first: LabPage) throws -> [LabPage] {
        guard first.count <= 12 else { throw ImportLimit.exceeded }
        guard let pdf = first.pdf, first.count > 1 else { return [first] }
        return [first] + (try (1..<first.count).map { try LabPage.open(pdf, pdf: true, index: $0) })
    }

    private func load(_ operation: @escaping @Sendable () async throws -> [LabPage]) {
        guard !loading && !analyzing else { return }
        loading = true
        notice = nil
        Task { @MainActor in
            defer { loading = false }
            do {
                let imported = try await Task.detached(priority: .userInitiated, operation: operation).value
                guard pages.count + imported.count <= maxPages else { throw ImportLimit.exceeded }
                let firstNew = pages.count
                pages.append(contentsOf: imported)
                if !imported.isEmpty { selectedPage = firstNew; scans = [] }
            } catch ImportLimit.exceeded {
                notice = "Máximo de 12 imágenes o páginas por análisis. Elimina alguna antes de añadir más."
            } catch {
                notice = "No se pudo abrir la imagen o el PDF."
            }
        }
    }

    @MainActor private func run() async {
        guard !analyzing && !loading && !pages.isEmpty else { return }
        analyzing = true
        notice = nil
        scans = []
        scanProgress = 0
        let currentSpecies = species, currentAge = age
        let input = pages
        var output = [PageScan]()
        for (index, page) in input.enumerated() {
            selectedPage = index
            scanProgress = index + 1
            do {
                let scan = try await Task.detached(priority: .userInitiated) {
                    try AnalysisEngine.shared.scan(page, species: currentSpecies, age: currentAge)
                }.value
                output.append(scan)
            } catch {
                output.append(PageScan(failed: true))
            }
        }
        scans = output
        selectedPage = 0
        analyzing = false
        if results.isEmpty { notice = "No se reconocieron parámetros evaluables; revisa nitidez, formato y unidades." }
        showSummary = true
    }

}

private struct ScanSweep: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var bottom = false
    var body: some View {
        GeometryReader { geo in
            if reduceMotion {
                ProgressView().padding().background(.regularMaterial, in: Capsule())
                    .position(x: geo.size.width / 2, y: geo.size.height / 2)
            } else {
                LinearGradient(colors: [.clear, .teal.opacity(0.35)], startPoint: .top, endPoint: .bottom)
                    .frame(height: 52)
                    .overlay(alignment: .bottom) {
                        Rectangle().fill(.mint).frame(height: 3).shadow(color: .teal, radius: 5)
                    }
                    .offset(y: (bottom ? geo.size.height : 3) - 52)
                    .onAppear {
                        withAnimation(.easeInOut(duration: 1.5).repeatForever(autoreverses: true)) {
                            bottom = true
                        }
                    }
            }
        }.clipped().allowsHitTesting(false).accessibilityHidden(true)
    }
}

struct ImageOverlay: View {
    let image: UIImage
    let observations: [Observation]
    @State private var scale: CGFloat = 1
    @State private var pan: CGSize = .zero
    @GestureState private var pinch: CGFloat = 1
    @GestureState private var drag: CGSize = .zero

    private func bounded(_ size: CGSize, _ zoom: CGFloat, _ translation: CGSize) -> CGSize {
        let x = size.width * (zoom - 1) / 2
        let y = size.height * (zoom - 1) / 2
        return CGSize(width: min(x, max(-x, pan.width + translation.width)),
                      height: min(y, max(-y, pan.height + translation.height)))
    }

    var body: some View {
        GeometryReader { geo in
            let zoom = min(6, max(1, scale * pinch))
            ZStack {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(width: geo.size.width, height: geo.size.height)
                ForEach(observations) { obs in
                    let color: Color = obs.status == .normal ? .green : obs.status == .unchecked ? .gray : .red
                    Ellipse()
                        .stroke(color, lineWidth: 2.5)
                        .background(color.opacity(0.08), in: Ellipse())
                        .frame(width: max(18, obs.rect.width * geo.size.width + 10),
                               height: max(16, obs.rect.height * geo.size.height + 8))
                        .position(x: obs.rect.midX * geo.size.width,
                                  y: (1 - obs.rect.midY) * geo.size.height)
                }
            }
            .scaleEffect(zoom)
            .offset(bounded(geo.size, zoom, drag))
            .frame(width: geo.size.width, height: geo.size.height)
            .contentShape(Rectangle())
            .clipped()
            .gesture(MagnifyGesture()
                .updating($pinch) { value, state, _ in state = value.magnification }
                .onEnded { value in
                    scale = min(6, max(1, scale * value.magnification))
                    pan = bounded(geo.size, scale, .zero)
                })
            .gesture(DragGesture(minimumDistance: 5)
                .updating($drag) { value, state, _ in state = value.translation }
                .onEnded { value in pan = bounded(geo.size, scale, value.translation) },
                including: scale > 1 ? .all : .none)
            .onTapGesture(count: 2) { scale = 1; pan = .zero }
        }
        .aspectRatio(image.size.width / max(image.size.height, 1), contentMode: .fit)
    }
}

struct CameraPicker: UIViewControllerRepresentable {
    let didPick: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = UIImagePickerController.isSourceTypeAvailable(.camera) ? .camera : .photoLibrary
        picker.delegate = context.coordinator
        return picker
    }
    func updateUIViewController(_ picker: UIImagePickerController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        let parent: CameraPicker
        init(_ parent: CameraPicker) { self.parent = parent }
        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage { parent.didPick(image) }
            parent.dismiss()
        }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { parent.dismiss() }
    }
}
