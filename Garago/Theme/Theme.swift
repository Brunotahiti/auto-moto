import SwiftUI
import UIKit

/// Identité visuelle : bleu pétrole, surfaces calmes, états toujours doublés d'un texte ou d'une icône.
enum Theme {
    private static func dynamic(light: UInt32, dark: UInt32) -> Color {
        Color(UIColor { traits in
            UIColor(hex: traits.userInterfaceStyle == .dark ? dark : light)
        })
    }

    /// Bleu pétrole pour les textes, icônes et commandes teintées. Éclairci en mode sombre pour le contraste.
    static let accent: Color = dynamic(light: 0x096A70, dark: 0x58C6CE)
    /// Fond des boutons principaux, sous un texte blanc.
    static let accentFill: Color = dynamic(light: 0x096A70, dark: 0x0C7F87)
    static let background: Color = dynamic(light: 0xF5F7F8, dark: 0x101719)
    static let surface: Color = dynamic(light: 0xFFFFFF, dark: 0x192326)
    static let surfaceRaised: Color = dynamic(light: 0xECF1F2, dark: 0x223033)
    static let text: Color = dynamic(light: 0x152326, dark: 0xEAF1F2)
    static let textSecondary: Color = dynamic(light: 0x55686C, dark: 0xA3B6BA)
    static let separator: Color = dynamic(light: 0xDFE6E8, dark: 0x2B3A3D)
    static let success: Color = dynamic(light: 0x1B7F45, dark: 0x5AD08A)
    static let warning: Color = dynamic(light: 0x8F5400, dark: 0xF2B544)
    static let danger: Color = dynamic(light: 0xB3261E, dark: 0xFF8A80)

    /// Dégradé de la carte véhicule.
    static let heroGradient = LinearGradient(
        colors: [Color(UIColor(hex: 0x063F44)), Color(UIColor(hex: 0x096A70)), Color(UIColor(hex: 0x1A8C8F))],
        startPoint: .topLeading, endPoint: .bottomTrailing)

    enum Space {
        static let xs: CGFloat = 4
        static let s: CGFloat = 8
        static let m: CGFloat = 12
        static let l: CGFloat = 16
        static let xl: CGFloat = 24
        static let xxl: CGFloat = 32
    }

    enum Radius {
        static let card: CGFloat = 22
        static let control: CGFloat = 14
        static let chip: CGFloat = 10
    }
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

/// Symbole SF avec repli : certains symboles n'existent que sur les versions récentes d'iOS.
enum Symbol {
    static func resolve(_ candidates: String...) -> String {
        candidates.first { UIImage(systemName: $0) != nil } ?? "questionmark.circle"
    }
}

// MARK: - Surfaces

struct CardModifier: ViewModifier {
    var padding: CGFloat = Theme.Space.l

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                    .strokeBorder(Theme.separator.opacity(0.6), lineWidth: 0.5))
    }
}

extension View {
    /// Surface de carte : fond uni, bord discret, pas de verre (le contraste reste constant).
    func card(padding: CGFloat = Theme.Space.l) -> some View {
        modifier(CardModifier(padding: padding))
    }

    /// Fond d'écran de l'app sous une liste ou un défilement.
    func screenBackground() -> some View {
        scrollContentBackground(.hidden).background(Theme.background.ignoresSafeArea())
    }

    /// Chiffres à chasse fixe, pour les relevés et les montants.
    func numeric() -> some View {
        monospacedDigit()
    }
}

/// Bouton principal : plein, large, texte blanc sur bleu pétrole.
struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 50)
            .padding(.horizontal, Theme.Space.l)
            .background(Theme.accentFill.opacity(isEnabled ? 1 : 0.45), in: RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous))
            .opacity(configuration.isPressed ? 0.85 : 1)
            .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous))
    }
}

/// Bouton secondaire : fond de surface relevée, texte accent.
struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Theme.accent)
            .frame(maxWidth: .infinity, minHeight: 44)
            .padding(.horizontal, Theme.Space.m)
            .background(Theme.surfaceRaised, in: RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous))
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

extension ButtonStyle where Self == PrimaryButtonStyle {
    static var primary: PrimaryButtonStyle { PrimaryButtonStyle() }
}

extension ButtonStyle where Self == SecondaryButtonStyle {
    static var secondary: SecondaryButtonStyle { SecondaryButtonStyle() }
}

/// Couleurs des séries de graphique. Palette validée (daltonisme, contraste) en clair et en
/// sombre ; les teintes d'état (vert, ambre, rouge) n'y figurent pas.
enum ChartPalette {
    private static func dynamic(light: UInt32, dark: UInt32) -> Color {
        Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) })
    }

    static let maintenance: Color = dynamic(light: 0x0B939B, dark: 0x22A3AB)
    static let fuel: Color = dynamic(light: 0xE0601F, dark: 0xE76624)
    static let charging: Color = dynamic(light: 0x6A4CE2, dark: 0x9887EF)
    static let other: Color = dynamic(light: 0xE24D8B, dark: 0xE24D8B)
    /// Teinte unique pour les grandeurs (barres par poste, par véhicule).
    static let magnitude: Color = dynamic(light: 0x0B939B, dark: 0x22A3AB)
    static let grid: Color = dynamic(light: 0xE1E7E9, dark: 0x2F3D40)
}
