import Foundation

/// Fonctions réservées à l'offre Pro.
public enum ProFeature: String, CaseIterable, Sendable {
    case multipleVehicles
    case scan
    case charts
    case resaleDossier
    case garageSearch
    case inspectionExport
    case inspectionCompare
    case inspectionConvert
    case budget
    case csvExport
    case forecast
}

/// Règles d'accès gratuit / Pro. Aucune donnée n'est jamais supprimée par ces règles.
public enum AccessPolicy {
    public static let freeActiveVehicles = 1

    /// Identifiants des véhicules actifs (modifiables). Sans Pro, un seul véhicule est
    /// actif : celui choisi par l'utilisateur, sinon le plus ancien. Les autres restent
    /// consultables et sauvegardables.
    public static func activeVehicles(all: [UUID], chosenFree: UUID?, isPro: Bool) -> Set<UUID> {
        if isPro { return Set(all) }
        if let chosenFree, all.contains(chosenFree) { return [chosenFree] }
        return all.first.map { [$0] } ?? []
    }

    /// Peut-on créer un véhicule supplémentaire ?
    public static func canAddVehicle(existingCount: Int, isPro: Bool) -> Bool {
        isPro || existingCount < freeActiveVehicles
    }

    /// Sans Pro et avec plusieurs véhicules (après un remboursement par exemple),
    /// l'utilisateur doit choisir son véhicule actif.
    public static func mustChooseActiveVehicle(all: [UUID], chosenFree: UUID?, isPro: Bool) -> Bool {
        guard !isPro, all.count > freeActiveVehicles else { return false }
        guard let chosenFree else { return true }
        return !all.contains(chosenFree)
    }
}

public enum TextSearch {
    /// Forme de comparaison : sans accents, sans casse.
    public static func fold(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive], locale: Locale(identifier: "fr_FR"))
    }

    /// Vrai si chaque mot de la recherche apparaît dans au moins un des champs.
    public static func matches(query: String, fields: [String?]) -> Bool {
        let words: [String] = fold(query).split(whereSeparator: \.isWhitespace).map(String.init)
        guard !words.isEmpty else { return true }
        let haystack: String = fold(fields.compactMap { $0 }.joined(separator: "\n"))
        return words.allSatisfy { haystack.contains($0) }
    }
}
