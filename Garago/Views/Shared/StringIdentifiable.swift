import Foundation

/// Permet d’utiliser un simple nom comme élément de navigation (écrans ouverts pour les captures).
extension String: @retroactive Identifiable {
    public var id: String { self }
}
