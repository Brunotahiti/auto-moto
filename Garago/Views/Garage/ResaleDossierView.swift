import CarnetCore
import PDFKit
import SwiftData
import SwiftUI

/// Dossier de revente (Pro) : choix du contenu, aperçu, partage.
struct ResaleDossierView: View {
    @Environment(AppEnvironment.self) private var environment
    @Query private var services: [ServiceRecord]
    let vehicle: Vehicle

    @State private var options = DossierOptions()
    @State private var excluded: Set<UUID> = []
    @State private var preview: PreviewFile?
    @State private var errorMessage: String?

    struct PreviewFile: Identifiable {
        let id = UUID()
        let url: URL
        let pages: Int
    }

    private var own: [ServiceRecord] {
        services.filter { $0.vehicleUID == vehicle.uid }.sorted { ($0.date, $0.createdAt) > ($1.date, $1.createdAt) }
    }

    var body: some View {
        List {
            Section {
                Toggle(String(localized: "Prix payés"), isOn: $options.includePrices)
                Toggle(String(localized: "Prestataires"), isOn: $options.includeProviders)
                Toggle(String(localized: "Notes privées"), isOn: $options.includeNotes)
                Toggle(String(localized: "Immatriculation"), isOn: $options.includePlate)
                Toggle(String(localized: "VIN ou numéro de série"), isOn: $options.includeVIN)
                Toggle(String(localized: "Justificatifs joints"), isOn: $options.includeAttachments)
                if options.includeAttachments {
                    InfoBanner(
                        symbol: "exclamationmark.triangle.fill",
                        text: String(localized: "Vos factures peuvent contenir votre nom, votre adresse ou d’autres informations personnelles. Vérifiez l’aperçu avant de partager."),
                        tint: Theme.warning)
                }
            } header: {
                Text("Informations à inclure")
            } footer: {
                Text("Par défaut, les notes privées, l’immatriculation, le numéro de série et les justificatifs ne sont pas inclus.")
            }

            Section {
                if own.isEmpty {
                    Text("Aucun entretien enregistré pour ce véhicule.").foregroundStyle(Theme.textSecondary)
                }
                ForEach(own, id: \.uid) { service in
                    Button {
                        if excluded.contains(service.uid) { excluded.remove(service.uid) } else { excluded.insert(service.uid) }
                    } label: {
                        HStack(spacing: Theme.Space.m) {
                            Image(systemName: excluded.contains(service.uid) ? "circle" : "checkmark.circle.fill")
                                .font(.title3)
                                .foregroundStyle(excluded.contains(service.uid) ? Theme.textSecondary : Theme.accent)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(ServiceText.title(service)).foregroundStyle(Theme.text)
                                Text(Fmt.shortDay(service.date)).font(.footnote).foregroundStyle(Theme.textSecondary)
                            }
                            Spacer()
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(excluded.contains(service.uid) ? [] : [.isSelected])
                }
            } header: {
                HStack {
                    Text("Entretiens à présenter")
                    Spacer()
                    if !own.isEmpty {
                        Button(excluded.isEmpty ? String(localized: "Tout retirer") : String(localized: "Tout inclure")) {
                            excluded = excluded.isEmpty ? Set(own.map(\.uid)) : []
                        }
                        .font(.footnote)
                    }
                }
            }

            Section {
                Button {
                    generate()
                } label: {
                    Label(String(localized: "Aperçu du dossier PDF"), systemImage: "doc.richtext.fill")
                }
                .buttonStyle(.primary)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }
        }
        .screenBackground()
        .navigationTitle(String(localized: "Dossier de revente"))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            // Capture d'écran : ouvre directement l'aperçu (version de débogage uniquement).
            if LaunchConfiguration.screen == "apercu" {
                try? await Task.sleep(for: .seconds(1))
                generate()
            }
        }
        .sheet(item: $preview, onDismiss: {}) { file in
            PDFPreviewSheet(file: file)
        }
        .alert(String(localized: "Dossier non généré"), isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button(String(localized: "OK"), role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private func generate() {
        guard let logbook = environment.logbook else { return }
        let selected: Set<UUID> = Set(own.map(\.uid)).subtracting(excluded)
        do {
            let content: DossierContent = ResaleDossier.content(vehicle: vehicle, logbook: logbook, selected: selected, options: options)
            let result = try ResaleDossier.render(content)
            preview = PreviewFile(url: result.url, pages: result.pages)
        } catch {
            errorMessage = String(localized: "Le PDF n’a pas pu être créé. Vérifiez l’espace libre de l’iPhone, puis réessayez.")
        }
    }
}

/// Aperçu d'un PDF généré, avec la feuille de partage native. Le fichier temporaire est
/// supprimé à la fermeture de l'aperçu.
struct PDFPreviewSheet: View {
    @Environment(\.dismiss) private var dismiss
    let file: ResaleDossierView.PreviewFile

    var body: some View {
        NavigationStack {
            PDFKitView(url: file.url)
                .ignoresSafeArea(edges: .bottom)
                .navigationTitle(String(localized: "Aperçu · \(file.pages) pages"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button(String(localized: "Fermer")) { dismiss() } }
                    ToolbarItem(placement: .primaryAction) {
                        ShareLink(item: file.url) { Label(String(localized: "Partager"), systemImage: "square.and.arrow.up") }
                    }
                }
        }
        .onDisappear { ResaleDossier.discard(file.url) }
    }
}

struct PDFKitView: UIViewRepresentable {
    let url: URL

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.backgroundColor = UIColor(Theme.background)
        view.document = PDFDocument(url: url)
        return view
    }

    func updateUIView(_ view: PDFView, context: Context) {}
}
