import CarnetCore
import SwiftData
import SwiftUI
import UIKit
import UniformTypeIdentifiers

extension UTType {
    static let carnetBackup = UTType(exportedAs: BackupFormat.identifier)
}

struct SettingsView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(AppSettings.self) private var settings
    @Environment(ProStore.self) private var pro
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.openURL) private var openURL
    @Query(sort: \Vehicle.createdAt) private var vehicles: [Vehicle]

    @State private var showPaywall = false
    @State private var restoreMessage: String?
    @State private var confirmExport = false
    @State private var exported: ExportedFile?
    @State private var showImporter = false
    @State private var pendingRestore: PendingRestore?
    @State private var alertMessage: String?
    @State private var confirmErase = false
    @State private var confirmEraseFinal = false
    @State private var permission: NotificationPermission = .notDetermined

    struct ExportedFile: Identifiable {
        let id = UUID()
        let url: URL
    }

    struct PendingRestore: Identifiable {
        let id = UUID()
        let archive: BackupArchive
    }

    var body: some View {
        @Bindable var settings = settings
        NavigationStack {
            List {
                Section {
                    HStack(spacing: Theme.Space.m) {
                        CategoryIcon(symbol: pro.isPro ? "checkmark.seal.fill" : "seal", tint: pro.isPro ? Theme.success : Theme.accent, size: 44)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(pro.isPro ? "Pro actif" : "Accès gratuit").font(.headline)
                            Text(pro.isPro ? "Achat unique, sans abonnement." : "Un véhicule actif, carnet manuel illimité.")
                                .font(.subheadline).foregroundStyle(Theme.textSecondary)
                        }
                    }
                    .accessibilityElement(children: .combine)
                    if !pro.isPro {
                        Button(String(localized: "Découvrir l’offre Pro")) { showPaywall = true }
                    }
                    Button {
                        Task { await restorePurchases() }
                    } label: {
                        HStack {
                            Text("Restaurer mes achats")
                            Spacer()
                            if pro.isWorking { ProgressView() }
                        }
                    }
                    .disabled(pro.isWorking)
                    if let restoreMessage {
                        Text(restoreMessage).font(.footnote).foregroundStyle(Theme.textSecondary)
                    }
                } header: {
                    Text("Offre Pro")
                } footer: {
                    Text("« Restaurer mes achats » récupère l’achat Pro lié à votre compte Apple. Pour récupérer vos données, utilisez « Restaurer une sauvegarde » plus bas.")
                }

                Section {
                    Picker(String(localized: "Devise par défaut"), selection: $settings.defaultCurrency) {
                        ForEach(currencyOptions, id: \.self) { Text(currencyLabel($0)).tag($0) }
                    }
                    Picker(String(localized: "Carburant"), selection: $settings.fuelUnits) {
                        Text("Litres · L/100 km").tag(FuelUnits.metric)
                        Text("Gallons US · mpg").tag(FuelUnits.us)
                        Text("Litres · mpg (Royaume-Uni)").tag(FuelUnits.uk)
                    }
                    if !pro.isPro, vehicles.count > 1 {
                        Picker(String(localized: "Véhicule actif"), selection: Binding(
                            get: { environment.activeVehicleUIDs(vehicles).first ?? vehicles[0].uid },
                            set: { settings.freeActiveVehicleUID = $0 })
                        ) {
                            ForEach(vehicles, id: \.uid) { Text($0.name).tag($0.uid) }
                        }
                    }
                } header: {
                    Text("Préférences")
                } footer: {
                    Text("La devise par défaut est proposée dans les nouveaux formulaires. Chaque montant garde sa propre devise. La langue et l’apparence suivent les réglages de l’iPhone.")
                }

                Section {
                    LabeledContent(String(localized: "Notifications")) {
                        Text(permissionLabel).foregroundStyle(permission == .denied ? Theme.warning : Theme.textSecondary)
                    }
                    if permission == .denied {
                        Button(String(localized: "Ouvrir les réglages de l’iPhone")) {
                            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                        }
                    }
                } header: {
                    Text("Rappels")
                } footer: {
                    Text("Les notifications ne concernent que les rappels datés. Refusées, vos rappels restent visibles dans l’app.")
                }

                Section {
                    Button { confirmExport = true } label: {
                        Label(String(localized: "Créer une sauvegarde"), systemImage: "tray.and.arrow.up.fill")
                    }
                    Button { showImporter = true } label: {
                        Label(String(localized: "Restaurer une sauvegarde"), systemImage: "tray.and.arrow.down.fill")
                    }
                } header: {
                    Text("Sauvegarde")
                } footer: {
                    Text("La sauvegarde est un fichier unique qui contient tout votre carnet et ses pièces jointes. Elle est gratuite. Restaurer une sauvegarde remplace le carnet présent sur cet iPhone.")
                }

                Section {
                    NavigationLink {
                        PrivacyView()
                    } label: {
                        Label(String(localized: "Confidentialité"), systemImage: "hand.raised.fill")
                    }
                    Button {
                        if let url = URL(string: "mailto:\(AppLinks.supportEmail)") { openURL(url) }
                    } label: {
                        Label(String(localized: "Contacter l’assistance"), systemImage: "envelope.fill")
                    }
                    if let page = AppLinks.supportPage {
                        Link(destination: page) { Label(String(localized: "Aide en ligne"), systemImage: "questionmark.circle.fill") }
                    }
                    LabeledContent(String(localized: "Version"), value: BackupService.appVersion())
                } header: {
                    Text("Assistance")
                }

                Section {
                    Button(String(localized: "Supprimer le carnet"), role: .destructive) { confirmErase = true }
                } footer: {
                    Text("Supprime tous les véhicules, entretiens, dépenses, rappels, documents et pièces jointes de cet iPhone. Votre achat Pro n’est pas concerné.")
                }
            }
            .screenBackground()
            .navigationTitle(String(localized: "Réglages"))
            .task { permission = await environment.scheduler.client.permission() }
            .sheet(isPresented: $showPaywall) { PaywallView(feature: nil) }
            .sheet(item: $exported, onDismiss: {}) { file in
                ShareSheet(items: [file.url]) { BackupService.discardTemporary(file.url) }
            }
            .sheet(item: $pendingRestore) { pending in
                RestoreConfirmationView(archive: pending.archive) { confirmed in
                    pendingRestore = nil
                    if confirmed { restore(pending.archive) } else { BackupService.discardTemporary(pending.archive.url) }
                }
            }
            .fileImporter(isPresented: $showImporter, allowedContentTypes: [.carnetBackup, .data]) { result in
                guard case .success(let url) = result else { return }
                do {
                    pendingRestore = PendingRestore(archive: try BackupService.inspect(pickedURL: url))
                } catch {
                    alertMessage = BackupService.message(for: error)
                }
            }
            .alert(String(localized: "Créer une sauvegarde ?"), isPresented: $confirmExport) {
                Button(String(localized: "Créer et partager")) { export() }
                Button(String(localized: "Annuler"), role: .cancel) {}
            } message: {
                Text("Le fichier contient des données privées : immatriculations, numéros de série, factures et documents. Rangez-le dans un endroit sûr et ne le partagez qu’avec des personnes de confiance.")
            }
            .alert(String(localized: "Garago"), isPresented: Binding(get: { alertMessage != nil }, set: { if !$0 { alertMessage = nil } })) {
                Button(String(localized: "OK"), role: .cancel) {}
            } message: {
                Text(alertMessage ?? "")
            }
            .confirmationDialog(String(localized: "Supprimer le carnet ?"), isPresented: $confirmErase, titleVisibility: .visible) {
                Button(String(localized: "Continuer"), role: .destructive) { confirmEraseFinal = true }
                Button(String(localized: "Annuler"), role: .cancel) {}
            } message: {
                Text("Pensez à créer une sauvegarde avant : cette action est définitive.")
            }
            .alert(String(localized: "Tout supprimer définitivement ?"), isPresented: $confirmEraseFinal) {
                Button(String(localized: "Supprimer le carnet"), role: .destructive) { erase() }
                Button(String(localized: "Annuler"), role: .cancel) {}
            } message: {
                Text("\(vehicles.count) véhicules et tout leur historique seront supprimés de cet iPhone.")
            }
        }
    }

    private var currencyOptions: [String] {
        var list: [String] = Currency.common + CurrencyMenu.extended
        if !list.contains(settings.defaultCurrency) { list.insert(settings.defaultCurrency, at: 0) }
        return list
    }

    private func currencyLabel(_ code: String) -> String {
        let name: String = Locale.current.localizedString(forCurrencyCode: code) ?? code
        return "\(code) · \(name.capitalizedFirst)"
    }

    private var permissionLabel: String {
        switch permission {
        case .granted: return String(localized: "Autorisées")
        case .denied: return String(localized: "Refusées")
        case .notDetermined: return String(localized: "Demandées au premier rappel daté")
        }
    }

    private func restorePurchases() async {
        restoreMessage = nil
        switch await pro.restore() {
        case .restored: restoreMessage = String(localized: "Achat Pro restauré.")
        case .nothingToRestore: restoreMessage = String(localized: "Aucun achat à restaurer pour ce compte Apple.")
        case .failed: restoreMessage = String(localized: "La restauration n’a pas abouti. Vérifiez votre connexion, puis réessayez.")
        }
    }

    private func export() {
        do {
            exported = ExportedFile(url: try BackupService.export(environment))
        } catch {
            alertMessage = String(localized: "La sauvegarde n’a pas pu être créée. Vérifiez l’espace libre de l’iPhone, puis réessayez.")
        }
    }

    private func restore(_ archive: BackupArchive) {
        do {
            try BackupService.restore(archive, into: environment)
            BackupService.discardTemporary(archive.url)
            toasts.show(String(localized: "Sauvegarde restaurée"), symbol: "tray.and.arrow.down.fill")
        } catch {
            BackupService.discardTemporary(archive.url)
            alertMessage = BackupService.message(for: error)
        }
    }

    private func erase() {
        do {
            try environment.eraseLogbook()
            toasts.show(String(localized: "Carnet supprimé"), symbol: "trash.fill")
        } catch {
            alertMessage = String(localized: "Le carnet n’a pas pu être supprimé. Rien n’a été modifié.")
        }
    }
}

/// Présente le contenu d'une sauvegarde avant de remplacer le carnet local.
struct RestoreConfirmationView: View {
    let archive: BackupArchive
    var onDecision: (Bool) -> Void

    private var rows: [(String, Int)] {
        let counts: [String: Int] = archive.manifest.counts
        return [
            (String(localized: "Véhicules"), counts["vehicles"] ?? 0),
            (String(localized: "Entretiens"), counts["services"] ?? 0),
            (String(localized: "Relevés"), counts["readings"] ?? 0),
            (String(localized: "Dépenses"), counts["expenses"] ?? 0),
            (String(localized: "Pleins"), counts["fuels"] ?? 0),
            (String(localized: "Recharges"), counts["charges"] ?? 0),
            (String(localized: "Rappels"), counts["reminders"] ?? 0),
            (String(localized: "Documents"), counts["documents"] ?? 0),
            (String(localized: "Inspections"), counts["inspections"] ?? 0),
            (String(localized: "Pièces jointes"), counts["attachments"] ?? 0),
        ]
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    LabeledContent(String(localized: "Créée le"), value: Fmt.day(archive.manifest.createdAt))
                    LabeledContent(String(localized: "Version de l’app"), value: archive.manifest.appVersion)
                } header: {
                    Text("Sauvegarde")
                }
                Section(String(localized: "Contenu")) {
                    ForEach(rows, id: \.0) { row in
                        LabeledContent(row.0) { Text("\(row.1)").numeric() }
                    }
                }
                Section {
                    InfoBanner(
                        symbol: "exclamationmark.triangle.fill",
                        text: String(localized: "Restaurer remplace entièrement le carnet présent sur cet iPhone par le contenu de cette sauvegarde. Si la restauration échoue, votre carnet actuel est conservé."),
                        tint: Theme.warning)
                    Button(String(localized: "Remplacer mon carnet par cette sauvegarde"), role: .destructive) { onDecision(true) }
                }
            }
            .screenBackground()
            .navigationTitle(String(localized: "Restaurer une sauvegarde"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(String(localized: "Annuler")) { onDecision(false) } }
            }
        }
        .interactiveDismissDisabled()
    }
}

/// Feuille de partage native ; le fichier temporaire est supprimé une fois la feuille fermée.
struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    var onComplete: () -> Void

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: items, applicationActivities: nil)
        controller.completionWithItemsHandler = { _, _, _, _ in onComplete() }
        return controller
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

/// Résumé de confidentialité, lisible hors ligne.
struct PrivacyView: View {
    var body: some View {
        List {
            Section {
                point("iphone", String(localized: "Vos données restent sur votre iPhone"), String(localized: "Pas de compte, pas de serveur : véhicules, factures, documents et rappels sont enregistrés uniquement dans l’app."))
                point("eye.slash.fill", String(localized: "Aucun suivi, aucune publicité"), String(localized: "L’app ne contient ni publicité, ni outil de mesure d’audience, ni suivi publicitaire."))
                point("text.viewfinder", String(localized: "Lecture des factures sur l’appareil"), String(localized: "Le scan utilise la reconnaissance de texte d’iOS, sans connexion. Aucun document n’est envoyé à un service en ligne."))
                point("tray.and.arrow.up.fill", String(localized: "Vous décidez de ce qui sort de l’app"), String(localized: "Une sauvegarde, un PDF ou un fichier CSV ne quittent l’app que lorsque vous choisissez de les partager."))
                point("creditcard.fill", String(localized: "Achat géré par Apple"), String(localized: "L’achat Pro passe par l’App Store. L’app ne voit ni votre carte ni vos coordonnées."))
            }
            if let url = AppLinks.privacyPolicy {
                Section {
                    Link(destination: url) { Label(String(localized: "Politique de confidentialité complète"), systemImage: "safari.fill") }
                }
            }
        }
        .screenBackground()
        .navigationTitle(String(localized: "Confidentialité"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func point(_ symbol: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: Theme.Space.m) {
            CategoryIcon(symbol: symbol)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body.weight(.semibold))
                Text(detail).font(.subheadline).foregroundStyle(Theme.textSecondary)
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}
