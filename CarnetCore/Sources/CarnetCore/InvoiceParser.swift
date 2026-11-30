import Foundation

public enum ParsedMeterUnit: String, Sendable, Equatable {
    case kilometers
    case miles
    case hours
}

/// Champs proposés après lecture d'une facture. Un champ ambigu reste vide ou
/// est marqué « à vérifier » ; rien n'est enregistré sans confirmation.
public struct ParsedInvoice: Equatable, Sendable {
    public var date: Date?
    public var dateNeedsReview = false
    public var vendor: String?
    public var vendorNeedsReview = false
    /// Total payé (TTC si la facture distingue HT et TTC), en unités mineures.
    public var totalMinor: Int?
    public var totalNeedsReview = false
    public var currency: String?
    public var currencyNeedsReview = false
    public var meterValue: Double?
    public var meterUnit: ParsedMeterUnit?
    public var meterNeedsReview = false

    public init() {}

    /// Aucun champ exploitable n'a été trouvé.
    public var isEmpty: Bool {
        date == nil && vendor == nil && totalMinor == nil && currency == nil && meterValue == nil
    }
}

public enum InvoiceParser {
    public static func parse(_ text: String, now: Date = Date(), calendar: Calendar = Calendar(identifier: .gregorian)) -> ParsedInvoice {
        let lines: [String] = text
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        let folded: [String] = lines.map(fold)
        var result = ParsedInvoice()
        guard !lines.isEmpty else { return result }

        let english: Bool = looksEnglish(folded)
        let currencies: (code: String?, ambiguous: Bool, lineCodes: [Int: String]) = detectCurrency(folded)
        let total = detectTotal(folded, lineCurrencies: currencies.lineCodes, documentCurrency: currencies.code)
        result.currency = total?.currency ?? currencies.code
        result.currencyNeedsReview = result.currency == nil || (currencies.ambiguous && total?.currency == nil)
        if let total {
            let code: String = result.currency ?? "EUR"
            result.totalMinor = Currency.minor(from: total.value, code: code)
            result.totalNeedsReview = total.needsReview || result.currency == nil
        }

        let date = detectDate(folded, english: english, monthFirst: english && (result.currency == "USD" || currencies.code == nil && currencies.ambiguous),
                              now: now, calendar: calendar)
        result.date = date?.value
        result.dateNeedsReview = date?.needsReview ?? false

        if let vendor = detectVendor(lines: lines, folded: folded) {
            result.vendor = vendor.value
            result.vendorNeedsReview = vendor.needsReview
        }

        if let meter = detectMeter(folded) {
            result.meterValue = meter.value
            result.meterUnit = meter.unit
            result.meterNeedsReview = meter.needsReview
        }
        return result
    }

    /// Dates proposées pour un document du coffre : date du document et date d'expiration.
    public static func documentDates(_ text: String, now: Date = Date(), calendar: Calendar = Calendar(identifier: .gregorian))
        -> (issued: Date?, issuedNeedsReview: Bool, expiry: Date?, expiryNeedsReview: Bool) {
        let folded: [String] = text.components(separatedBy: .newlines)
            .map { fold($0.trimmingCharacters(in: .whitespaces)) }.filter { !$0.isEmpty }
        let english: Bool = looksEnglish(folded)
        let issued = detectDate(folded, english: english, monthFirst: false, now: now, calendar: calendar)
        let expiry = detectDate(folded, english: english, monthFirst: false, now: now, calendar: calendar, expiry: true)
        let issuedValue: Date? = issued?.value == expiry?.value ? nil : issued?.value
        return (issuedValue, issued?.needsReview ?? false, expiry?.value, expiry?.needsReview ?? false)
    }

    // MARK: - Outils

    static func fold(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive], locale: Locale(identifier: "fr_FR"))
            .replacingOccurrences(of: "\u{00A0}", with: " ")
            .replacingOccurrences(of: "\u{202F}", with: " ")
            .replacingOccurrences(of: "’", with: "'")
    }

    private static func regex(_ pattern: String) -> NSRegularExpression {
        // Les motifs sont des constantes du code : une erreur ici est une faute de programmation.
        // swiftlint:disable:next force_try
        try! NSRegularExpression(pattern: pattern, options: [])
    }

    private static func matches(_ expression: NSRegularExpression, _ text: String) -> [[String]] {
        let range = NSRange(text.startIndex..., in: text)
        return expression.matches(in: text, range: range).map { match in
            (0..<match.numberOfRanges).map { index in
                Range(match.range(at: index), in: text).map { String(text[$0]) } ?? ""
            }
        }
    }

    private static func contains(_ text: String, _ words: [String]) -> Bool {
        words.contains { text.contains($0) }
    }

    private static func looksEnglish(_ lines: [String]) -> Bool {
        let all: String = lines.joined(separator: "\n")
        let en: Int = ["invoice", "amount due", "subtotal", "sub-total", "balance", "mileage", "odometer", "receipt", "sales tax", "thank you"]
            .filter { all.contains($0) }.count
        let fr: Int = ["facture", "montant", "net a payer", "ttc", "tva", "kilometrage", "merci", "recu", "hors taxe", "date d'"]
            .filter { all.contains($0) }.count
        return en > fr
    }

    // MARK: - Devise

    private static let currencyMarkers: [(pattern: String, code: String)] = [
        (#"\bxpf\b|f\.?\s?cfp\b|\bfcfp\b|\bcfp\b|francs? pacifique"#, "XPF"),
        (#"€|\beur\b|\beuros?\b"#, "EUR"),
        (#"\busd\b|us\s?\$|\$\s?us\b|us dollars?"#, "USD"),
        (#"\baud\b|a\$"#, "AUD"),
        (#"\bnzd\b|nz\$"#, "NZD"),
        (#"\bcad\b|ca\$|c\$"#, "CAD"),
        (#"\bchf\b"#, "CHF"),
        (#"£|\bgbp\b"#, "GBP"),
    ]

    /// Devise du document. Un « $ » seul ne suffit pas : plusieurs pays l'utilisent.
    private static func detectCurrency(_ lines: [String]) -> (code: String?, ambiguous: Bool, lineCodes: [Int: String]) {
        var counts: [String: Int] = [:]
        var lineCodes: [Int: String] = [:]
        var loneDollar = false
        for (index, line) in lines.enumerated() {
            var found: [String] = []
            for marker in currencyMarkers where !matches(regex(marker.pattern), line).isEmpty {
                found.append(marker.code)
            }
            if found.isEmpty, line.contains("$") { loneDollar = true }
            for code in found { counts[code, default: 0] += 1 }
            if found.count == 1 { lineCodes[index] = found[0] }
        }
        if counts.count == 1, let code = counts.keys.first { return (code, false, lineCodes) }
        if counts.isEmpty { return (nil, loneDollar, lineCodes) }
        return (nil, true, lineCodes)
    }

    // MARK: - Montants

    private static let amountExpression: NSRegularExpression = regex(
        #"(?<![\d.,])(?:(\d{1,3}(?:[ ']\d{3})+(?:[.,]\d{1,2})?)|(\d{1,3}(?:\.\d{3})+(?:,\d{1,2})?)|(\d{1,3}(?:,\d{3})+(?:\.\d{1,2})?)|(\d+(?:[.,]\d{1,2})?))(?![\d])"#)

    struct AmountCandidate: Equatable {
        var value: Decimal
        var ambiguous: Bool
    }

    /// Nombres lus sur une ligne, dans l'ordre. `zeroDecimals` vaut vrai pour une
    /// devise sans décimales (XPF), où « 12.500 » ne peut être que douze mille cinq cents.
    static func amounts(in line: String, zeroDecimals: Bool?) -> [AmountCandidate] {
        matches(amountExpression, line).compactMap { groups in
            let spaced: String = groups[1], dotted: String = groups[2], commaed: String = groups[3], plain: String = groups[4]
            var normalized: String
            var ambiguous = false
            if !spaced.isEmpty {
                normalized = spaced.replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "'", with: "")
                    .replacingOccurrences(of: ",", with: ".")
            } else if !dotted.isEmpty {
                let single: Bool = dotted.filter { $0 == "." }.count == 1 && !dotted.contains(",")
                if single, zeroDecimals == false || zeroDecimals == nil {
                    // « 1.234 » : mille deux cent trente-quatre ou un virgule deux cent trente-quatre ?
                    ambiguous = true
                }
                normalized = dotted.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".")
            } else if !commaed.isEmpty {
                let single: Bool = commaed.filter { $0 == "," }.count == 1 && !commaed.contains(".")
                if single, zeroDecimals == false || zeroDecimals == nil { ambiguous = true }
                normalized = commaed.replacingOccurrences(of: ",", with: "")
            } else {
                normalized = plain.replacingOccurrences(of: ",", with: ".")
            }
            if zeroDecimals == true, let dot = normalized.firstIndex(of: "."), normalized[normalized.index(after: dot)...].contains(where: { $0 != "0" }) {
                ambiguous = true
            }
            guard let value = Decimal(string: normalized, locale: Locale(identifier: "en_US_POSIX")) else { return nil }
            return AmountCandidate(value: value, ambiguous: ambiguous)
        }
    }

    private static let paidLabels: [String] = [
        "total ttc", "net a payer", "montant ttc", "total a payer", "total paye", "montant paye", "prix ttc",
        "amount due", "total due", "grand total", "balance due", "amount paid", "total paid", "total incl", "total (incl", "ttc",
    ]
    private static let plainLabels: [String] = ["total", "montant", "amount", "a payer"]
    private static let excludedLabels: [String] = [
        "ht", "hors taxe", "subtotal", "sub-total", "sub total", "sous-total", "sous total", "excl", "before tax",
        "tva", "vat", "tax", "taxe", "tss", "remise", "discount", "acompte", "deposit", "rendu", "change",
    ]

    private static func hasWord(_ line: String, _ word: String) -> Bool {
        !matches(regex("(?<![a-z])" + NSRegularExpression.escapedPattern(for: word) + "(?![a-z])"), line).isEmpty
    }

    private static func detectTotal(_ lines: [String], lineCurrencies: [Int: String], documentCurrency: String?)
        -> (value: Decimal, currency: String?, needsReview: Bool)? {
        var best: [(score: Int, value: Decimal, ambiguous: Bool, currency: String?)] = []
        for (index, line) in lines.enumerated() {
            let paid: Bool = paidLabels.contains { hasWord(line, $0) }
            let excluded: Bool = excludedLabels.contains { hasWord(line, $0) }
            let plain: Bool = plainLabels.contains { hasWord(line, $0) }
            let score: Int
            if paid { score = 3 } else if plain && !excluded { score = 2 } else { continue }
            let lineCurrency: String? = lineCurrencies[index] ?? lineCurrencies[index + 1]
            let code: String? = lineCurrency ?? documentCurrency
            let zeroDecimals: Bool? = code.map { Currency.minorDigits($0) == 0 }
            // Le montant suit le libellé : on ignore ce qui précède (numéros, pourcentages).
            var candidates: [AmountCandidate] = amounts(in: afterLabel(line), zeroDecimals: zeroDecimals)
            if candidates.isEmpty, index + 1 < lines.count, isAmountOnly(lines[index + 1]) {
                candidates = amounts(in: lines[index + 1], zeroDecimals: zeroDecimals)
            }
            guard let amount = candidates.last else { continue }
            best.append((score, amount.value, amount.ambiguous, lineCurrency))
        }
        guard let top = best.map(\.score).max() else { return nil }
        let finalists = best.filter { $0.score == top }
        // À libellé équivalent, le montant payé est le plus élevé (TTC ≥ HT).
        guard let chosen = finalists.max(by: { $0.value < $1.value }) else { return nil }
        let distinct: Int = Set(finalists.map(\.value)).count
        return (chosen.value, chosen.currency, chosen.ambiguous || top < 3 || distinct > 1)
    }

    private static func afterLabel(_ line: String) -> String {
        var cut: String.Index = line.startIndex
        for label in paidLabels + plainLabels {
            if let range = line.range(of: label), range.upperBound > cut { cut = range.upperBound }
        }
        return String(line[cut...])
    }

    private static func isAmountOnly(_ line: String) -> Bool {
        let stripped: String = line.replacingOccurrences(of: #"[\s\d.,'€$]|xpf|f\.?\s?cfp|fcfp|cfp|eur|usd"#, with: "", options: .regularExpression)
        return stripped.isEmpty && line.contains(where: \.isNumber)
    }

    // MARK: - Date

    private static let monthNames: [(names: [String], month: Int)] = [
        (["janvier", "janv", "january", "jan"], 1), (["fevrier", "fevr", "fev", "february", "feb"], 2),
        (["mars", "march", "mar"], 3), (["avril", "avr", "april", "apr"], 4), (["mai", "may"], 5),
        (["juin", "june", "jun"], 6), (["juillet", "juil", "july", "jul"], 7), (["aout", "august", "aug"], 8),
        (["septembre", "sept", "september", "sep"], 9), (["octobre", "october", "oct"], 10),
        (["novembre", "november", "nov"], 11), (["decembre", "december", "dec"], 12),
    ]

    private static var monthPattern: String {
        monthNames.flatMap(\.names).sorted { $0.count > $1.count }.joined(separator: "|")
    }

    private static func month(named name: String) -> Int? {
        monthNames.first { $0.names.contains(name) }?.month
    }

    private static func detectDate(_ lines: [String], english: Bool, monthFirst: Bool, now: Date, calendar: Calendar,
                                   expiry: Bool = false)
        -> (value: Date, needsReview: Bool)? {
        var utc: Calendar = calendar
        utc.timeZone = calendar.timeZone
        let currentYear: Int = utc.component(.year, from: now)
        var found: [(date: Date, preferred: Bool, penalized: Bool, ambiguous: Bool)] = []
        var expiries: [(date: Date, ambiguous: Bool)] = []
        // Une date d'expiration peut être dans le futur, contrairement à une date de facture.
        let lastYear: Int = expiry ? currentYear + 30 : currentYear + 1

        func add(day: Int, month: Int, year: Int, line: String, ambiguous: Bool) {
            var fullYear: Int = year
            if year < 100 { fullYear = year + 2000 > currentYear + 1 ? year + 1900 : year + 2000 }
            guard (1990...lastYear).contains(fullYear), (1...12).contains(month), (1...31).contains(day) else { return }
            var components = DateComponents()
            components.year = fullYear
            components.month = month
            components.day = day
            components.hour = 12
            guard let date = utc.date(from: components), utc.component(.day, from: date) == day else { return }
            let preferred: Bool = contains(line, ["date", "facture du", "invoice", "le ", "emise", "issued"])
            let penalized: Bool = contains(line, ["echeance", "due date", "due by", "expir", "valid", "livraison", "delivery", "prochain", "next", "naissance"])
            found.append((date, preferred && !penalized, penalized, ambiguous))
            if contains(line, ["expir", "valable jusqu", "valid until", "valid through", "valid to", "echeance", "fin de validite", "fin de garantie", "jusqu'au", "until", "prochain controle", "next inspection"]) {
                expiries.append((date, ambiguous))
            }
        }

        let numeric = regex(#"(?<!\d)(\d{1,2})[/.\-](\d{1,2})[/.\-](\d{4}|\d{2})(?!\d)"#)
        let iso = regex(#"(?<!\d)(\d{4})-(\d{2})-(\d{2})(?!\d)"#)
        let dayMonthName = regex(#"(?<!\d)(\d{1,2})(?:er|st|nd|rd|th)?\s+("# + monthPattern + #")\.?,?\s+(\d{4})"#)
        let monthNameDay = regex(#"(?<![a-z])("# + monthPattern + #")\.?\s+(\d{1,2})(?:st|nd|rd|th)?,?\s+(\d{4})"#)

        for line in lines {
            for groups in matches(iso, line) {
                add(day: Int(groups[3]) ?? 0, month: Int(groups[2]) ?? 0, year: Int(groups[1]) ?? 0, line: line, ambiguous: false)
            }
            let withoutISO: String = line.replacingOccurrences(of: #"\d{4}-\d{2}-\d{2}"#, with: " ", options: .regularExpression)
            for groups in matches(numeric, withoutISO) {
                let first: Int = Int(groups[1]) ?? 0
                let second: Int = Int(groups[2]) ?? 0
                let year: Int = Int(groups[3]) ?? 0
                if first > 12, second <= 12 {
                    add(day: first, month: second, year: year, line: line, ambiguous: false)
                } else if second > 12, first <= 12 {
                    add(day: second, month: first, year: year, line: line, ambiguous: false)
                } else if monthFirst {
                    add(day: second, month: first, year: year, line: line, ambiguous: first != second)
                } else {
                    add(day: first, month: second, year: year, line: line, ambiguous: english && first != second)
                }
            }
            for groups in matches(dayMonthName, line) {
                add(day: Int(groups[1]) ?? 0, month: month(named: groups[2]) ?? 0, year: Int(groups[3]) ?? 0, line: line, ambiguous: false)
            }
            for groups in matches(monthNameDay, line) {
                add(day: Int(groups[2]) ?? 0, month: month(named: groups[1]) ?? 0, year: Int(groups[3]) ?? 0, line: line, ambiguous: false)
            }
        }
        if expiry {
            // La date la plus lointaine des lignes d'expiration : une période « du … au … » finit par elle.
            guard let latest = expiries.max(by: { $0.date < $1.date }) else { return nil }
            return (latest.date, latest.ambiguous || Set(expiries.map(\.date)).count > 1)
        }
        guard !found.isEmpty else { return nil }
        let usable = found.filter { !$0.penalized }
        let pool = usable.isEmpty ? found : usable
        let chosen = pool.first { $0.preferred } ?? pool[0]
        let distinct: Int = Set(pool.map(\.date)).count
        let review: Bool = chosen.ambiguous || usable.isEmpty || (distinct > 1 && !chosen.preferred)
        return (chosen.date, review)
    }

    // MARK: - Prestataire

    private static func detectVendor(lines: [String], folded: [String]) -> (value: String, needsReview: Bool)? {
        let noiseWords: [String] = [
            "facture", "invoice", "devis", "recu", "receipt", "ticket", "date", "client", "customer", "page", "tel", "fax",
            "siret", "siren", "tva", "rcs", "tahiti", "duplicata", "total", "bp",
        ]
        let noiseFragments: [String] = ["www.", "http", "@", "bill to", "bon de"]
        let vowels = Set("aeiouy")
        for index in 0..<min(6, lines.count) {
            let line: String = lines[index]
            let lower: String = folded[index]
            let letters: Int = line.filter(\.isLetter).count
            let digits: Int = line.filter(\.isNumber).count
            // Un vrai nom contient au moins un mot prononçable ; sinon c'est du bruit de lecture.
            let hasWord: Bool = lower.split(whereSeparator: { !$0.isLetter }).contains { word in
                word.count >= 3 && word.contains(where: vowels.contains)
            }
            guard letters >= 4, hasWord, digits <= letters / 2, line.count <= 60,
                  !noiseWords.contains(where: { Self.hasWord(lower, $0) }), !contains(lower, noiseFragments) else { continue }
            return (line, index > 0)
        }
        return nil
    }

    // MARK: - Compteur

    private static func detectMeter(_ lines: [String]) -> (value: Double, unit: ParsedMeterUnit, needsReview: Bool)? {
        let distanceWords: [String] = ["kilometrage", "kilometres", "km compteur", "compteur", "odometer", "mileage", "odo", "releve km", "km:"]
        let hourWords: [String] = ["heures moteur", "engine hours", "horametre", "hour meter", "heures de marche", "running hours", "compteur horaire"]
        let number: String = #"(\d{1,3}(?:[ .,']\d{3})+|\d+)(?:[.,](\d))?"#
        let withUnit = regex(number + #"\s*(kms?|kilometres?|kilometers?|miles?|mi|heures?|hours?|hrs?|h)(?![a-z])"#)
        let bare = regex(#"(?:[:=]|\s)\s*"# + number + #"\s*$"#)

        func value(_ whole: String, _ tenth: String) -> Double? {
            let digits: String = whole.filter(\.isNumber)
            guard let base = Double(digits) else { return nil }
            return base + (Double(tenth) ?? 0) / 10
        }
        func unit(_ text: String) -> ParsedMeterUnit {
            if text.hasPrefix("k") { return .kilometers }
            if text.hasPrefix("m") { return .miles }
            return .hours
        }

        var fallback: (Double, ParsedMeterUnit, Bool)?
        for line in lines {
            let isDistanceLine: Bool = contains(line, distanceWords)
            let isHourLine: Bool = contains(line, hourWords)
            for groups in matches(withUnit, line) {
                guard let number = value(groups[1], groups[2]), number > 0 else { continue }
                let detected: ParsedMeterUnit = unit(groups[3])
                if detected == .hours {
                    // « 14 h 30 » est une heure de la journée, pas un compteur : il faut un libellé.
                    if isHourLine { return (number, .hours, false) }
                    continue
                }
                if isDistanceLine { return (number, detected, false) }
                if fallback == nil, number >= 100 { fallback = (number, detected, true) }
            }
            if isDistanceLine || isHourLine, let groups = matches(bare, line).first,
               let number = value(groups[1], groups[2]), number > 0 {
                // Libellé reconnu mais unité absente : la valeur est proposée, l'unité est à vérifier.
                if fallback == nil || fallback?.2 == true {
                    fallback = (number, isHourLine ? .hours : .kilometers, true)
                }
            }
        }
        return fallback.map { (value: $0.0, unit: $0.1, needsReview: $0.2) }
    }
}

/// Détection des doublons probables avant enregistrement d'un justificatif.
public enum DuplicateReason: Equatable, Sendable {
    /// Le même fichier est déjà joint.
    case sameContent
    /// Même véhicule, même jour, même montant et même devise.
    case sameFacts
}

public struct InvoiceFingerprint: Sendable {
    public var vehicleID: UUID
    public var date: Date
    public var money: Money?
    public var contentHashes: Set<String>

    public init(vehicleID: UUID, date: Date, money: Money?, contentHashes: Set<String>) {
        self.vehicleID = vehicleID
        self.date = date
        self.money = money
        self.contentHashes = contentHashes
    }
}

public enum DuplicateDetector {
    public static func check(_ candidate: InvoiceFingerprint, existing: [InvoiceFingerprint], calendar: Calendar = .current) -> DuplicateReason? {
        if existing.contains(where: { !$0.contentHashes.isDisjoint(with: candidate.contentHashes) }) {
            return .sameContent
        }
        guard let money = candidate.money else { return nil }
        let sameFacts: Bool = existing.contains { other in
            other.vehicleID == candidate.vehicleID && other.money == money && calendar.isDate(other.date, inSameDayAs: candidate.date)
        }
        return sameFacts ? .sameFacts : nil
    }
}
