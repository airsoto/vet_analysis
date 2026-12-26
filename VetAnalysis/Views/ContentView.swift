import SwiftUI
import PhotosUI
import UIKit
import UniformTypeIdentifiers

struct ContentView: View {
    @AppStorage("appLanguage") private var tr: AppLanguage = .es
    @State private var species: Species = .dog
    @State private var age = "adult"
    @State private var selection: PhotosPickerItem?
    @State private var image: UIImage?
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
                        .onChange(of: age) { _, _ in results = [] }

                    HStack(spacing: 10) {
                        Button { showCamera = true } label: {
                            Label(tr("Cámara"), systemImage: "camera")
                        }.buttonStyle(.borderedProminent)

                        PhotosPicker(selection: $selection, matching: .images) {
                            Label(tr("Fototeca"), systemImage: "photo")
                        }.buttonStyle(.bordered)

                        Button { showFiles = true } label: {
                            Image(systemName: "folder")
                        }.accessibilityLabel(Text(tr("Importar imagen")))
                            .buttonStyle(.bordered)
                    }

                    if let image {
                        ImageOverlay(image: image, observations: results)
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                        Button {
                            Task { await run(image) }
                        } label: {
                            HStack {
                                Spacer()
                                if analyzing { ProgressView().tint(.white) }
                                Text(analyzing ? tr("Analizando…") : tr("Analizar imagen"))
                                Spacer()
                            }
                        }.buttonStyle(.borderedProminent).disabled(analyzing)
                    } else {
                        ContentUnavailableView {
                            Label(tr("Añade una analítica"), systemImage: "doc.text.viewfinder")
                        } description: {
                            Text(tr("Usa la cámara, la fototeca o un archivo de imagen."))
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
                }.padding(20)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("Vet Analysis")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { LanguageButton() }
            }
            .sheet(isPresented: $showCamera) { CameraPicker { setImage($0) } }
            .sheet(isPresented: $showSummary) { SummaryView(observations: results, species: species) }
            .fileImporter(isPresented: $showFiles, allowedContentTypes: [.image, .jpeg, .png, .heic]) { response in
                guard case let .success(url) = response else { return }
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                if let data = try? Data(contentsOf: url), let opened = UIImage(data: data) {
                    setImage(opened)
                } else {
                    notice = "No se pudo leer la imagen."
                }
            }
            .onChange(of: selection) { _, item in
                Task {
                    if let data = try? await item?.loadTransferable(type: Data.self),
                       let opened = UIImage(data: data) {
                        await MainActor.run { setImage(opened) }
                    }
                }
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

    private func setImage(_ newImage: UIImage) {
        image = newImage
        results = []
        notice = nil
    }

    @MainActor private func run(_ image: UIImage) async {
        analyzing = true
        defer { analyzing = false }
        do {
            let recognized = try await AnalysisEngine.shared.recognize(image)
            results = AnalysisEngine.shared.analyze(recognized, species: species, age: age)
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
