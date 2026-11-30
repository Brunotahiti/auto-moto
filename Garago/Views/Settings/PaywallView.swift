import CarnetCore
import SwiftUI

/// Écran d'achat : sobre, prix localisé de StoreKit, « Achat unique », restauration, fermeture.
/// Il ne s'ouvre que lorsque l'utilisateur choisit une fonction Pro, jamais au démarrage.
struct PaywallView: View {
    @Environment(ProStore.self) private var pro
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.dismiss) private var dismiss
    var feature: ProFeature?
    @State private var message: String?

    private struct Benefit: Identifiable {
        let id: String
        var symbol: String
        var title: String
        var detail: String
    }

    private var benefits: [Benefit] {
        [
            Benefit(id: "vehicles", symbol: "car.2.fill", title: String(localized: "Tous vos véhicules"),
                    detail: String(localized: "Voiture, moto, bateau, remorque : autant de véhicules actifs que vous voulez.")),
            Benefit(id: "scan", symbol: "doc.viewfinder", title: String(localized: "Scan des factures"),
                    detail: String(localized: "Date, prestataire, total et compteur proposés à partir d’une photo ou d’un PDF, sur l’iPhone.")),
            Benefit(id: "charts", symbol: "chart.bar.xaxis", title: String(localized: "Graphiques et coût d’usage"),
                    detail: String(localized: "Dépenses par mois, par poste et par véhicule, consommation, coût aux 100 km ou à l’heure.")),
            Benefit(id: "dossier", symbol: "doc.richtext.fill", title: String(localized: "Dossier de revente PDF"),
                    detail: String(localized: "Un historique d’entretien propre à remettre à l’acheteur, sans vos informations privées.")),
            Benefit(id: "search", symbol: "magnifyingglass", title: String(localized: "Recherche dans tout le garage"),
                    detail: String(localized: "Retrouvez une référence ou un prestataire sur tous vos véhicules.")),
            Benefit(id: "inspection", symbol: "checklist", title: String(localized: "Achat d’occasion complet"),
                    detail: String(localized: "Comparez vos inspections, exportez-les et convertissez-les en véhicule.")),
            Benefit(id: "budget", symbol: "target", title: String(localized: "Budget, export CSV et prévisions"),
                    detail: String(localized: "Budget annuel, coût de possession, export de vos données et estimation des échéances.")),
        ]
    }

    private var contextLine: String? {
        switch feature {
        case .multipleVehicles: return String(localized: "L’accès gratuit comprend un véhicule actif. Pro en ajoute autant que vous voulez.")
        case .scan: return String(localized: "Le scan des factures et des documents fait partie de Pro.")
        case .charts: return String(localized: "Les graphiques et statistiques font partie de Pro.")
        case .resaleDossier: return String(localized: "Le dossier de revente PDF fait partie de Pro.")
        case .garageSearch: return String(localized: "La recherche sur tout le garage fait partie de Pro.")
        case .inspectionExport, .inspectionCompare, .inspectionConvert:
            return String(localized: "La comparaison, l’export et la conversion des inspections font partie de Pro.")
        case .budget, .csvExport, .forecast: return String(localized: "Le budget, l’export CSV et les prévisions font partie de Pro.")
        case nil: return nil
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.xl) {
                    ZStack {
                        Theme.heroGradient
                        RadialGradient(colors: [.white.opacity(0.26), .clear], center: .top, startRadius: 4, endRadius: 260)
                        Image(Illustration.garage)
                            .resizable()
                            .scaledToFit()
                            .padding(.horizontal, Theme.Space.l)
                            .padding(.vertical, Theme.Space.m)
                            .shadow(color: .black.opacity(0.25), radius: 14, y: 10)
                    }
                    .frame(height: 200)
                    .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                    .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: Theme.Space.s) {
                        Text("Garago Pro").font(.title.weight(.bold)).foregroundStyle(Theme.text)
                        if let contextLine {
                            Text(contextLine).font(.subheadline).foregroundStyle(Theme.textSecondary)
                        }
                    }
                    VStack(alignment: .leading, spacing: Theme.Space.l) {
                        ForEach(benefits) { benefit in
                            HStack(alignment: .top, spacing: Theme.Space.m) {
                                CategoryIcon(symbol: benefit.symbol, size: 40)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(benefit.title).font(.body.weight(.semibold)).foregroundStyle(Theme.text)
                                    Text(benefit.detail).font(.subheadline).foregroundStyle(Theme.textSecondary)
                                }
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                    .card()
                    Text("Le carnet manuel, les rappels, les documents, les listes d’achat d’occasion et la sauvegarde restent gratuits.")
                        .font(.footnote).foregroundStyle(Theme.textSecondary)
                }
                .padding(Theme.Space.l)
            }
            .background(Theme.background.ignoresSafeArea())
            .safeAreaInset(edge: .bottom) { purchaseBar }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "Fermer")) { dismiss() }
                }
            }
        }
    }

    private var purchaseBar: some View {
        VStack(spacing: Theme.Space.s) {
            if pro.isPro {
                Label(String(localized: "Pro est actif sur cet appareil"), systemImage: "checkmark.seal.fill")
                    .font(.headline).foregroundStyle(Theme.success)
                Button(String(localized: "Continuer")) { dismiss() }.buttonStyle(.primary)
            } else {
                switch pro.productState {
                case .loaded:
                    VStack(spacing: 2) {
                        Text(pro.displayPrice ?? "").font(.system(.title2, design: .rounded).weight(.bold)).numeric().foregroundStyle(Theme.text)
                        Text("Achat unique · sans abonnement").font(.subheadline).foregroundStyle(Theme.textSecondary)
                    }
                    .accessibilityElement(children: .combine)
                    Button {
                        Task { await buy() }
                    } label: {
                        if pro.isWorking { ProgressView().tint(.white) } else { Text("Débloquer Pro") }
                    }
                    .buttonStyle(.primary)
                    .disabled(pro.isWorking)
                case .loading:
                    ProgressView(String(localized: "Chargement du prix…")).frame(minHeight: 50)
                case .unavailable:
                    Text("L’achat est indisponible pour le moment. Vérifiez votre connexion, puis réessayez.")
                        .font(.subheadline).foregroundStyle(Theme.textSecondary).multilineTextAlignment(.center)
                    Button(String(localized: "Réessayer")) { Task { await pro.loadProduct() } }.buttonStyle(.secondary)
                }
                if let message {
                    Text(message).font(.footnote).foregroundStyle(Theme.text).multilineTextAlignment(.center)
                }
                Button(String(localized: "Restaurer mes achats")) { Task { await restore() } }
                    .font(.subheadline)
                    .frame(minHeight: 44)
                    .disabled(pro.isWorking)
            }
        }
        .padding(.horizontal, Theme.Space.l)
        .padding(.top, Theme.Space.m)
        .padding(.bottom, Theme.Space.s)
        .frame(maxWidth: .infinity)
        .background(Theme.surface.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { Divider() }
    }

    private func buy() async {
        message = nil
        switch await pro.purchase() {
        case .success:
            toasts.show(String(localized: "Pro est débloqué. Merci !"), symbol: "checkmark.seal.fill")
            dismiss()
        case .cancelled:
            break
        case .pending:
            message = String(localized: "Achat en attente de validation. Pro sera débloqué automatiquement dès qu’il sera approuvé.")
        case .unavailable:
            message = String(localized: "L’achat est indisponible pour le moment.")
        case .failed:
            message = String(localized: "L’achat n’a pas abouti. Vous n’avez pas été débité. Réessayez dans un instant.")
        }
    }

    private func restore() async {
        message = nil
        switch await pro.restore() {
        case .restored:
            toasts.show(String(localized: "Achat restauré"), symbol: "checkmark.seal.fill")
            dismiss()
        case .nothingToRestore:
            message = String(localized: "Aucun achat à restaurer pour ce compte Apple.")
        case .failed:
            message = String(localized: "La restauration n’a pas abouti. Vérifiez votre connexion, puis réessayez.")
        }
    }
}
