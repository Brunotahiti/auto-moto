import CarnetCore
import SwiftUI
import UIKit

// MARK: - Confirmation brève

/// Confirmation brève après un enregistrement, avec un retour haptique léger.
@MainActor
@Observable
final class ToastCenter {
    struct Toast: Equatable, Identifiable {
        let id = UUID()
        var text: String
        var symbol: String
    }

    private(set) var current: Toast?
    @ObservationIgnored private var dismissal: Task<Void, Never>?

    func show(_ text: String, symbol: String = "checkmark.circle.fill") {
        current = Toast(text: text, symbol: symbol)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        UIAccessibility.post(notification: .announcement, argument: text)
        dismissal?.cancel()
        dismissal = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.4))
            guard !Task.isCancelled else { return }
            self?.current = nil
        }
    }
}

struct ToastHost: ViewModifier {
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.overlay(alignment: .top) {
            if let toast = toasts.current {
                Label(toast.text, systemImage: toast.symbol)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.text)
                    .padding(.horizontal, Theme.Space.l)
                    .padding(.vertical, Theme.Space.m)
                    .background(Theme.surface, in: Capsule())
                    .overlay(Capsule().strokeBorder(Theme.success.opacity(0.5), lineWidth: 1))
                    .shadow(color: .black.opacity(0.12), radius: 12, y: 4)
                    .labelStyle(ToastLabelStyle())
                    .padding(.top, Theme.Space.s)
                    .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                    .id(toast.id)
                    .accessibilityHidden(true)
            }
        }
        .animation(.easeOut(duration: 0.25), value: toasts.current)
    }
}

private struct ToastLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: Theme.Space.s) {
            configuration.icon.foregroundStyle(Theme.success)
            configuration.title
        }
    }
}

extension View {
    func toastHost() -> some View { modifier(ToastHost()) }
}

// MARK: - États vides

struct EmptyState: View {
    var symbol: String
    /// Illustration affichée à la place du pictogramme, si elle est fournie.
    var illustration: String?
    var title: String
    var message: String
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        VStack(spacing: Theme.Space.m) {
            if let illustration {
                Image(illustration)
                    .resizable()
                    .scaledToFit()
                    .frame(maxHeight: 150)
                    .padding(.bottom, Theme.Space.xs)
                    .accessibilityHidden(true)
            } else {
                Image(systemName: symbol)
                    .font(.system(size: 40, weight: .regular))
                    .foregroundStyle(Theme.accent)
                    .frame(width: 84, height: 84)
                    .background(Theme.accent.opacity(0.12), in: Circle())
                    .accessibilityHidden(true)
            }
            Text(title)
                .font(.title3.weight(.semibold))
                .foregroundStyle(Theme.text)
                .multilineTextAlignment(.center)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(.primary)
                    .padding(.top, Theme.Space.s)
            }
        }
        .padding(Theme.Space.xl)
        .frame(maxWidth: 420)
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Échéances

/// Indicateur d'échéance : une icône et un texte, la couleur ne porte jamais seule l'information.
struct DuePill: View {
    var state: DueState
    var text: String

    var body: some View {
        Label {
            Text(text).font(.footnote.weight(.semibold))
        } icon: {
            Image(systemName: state.symbol)
        }
        .foregroundStyle(state.color)
        .padding(.horizontal, Theme.Space.s + 2)
        .padding(.vertical, 5)
        .background(state.color.opacity(0.14), in: Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(DueText.stateLabel(state)), \(text)")
    }
}

// MARK: - Véhicule

/// Photo du véhicule, ou symbole de son type sur un fond travaillé.
struct VehicleAvatar: View {
    @Environment(AppEnvironment.self) private var environment
    var vehicle: Vehicle
    var size: CGFloat = 52

    var body: some View {
        Group {
            if let file = vehicle.photoFile, let image = environment.files.image(file) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                ZStack {
                    Theme.heroGradient
                    Image(vehicle.kind.illustration)
                        .resizable()
                        .scaledToFit()
                        .padding(size * 0.08)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.28, style: .continuous))
        .accessibilityHidden(true)
    }
}

/// Pastille d'icône de catégorie.
struct CategoryIcon: View {
    var symbol: String
    var tint: Color = Theme.accent
    var size: CGFloat = 36

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.44, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: size, height: size)
            .background(tint.opacity(0.14), in: Circle())
            .accessibilityHidden(true)
    }
}

/// Ligne d'historique : icône, titre, détail, valeur.
struct HistoryRow: View {
    var symbol: String
    var title: String
    var subtitle: String?
    var value: String?
    var caption: String?

    var body: some View {
        HStack(alignment: .center, spacing: Theme.Space.m) {
            CategoryIcon(symbol: symbol)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body.weight(.medium)).foregroundStyle(Theme.text)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle).font(.footnote).foregroundStyle(Theme.textSecondary)
                }
            }
            Spacer(minLength: Theme.Space.s)
            VStack(alignment: .trailing, spacing: 2) {
                if let value {
                    Text(value).font(.body.weight(.semibold)).numeric().foregroundStyle(Theme.text)
                }
                if let caption {
                    Text(caption).font(.caption).numeric().foregroundStyle(Theme.textSecondary)
                }
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}

/// Titre de section dans un défilement de cartes.
struct SectionTitle: View {
    var text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.headline)
            .foregroundStyle(Theme.text)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Ligne « libellé — valeur » dans une carte de synthèse.
struct FactRow: View {
    var symbol: String
    var label: String
    var value: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Space.m) {
            Image(systemName: symbol).foregroundStyle(Theme.accent).frame(width: 24).accessibilityHidden(true)
            Text(label).font(.subheadline).foregroundStyle(Theme.textSecondary)
            Spacer(minLength: Theme.Space.s)
            Text(value).font(.subheadline.weight(.semibold)).numeric().foregroundStyle(Theme.text)
                .multilineTextAlignment(.trailing)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Saisie

/// Champ de montant avec choix de la devise. Un champ vide signifie « montant non renseigné ».
struct AmountField: View {
    var title: String
    @Binding var text: String
    @Binding var currency: String

    var body: some View {
        HStack {
            TextField(title, text: $text)
                .keyboardType(Currency.minorDigits(currency) == 0 ? .numberPad : .decimalPad)
                .numeric()
                .accessibilityLabel(title)
            CurrencyMenu(currency: $currency)
        }
    }
}

struct CurrencyMenu: View {
    @Binding var currency: String

    static let extended: [String] = ["AUD", "NZD", "CAD", "CHF", "GBP", "JPY"]

    var body: some View {
        Menu {
            Picker(String(localized: "Devise"), selection: $currency) {
                ForEach(options, id: \.self) { code in
                    Text(code).tag(code)
                }
            }
        } label: {
            HStack(spacing: 4) {
                Text(currency).font(.subheadline.weight(.semibold)).numeric()
                Image(systemName: "chevron.up.chevron.down").font(.caption2)
            }
            .foregroundStyle(Theme.accent)
            .padding(.horizontal, Theme.Space.s + 2)
            .frame(minHeight: 34)
            .background(Theme.surfaceRaised, in: Capsule())
        }
        .accessibilityLabel(String(localized: "Devise"))
        .accessibilityValue(currency)
    }

    private var options: [String] {
        var list: [String] = Currency.common + Self.extended
        if !list.contains(currency) { list.insert(currency, at: 0) }
        return list
    }
}

/// Champ de compteur : la valeur est saisie dans l'unité d'affichage du véhicule.
struct MeterField: View {
    var kind: MeterKind
    var unit: DistanceUnit
    @Binding var text: String
    var current: Double?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                TextField(kind == .distance ? String(localized: "Distance au compteur") : String(localized: "Heures au compteur"), text: $text)
                    .keyboardType(.decimalPad)
                    .numeric()
                Text(kind == .distance ? Fmt.unitLabel(unit) : "h")
                    .foregroundStyle(Theme.textSecondary)
            }
            if let current {
                Text("Dernier relevé : \(Fmt.meter(current, kind: kind, unit: unit))")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
        }
    }

    /// Valeur normalisée (km ou heures) à partir du texte saisi.
    static func value(_ text: String, kind: MeterKind, unit: DistanceUnit) -> Double? {
        guard let entered = NumberInput.double(text) else { return nil }
        return kind == .distance ? unit.toKilometers(entered) : entered
    }

    static func text(_ stored: Double?, kind: MeterKind, unit: DistanceUnit) -> String {
        guard let stored else { return "" }
        return NumberInput.text(kind == .distance ? unit.fromKilometers(stored) : stored, decimals: 1)
    }
}

/// Mention d'une fonction Pro sur une ligne : un cadenas et le mot « Pro ».
struct ProTag: View {
    var body: some View {
        Label("Pro", systemImage: "lock.fill")
            .font(.caption.weight(.semibold))
            .foregroundStyle(Theme.accent)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Theme.accent.opacity(0.12), in: Capsule())
            .accessibilityLabel(String(localized: "Fonction Pro"))
    }
}

/// Bandeau d'information dans un formulaire ou une carte.
struct InfoBanner: View {
    var symbol: String = "info.circle.fill"
    var text: String
    var tint: Color = Theme.accent

    var body: some View {
        HStack(alignment: .top, spacing: Theme.Space.s) {
            Image(systemName: symbol).foregroundStyle(tint).accessibilityHidden(true)
            Text(text).font(.footnote).foregroundStyle(Theme.text)
            Spacer(minLength: 0)
        }
        .padding(Theme.Space.m)
        .background(tint.opacity(0.10), in: RoundedRectangle(cornerRadius: Theme.Radius.chip, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// Champ de texte avec son libellé toujours visible, même une fois rempli.
struct LabeledField: View {
    var title: String
    @Binding var text: String
    var keyboard: UIKeyboardType = .default
    var capitalization: TextInputAutocapitalization = .sentences

    var body: some View {
        LabeledContent(title) {
            TextField(String(localized: "Facultatif"), text: $text)
                .multilineTextAlignment(.trailing)
                .keyboardType(keyboard)
                .textInputAutocapitalization(capitalization)
                .accessibilityLabel(title)
        }
    }
}
