import CarnetCore
import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers

enum ScanStep: Int, CaseIterable {
    case imported
    case reading
    case verification

    var label: String {
        switch self {
        case .imported: return String(localized: "Document importé")
        case .reading: return String(localized: "Lecture")
        case .verification: return String(localized: "Vérification")
        }
    }

    var symbol: String {
        switch self {
        case .imported: return "tray.and.arrow.down.fill"
        case .reading: return "text.viewfinder"
        case .verification: return "checkmark.circle.fill"
        }
    }
}

/// Les trois étapes du scan, toujours visibles : où l'on en est, ce qui est fait.
struct ScanSteps: View {
    var current: ScanStep
    /// Aucune étape n'est encore atteinte (choix du document).
    var notStarted = false

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(ScanStep.allCases, id: \.self) { step in
                let done: Bool = !notStarted && step.rawValue < current.rawValue
                let active: Bool = !notStarted && step == current
                VStack(spacing: 6) {
                    Image(systemName: done ? "checkmark.circle.fill" : step.symbol)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(done ? Theme.success : (active ? Theme.accent : Theme.textSecondary.opacity(0.6)))
                        .frame(height: 26)
                    Text(step.label)
                        .font(.caption.weight(active ? .semibold : .regular))
                        .foregroundStyle(active || done ? Theme.text : Theme.textSecondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(step.label)
                .accessibilityValue(done ? String(localized: "Terminé") : (active ? String(localized: "En cours") : String(localized: "À venir")))
            }
        }
        .padding(.vertical, 4)
    }
}

/// Scan d'une facture : import, lecture sur l'appareil, puis vérification dans le formulaire d'entretien.
struct ScanFlowView: View {
    enum Phase {
        case choose
        case reading(StoredFile)
        case verify(StoredFile, ScanPrefill?)
        case failed(StoredFile?, String)
    }

    @Environment(AppEnvironment.self) private var environment
    @Environment(\.dismiss) private var dismiss
    let vehicle: Vehicle
    var service = OCRService()

    @State private var phase: Phase = .choose
    @State private var task: Task<Void, Never>?
    @State private var showCamera = false
    @State private var showPhotos = false
    @State private var showFiles = false
    @State private var photoItem: PhotosPickerItem?

    var body: some View {
        switch phase {
        case .verify(let file, let prefill):
            ServiceEditor(vehicle: vehicle, service: nil, prefill: prefill, files: [file], showsScanSteps: prefill != nil)
        default:
            NavigationStack {
                content
                    .navigationTitle(String(localized: "Scanner une facture"))
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) { Button(String(localized: "Annuler")) { cancel() } }
                    }
                    .background(Theme.background.ignoresSafeArea())
            }
            .fullScreenCover(isPresented: $showCamera) {
                CameraPicker { image in importing { try environment.files.importImage(image, originalName: "facture.jpg") } }
                    .ignoresSafeArea()
            }
            .photosPicker(isPresented: $showPhotos, selection: $photoItem, matching: .images)
            .onChange(of: photoItem) { _, item in
                guard let item else { return }
                photoItem = nil
                Task {
                    let data: Data? = try? await item.loadTransferable(type: Data.self)
                    importing {
                        guard let data else { throw AttachmentError.unreadable }
                        return try environment.files.importData(data, originalName: "facture.jpg")
                    }
                }
            }
            .fileImporter(isPresented: $showFiles, allowedContentTypes: [.pdf, .image]) { result in
                guard case .success(let url) = result else { return }
                importing { try environment.files.importFile(at: url) }
            }
            .interactiveDismissDisabled()
            .task {
                #if DEBUG
                // Capture d'écran : lit directement la facture fictive de démonstration.
                if LaunchConfiguration.screen == "scan", case .choose = phase {
                    importing { try environment.files.importImage(DemoData.invoiceImage(), originalName: "facture-demo.jpg") }
                }
                #endif
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        VStack(spacing: Theme.Space.xl) {
            switch phase {
            case .choose:
                ScanSteps(current: .imported, notStarted: true).card()
                Image(Illustration.scan).resizable().scaledToFit().frame(maxHeight: 170).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Theme.Space.s) {
                    Text("Choisissez la facture").font(.title3.weight(.semibold))
                    Text("La lecture se fait entièrement sur votre iPhone, sans connexion. Vous vérifierez chaque valeur avant d’enregistrer.")
                        .font(.subheadline).foregroundStyle(Theme.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                VStack(spacing: Theme.Space.s) {
                    if UIImagePickerController.isSourceTypeAvailable(.camera) {
                        Button { showCamera = true } label: { Label(String(localized: "Prendre une photo"), systemImage: "camera.fill") }
                            .buttonStyle(.primary)
                    }
                    Button { showPhotos = true } label: { Label(String(localized: "Choisir dans Photos"), systemImage: "photo.on.rectangle") }
                        .buttonStyle(.secondary)
                    Button { showFiles = true } label: { Label(String(localized: "Choisir dans Fichiers (image ou PDF)"), systemImage: "folder.fill") }
                        .buttonStyle(.secondary)
                }
                Spacer()
            case .reading:
                ScanSteps(current: .reading).card()
                Spacer()
                ProgressView().controlSize(.large)
                Text("Lecture du document…").font(.headline)
                Text("Date, prestataire, total et compteur sont recherchés dans le texte.")
                    .font(.subheadline).foregroundStyle(Theme.textSecondary).multilineTextAlignment(.center)
                Spacer()
                Button(String(localized: "Annuler la lecture"), role: .cancel) { cancel() }
                    .buttonStyle(.secondary)
            case .failed(let file, let message):
                ScanSteps(current: file == nil ? .imported : .reading, notStarted: file == nil).card()
                Spacer()
                Image(systemName: "doc.questionmark.fill").font(.system(size: 48)).foregroundStyle(Theme.warning).accessibilityHidden(true)
                Text(message).font(.headline).multilineTextAlignment(.center)
                Spacer()
                VStack(spacing: Theme.Space.s) {
                    if let file {
                        Button(String(localized: "Joindre le document et saisir l’entretien")) { phase = .verify(file, nil) }
                            .buttonStyle(.primary)
                    }
                    Button(String(localized: "Choisir un autre document")) {
                        if let file { environment.files.delete(file.fileName) }
                        phase = .choose
                    }
                    .buttonStyle(.secondary)
                }
            case .verify:
                EmptyView()
            }
        }
        .padding(Theme.Space.l)
    }

    private func importing(_ work: () throws -> StoredFile) {
        do {
            start(try work())
        } catch {
            phase = .failed(nil, (error as? LocalizedError)?.errorDescription ?? AttachmentError.unreadable.errorDescription ?? "")
        }
    }

    private func start(_ file: StoredFile) {
        phase = .reading(file)
        let url: URL = environment.files.url(for: file.fileName)
        task = Task {
            do {
                let result: OCRResult = try await service.read(fileURL: url, mediaType: file.mediaType)
                try Task.checkCancellation()
                let parsed: ParsedInvoice = InvoiceParser.parse(result.text)
                if parsed.isEmpty {
                    phase = .failed(file, String(localized: "Aucune valeur n’a pu être reconnue dans ce document."))
                } else {
                    phase = .verify(file, ScanPrefill(parsed))
                }
            } catch is CancellationError {
                // Annulé par l'utilisateur : le fichier a déjà été retiré.
            } catch let error as OCRError {
                phase = .failed(file, Self.message(error))
            } catch {
                phase = .failed(file, Self.message(.unreadable))
            }
        }
    }

    static func message(_ error: OCRError) -> String {
        switch error {
        case .tooLarge: return String(localized: "Ce document est trop volumineux pour être lu automatiquement.")
        case .tooManyPages: return String(localized: "Ce PDF contient trop de pages pour être lu automatiquement (12 au maximum).")
        case .unreadable: return String(localized: "Ce document n’a pas pu être lu.")
        case .empty: return String(localized: "Ce document semble illisible : aucun texte n’a été reconnu.")
        }
    }

    private func cancel() {
        task?.cancel()
        switch phase {
        case .reading(let file): environment.files.delete(file.fileName)
        case .failed(let file, _): if let file { environment.files.delete(file.fileName) }
        default: break
        }
        dismiss()
    }
}
