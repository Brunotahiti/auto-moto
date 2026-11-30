import Foundation

/// Export CSV. Format documenté dans `docs/export-csv.md` :
/// UTF-8 avec BOM, séparateur point-virgule, fins de ligne CRLF, dates ISO 8601
/// (AAAA-MM-JJ), nombres avec un point décimal, une colonne devise (code ISO).
public enum CSVWriter {
    public static let separator = ";"
    public static let lineEnding = "\r\n"
    public static let byteOrderMark = "\u{FEFF}"

    public static func escape(_ field: String) -> String {
        let needsQuotes: Bool = field.contains(separator) || field.contains("\"") || field.contains("\n") || field.contains("\r")
        guard needsQuotes else { return field }
        return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    public static func document(header: [String], rows: [[String]]) -> String {
        let lines: [String] = ([header] + rows).map { $0.map(escape).joined(separator: separator) }
        return byteOrderMark + lines.joined(separator: lineEnding) + lineEnding
    }

    public static func data(header: [String], rows: [[String]]) -> Data {
        Data(document(header: header, rows: rows).utf8)
    }

    public static func day(_ date: Date, calendar: Calendar = .current) -> String {
        let parts: DateComponents = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    /// Montant en valeur décimale de la devise, point décimal, sans séparateur de milliers.
    public static func amount(_ money: Money?) -> String {
        guard let money else { return "" }
        return AmountInput.text(minor: money.minor, currency: money.currency, decimalSeparator: ".")
    }

    public static func number(_ value: Double?, decimals: Int = 1) -> String {
        guard let value else { return "" }
        return String(format: "%.\(decimals)f", locale: Locale(identifier: "en_US_POSIX"), value)
    }
}
