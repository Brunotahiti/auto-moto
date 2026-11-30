import CarnetCore
import PhotosUI
import QuickLook
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Pièces jointes d'un formulaire en cours : les ajouts et retraits ne sont appliqués
/// au carnet qu'à l'enregistrement, et annulés proprement sinon.
@MainActor
@Observable
final class AttachmentDraft {
    struct Item: Identifiable, Equatable {
        let id: UUID
        var fileName: String
        var originalName: String
        var mediaType: MediaType
        var sha256: String
        /// Pièce déjà enregistrée dans le carnet (sinon : ajoutée dans ce formulaire).
        var existingUID: UUID?
        var stored: StoredFile?
    }

    private(set) var items: [Item]
    private var removedExisting: [UUID] = []

    init(existing: [Attachment] = [], pending: [StoredFile] = []) {
        items = existing.map {
            Item(id: $0.uid, fileName: $0.fileName, originalName: $0.originalName, mediaType: $0.mediaType, sha256: $0.sha256, existingUID: $0.uid)
        }
        for stored in pending { add(stored) }
    }

    var hashes: Set<String> { Set(items.map(\.sha256)) }

    func add(_ stored: StoredFile) {
        items.append(Item(
            id: UUID(), fileName: stored.fileName, originalName: stored.originalName, mediaType: stored.mediaType,
            sha256: stored.sha256, stored: stored))
    }

    func remove(_ item: Item, files: AttachmentStore) {
        if let existingUID = item.existingUID {
            removedExisting.append(existingUID)
        } else {
            files.delete(item.fileName)
        }
        items.removeAll { $0.id == item.id }
    }

    /// Applique les ajouts et retraits au carnet.
    func commit(_ logbook: Logbook, owner: AttachmentOwner, ownerUID: UUID) {
        let existing: [Attachment] = logbook.attachments(owner: owner, ownerUID: ownerUID)
        for attachment in existing where removedExisting.contains(attachment.uid) { logbook.delete(attachment) }
        for item in items {
            if let stored = item.stored { logbook.addAttachment(stored, owner: owner, ownerUID: ownerUID) }
        }
        removedExisting = []
        items = items.map { item in
            var copy = item
            copy.stored = nil
            return copy
        }
    }

    /// Abandon du formulaire : les fichiers ajoutés sont supprimés, les pièces existantes restent.
    func discard(files: AttachmentStore) {
        for item in items where item.stored != nil { files.delete(item.fileName) }
    }
}

/// Bande de pièces jointes : vignettes, aperçu, ajout par appareil photo, Photos ou Fichiers.
struct AttachmentStrip: View {
    @Environment(AppEnvironment.self) private var environment
    var draft: AttachmentDraft
    var canEdit = true

    @State private var preview: URL?
    @State private var showCamera = false
    @State private var showPhotos = false
    @State private var showFiles = false
    @State private var photoItems: [PhotosPickerItem] = []
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            if !draft.items.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Theme.Space.s) {
                        ForEach(draft.items) { item in thumbnail(item) }
                    }
                    .padding(.vertical, 2)
                }
            }
            if canEdit {
                Menu {
                    if UIImagePickerController.isSourceTypeAvailable(.camera) {
                        Button { showCamera = true } label: { Label(String(localized: "Prendre une photo"), systemImage: "camera.fill") }
                    }
                    Button { showPhotos = true } label: { Label(String(localized: "Choisir dans Photos"), systemImage: "photo.on.rectangle") }
                    Button { showFiles = true } label: { Label(String(localized: "Choisir dans Fichiers"), systemImage: "folder.fill") }
                } label: {
                    Label(String(localized: "Joindre un justificatif"), systemImage: "paperclip")
                }
            }
        }
        .quickLookPreview($preview)
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker { image in add { try environment.files.importImage(image, originalName: "photo.jpg") } }
                .ignoresSafeArea()
        }
        .photosPicker(isPresented: $showPhotos, selection: $photoItems, maxSelectionCount: 6, matching: .images)
        .onChange(of: photoItems) { _, items in loadPhotos(items) }
        .fileImporter(isPresented: $showFiles, allowedContentTypes: [.pdf, .image], allowsMultipleSelection: true) { result in
            guard case .success(let urls) = result else { return }
            for url in urls { add { try environment.files.importFile(at: url) } }
        }
        .alert(String(localized: "Pièce non ajoutée"), isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button(String(localized: "OK"), role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private func add(_ work: () throws -> StoredFile) {
        do {
            draft.add(try work())
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? AttachmentError.unreadable.errorDescription
        }
    }

    private func loadPhotos(_ items: [PhotosPickerItem]) {
        guard !items.isEmpty else { return }
        photoItems = []
        Task {
            for item in items {
                if let data = try? await item.loadTransferable(type: Data.self) {
                    add { try environment.files.importData(data, originalName: "photo.jpg") }
                } else {
                    errorMessage = AttachmentError.unreadable.errorDescription
                }
            }
        }
    }

    private func thumbnail(_ item: AttachmentDraft.Item) -> some View {
        Button {
            preview = environment.files.url(for: item.fileName)
        } label: {
            ZStack {
                Theme.surfaceRaised
                if let image = environment.files.thumbnail(fileName: item.fileName, mediaType: item.mediaType, side: 160) {
                    Image(uiImage: image).resizable().scaledToFill()
                } else {
                    Image(systemName: item.mediaType == .pdf ? "doc.richtext.fill" : "photo").foregroundStyle(Theme.textSecondary)
                }
            }
            .frame(width: 76, height: 76)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.separator, lineWidth: 0.5))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(item.mediaType == .pdf ? String(localized: "Justificatif PDF") : String(localized: "Justificatif photo"))
        .accessibilityHint(String(localized: "Ouvre l’aperçu"))
        .contextMenu {
            if canEdit {
                Button(role: .destructive) { draft.remove(item, files: environment.files) } label: {
                    Label(String(localized: "Retirer"), systemImage: "trash")
                }
            }
        }
        .overlay(alignment: .topTrailing) {
            if canEdit {
                Button { draft.remove(item, files: environment.files) } label: {
                    Image(systemName: "xmark.circle.fill")
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, .black.opacity(0.6))
                        .font(.title3)
                }
                .frame(width: 44, height: 44, alignment: .topTrailing)
                .offset(x: 6, y: -6)
                .accessibilityLabel(String(localized: "Retirer ce justificatif"))
            }
        }
    }
}

/// Appareil photo système. La photo est copiée dans le stockage de l'app, pas dans la photothèque.
struct CameraPicker: UIViewControllerRepresentable {
    @Environment(\.dismiss) private var dismiss
    var onImage: (UIImage) -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(onImage: onImage, dismiss: { dismiss() })
    }

    final class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        private let onImage: (UIImage) -> Void
        private let dismiss: () -> Void

        init(onImage: @escaping (UIImage) -> Void, dismiss: @escaping () -> Void) {
            self.onImage = onImage
            self.dismiss = dismiss
        }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage { onImage(image) }
            dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            dismiss()
        }
    }
}

/// Menu de changement de véhicule, dans la barre des onglets Entretien et Dépenses.
struct VehicleSwitcher: View {
    @Environment(AppSettings.self) private var settings
    var vehicles: [Vehicle]
    var current: Vehicle?

    var body: some View {
        if vehicles.count > 1, let current {
            Menu {
                Picker(String(localized: "Véhicule"), selection: Binding(
                    get: { current.uid }, set: { settings.selectedVehicleUID = $0 })
                ) {
                    ForEach(vehicles, id: \.uid) { vehicle in
                        Label(vehicle.name, systemImage: vehicle.kind.symbol).tag(vehicle.uid)
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: current.kind.symbol)
                    Text(current.name).lineLimit(1)
                    Image(systemName: "chevron.down").font(.caption2.weight(.bold))
                }
                .font(.subheadline.weight(.semibold))
            }
            .accessibilityLabel(String(localized: "Véhicule affiché"))
            .accessibilityValue(current.name)
        }
    }
}

/// Mention « à vérifier » d'un champ proposé par la lecture d'un document.
struct ReviewMark: View {
    var needsReview: Bool

    var body: some View {
        Label(
            needsReview ? String(localized: "À vérifier") : String(localized: "Détecté"),
            systemImage: needsReview ? "exclamationmark.triangle.fill" : "text.viewfinder")
            .font(.caption.weight(.semibold))
            .foregroundStyle(needsReview ? Theme.warning : Theme.accent)
    }
}
