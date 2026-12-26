import SwiftUI
import PhotosUI
import UIKit
import UniformTypeIdentifiers

struct ContentView: View {
    @AppStorage("appLanguage") private var tr: AppLanguage = .es
    @State private var species: Species = .dog
    @State private var age = "adult"
    @State private var selection: PhotosPickerItem?
    @State private var page: LabPage?
    @State private var loading = false
    @State private var results: [Observation] = []
    @State private var analyzing = false
    @State private var notice: String?
    @State private var showCamera = false
    @State private var showFiles = false
    @State private var showSummary = false

    private var abnormal: [Observation] {
        results.filter { $0.status == .high || $0.status == .low }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text(tr("Analítica veterinaria")).font(.title2.bold())
                    Text(tr("Importa o fotografía una analítica para revisar sus parámetros."))
                        .foregroundStyle(.secondary).font(.subheadline)

                    HStack(spacing: 12) {
                        ForEach(Species.allCases) { choice in
                            Button {
                                species = choice
                                results = []
                                notice = nil
                            } label: {
                                VStack(spacing: 8) {
                                    Image(systemName: choice.icon).font(.system(size: 32))
                                    Text(tr(choice.title)).font(.subheadline.bold())
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 16)
                                .foregroundStyle(species == choice ? .white : .primary)
                                .background(species == choice ? Color.indigo : Color(uiColor: .secondarySystemGroupedBackground))
                                .clipShape(RoundedRectangle(cornerRadius: 16))
                            }.buttonStyle(.plain)
                        }
                    }

                    Picker(tr("Edad"), selection: $age) {
                        Text(tr("Adulto")).tag("adult")
                        Text(tr(species == .cat ? "Gatito" : "Cachorro")).tag("puppy")
                    }.pickerStyle(.segmented)
                        .onChange(of: age) { _, _ in results = []; notice = nil }

                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 10) { importButtons.fixedSize() }
                        VStack { importButtons }
                    }

                    if loading { ProgressView() }
                    if let page {
                        if page.count > 1 { pageSelector(page) }
                        ImageOverlay(image: page.image, observations: results)
                            .overlay { if analyzing { ScanSweep() } }
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                        Button {
                            Task { await run(page) }
                        } label: {
                            HStack {
                                Spacer()
                                if analyzing { ProgressView().tint(.white) }
                                Text(analyzing ? tr("Analizando…") : tr("Analizar imagen"))
                                Spacer()
                            }
                        }.buttonStyle(.borderedProminent)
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
                        HStack(spacing: 8) {
                            metric(tr("Reconocidos"), results.count)
                            metric(tr("Desviaciones"), abnormal.count)
                            metric(tr("Sin evaluar"), results.filter { $0.status == .unchecked }.count)
                        }
                        Button { showSummary = true } label: {
                            Label(tr("Ver resumen"), systemImage: "list.bullet.rectangle")
                                .frame(maxWidth: .infinity)
                        }.buttonStyle(.borderedProminent)
                    }
                    Text(tr("Prototipo experimental: comprueba cada valor, unidad y rango antes del uso clínico."))
                        .font(.caption).foregroundStyle(.secondary)
                }.padding(20).disabled(loading || analyzing)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("Vet Analysis")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { LanguageButton() }
            }
            .sheet(isPresented: $showCamera) { CameraPicker { photo in load { LabPage.photo(photo) } } }
            .sheet(isPresented: $showSummary) { SummaryView(observations: results, species: species) }
            .fileImporter(isPresented: $showFiles, allowedContentTypes: [.image, .pdf]) { response in
                switch response {
                case .success(let url): load { try LabPage.file(url) }
                case .failure: notice = "No se pudo abrir la imagen o el PDF."
                }
            }
            .onChange(of: selection) { _, item in
                guard let item else { return }
                load {
                    guard let data = try await item.loadTransferable(type: Data.self) else {
                        throw CocoaError(.fileReadUnknown)
                    }
                    return try LabPage.open(data)
                }
                selection = nil
            }
        }.tint(.indigo)
    }

    private func metric(_ label: String, _ number: Int) -> some View {
        VStack(spacing: 5) {
            Text("\(number)").font(.title2.bold().monospacedDigit())
            Text(label).font(.caption).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(Color(uiColor: .secondarySystemGroupedBackground))
            .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    @ViewBuilder private var importButtons: some View {
        Button { showCamera = true } label: {
            Label(tr("Cámara"), systemImage: "camera")
        }.buttonStyle(.borderedProminent)
        PhotosPicker(selection: $selection, matching: .images) {
            Label(tr("Fototeca"), systemImage: "photo")
        }.buttonStyle(.bordered)
        Button { showFiles = true } label: {
            Label(tr("Archivos"), systemImage: "folder")
        }.buttonStyle(.bordered)
    }

    private func pageSelector(_ page: LabPage) -> some View {
        HStack {
            Button { changePage(page, -1) } label: { Image(systemName: "chevron.left") }
                .disabled(page.index == 0).accessibilityLabel(Text(tr("Página anterior")))
            Spacer()
            Text("\(tr("Página")) \(page.index + 1) / \(page.count)").monospacedDigit()
            Spacer()
            Button { changePage(page, 1) } label: { Image(systemName: "chevron.right") }
                .disabled(page.index + 1 == page.count).accessibilityLabel(Text(tr("Página siguiente")))
        }.buttonStyle(.bordered)
    }

    private func changePage(_ page: LabPage, _ delta: Int) {
        guard let data = page.pdf else { return }
        load { try LabPage.open(data, pdf: true, index: page.index + delta) }
    }

    private func load(_ operation: @escaping @Sendable () async throws -> LabPage) {
        guard !loading && !analyzing else { return }
        loading = true
        notice = nil
        Task { @MainActor in
            defer { loading = false }
            do {
                page = try await Task.detached(priority: .userInitiated, operation: operation).value
                results = []
            } catch {
                notice = "No se pudo abrir la imagen o el PDF."
            }
        }
    }

    @MainActor private func run(_ page: LabPage) async {
        guard !analyzing && !loading else { return }
        analyzing = true
        notice = nil
        results = []
        defer { analyzing = false }
        let currentSpecies = species
        let currentAge = age
        do {
            results = try await Task.detached(priority: .userInitiated) {
                try AnalysisEngine.shared.scan(page, species: currentSpecies, age: currentAge)
            }.value
            if results.isEmpty {
                notice = "No se reconocieron parámetros evaluables; revisa nitidez, formato y unidades."
            } else {
                notice = nil
            }
        } catch {
            notice = "Error de reconocimiento de texto."
        }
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
    var body: some View {
        GeometryReader { geo in
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .frame(width: geo.size.width, height: geo.size.height)
            ForEach(observations.filter { $0.status == .high || $0.status == .low }) { obs in
                RoundedRectangle(cornerRadius: 4)
                    .stroke(Color.red, lineWidth: 2)
                    .background(Color.red.opacity(0.10))
                    .frame(width: obs.rect.width * geo.size.width,
                           height: obs.rect.height * geo.size.height)
                    .position(x: obs.rect.midX * geo.size.width,
                              y: (1 - obs.rect.midY) * geo.size.height)
            }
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
