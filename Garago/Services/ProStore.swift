import Foundation
import Observation
import StoreKit

/// Identifiants d'achat, centralisés. Identifiant provisoire : à reprendre tel quel
/// dans App Store Connect, ou à remplacer ici si un autre identifiant est enregistré.
enum ProIdentifiers {
    static let lifetime = "com.manaprocess.garago.pro.lifetime"
}

enum PurchaseOutcome: Equatable {
    case success
    case cancelled
    /// En attente d'approbation (« Demander l'autorisation », validation bancaire…).
    case pending
    case unavailable
    case failed
}

enum RestoreOutcome: Equatable {
    case restored
    case nothingToRestore
    case failed
}

/// Achat unique « Pro » avec StoreKit 2. Les droits sont lus depuis
/// `Transaction.currentEntitlements` et suivis par `Transaction.updates`.
@MainActor
@Observable
final class ProStore {
    enum ProductState: Equatable {
        case loading
        case loaded
        case unavailable
    }

    private(set) var isPro: Bool
    private(set) var productState: ProductState = .loading
    private(set) var displayPrice: String?
    private(set) var isWorking = false
    /// Vrai une fois les droits lus auprès de StoreKit pendant cette session.
    private(set) var entitlementsChecked = false

    @ObservationIgnored private var product: Product?
    @ObservationIgnored private var updatesTask: Task<Void, Never>?
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let simulated: Bool?
    /// Synchronisation avec l'App Store, remplaçable dans les tests (elle demande la connexion au compte Apple).
    @ObservationIgnored var synchronize: () async throws -> Void = { try await AppStore.sync() }
    /// Appelé quand le droit Pro change (achat, restauration, remboursement).
    @ObservationIgnored var onEntitlementChange: ((Bool) -> Void)?

    private static let cacheKey = "pro.dernierDroitConnu"

    /// - Parameter simulated: droit forcé, réservé aux tests et aux captures (builds de débogage).
    init(defaults: UserDefaults = .standard, simulated: Bool? = nil) {
        self.defaults = defaults
        self.simulated = simulated
        // Dernier droit connu : évite un écran verrouillé pendant la lecture des droits au lancement.
        self.isPro = simulated ?? defaults.bool(forKey: Self.cacheKey)
    }

    func start() {
        guard simulated == nil else {
            entitlementsChecked = true
            productState = .unavailable
            return
        }
        guard updatesTask == nil else { return }
        updatesTask = Task { [weak self] in
            for await update in Transaction.updates {
                await self?.handle(update)
            }
        }
        Task {
            await refreshEntitlements()
            await loadProduct()
        }
    }

    /// Charge le produit et son prix localisé. Un échec ici ne touche jamais au droit Pro.
    func loadProduct() async {
        guard simulated == nil else { return }
        productState = .loading
        do {
            let products: [Product] = try await Product.products(for: [ProIdentifiers.lifetime])
            if let found = products.first(where: { $0.id == ProIdentifiers.lifetime }) {
                product = found
                displayPrice = found.displayPrice
                productState = .loaded
            } else {
                productState = .unavailable
            }
        } catch {
            productState = .unavailable
        }
    }

    /// Lit les droits en cours. Seule une transaction vérifiée, pour le bon produit et non
    /// révoquée, déverrouille Pro.
    func refreshEntitlements() async {
        guard simulated == nil else { return }
        var entitled = false
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result, Self.grantsPro(transaction) { entitled = true }
        }
        entitlementsChecked = true
        setPro(entitled)
    }

    private static func grantsPro(_ transaction: Transaction) -> Bool {
        transaction.productID == ProIdentifiers.lifetime && transaction.revocationDate == nil
    }

    private func handle(_ result: VerificationResult<Transaction>) async {
        guard case .verified(let transaction) = result else { return }
        guard transaction.productID == ProIdentifiers.lifetime else { return }
        await transaction.finish()
        // Achat approuvé, remboursement ou révocation : on relit l'ensemble des droits.
        await refreshEntitlements()
    }

    private func setPro(_ value: Bool) {
        defaults.set(value, forKey: Self.cacheKey)
        guard value != isPro else { return }
        isPro = value
        onEntitlementChange?(value)
    }

    func purchase() async -> PurchaseOutcome {
        guard simulated == nil else { return .unavailable }
        if product == nil { await loadProduct() }
        guard let product else { return .unavailable }
        isWorking = true
        defer { isWorking = false }
        do {
            switch try await product.purchase() {
            case .success(let verification):
                guard case .verified(let transaction) = verification, Self.grantsPro(transaction) else { return .failed }
                await transaction.finish()
                entitlementsChecked = true
                setPro(true)
                return .success
            case .userCancelled:
                return .cancelled
            case .pending:
                return .pending
            @unknown default:
                return .failed
            }
        } catch {
            return .failed
        }
    }

    /// Restauration à la demande explicite de l'utilisateur : seul endroit où `AppStore.sync()` est appelé.
    func restore() async -> RestoreOutcome {
        guard simulated == nil else { return isPro ? .restored : .nothingToRestore }
        isWorking = true
        defer { isWorking = false }
        do {
            try await synchronize()
        } catch {
            // Annulation de la connexion ou réseau indisponible : le droit actuel est conservé.
            await refreshEntitlements()
            return isPro ? .restored : .failed
        }
        await refreshEntitlements()
        return isPro ? .restored : .nothingToRestore
    }
}
