import Foundation

public enum FinanceFormatting {
    /// Server time zone used for display to avoid device-local discrepancies
    public static let serverTimeZone: TimeZone = TimeZone(identifier: "Asia/Tokyo") ?? .current

    // Shared yen NumberFormatter (cached)
    private static let _yenFormatter: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.groupingSeparator = ","
        f.maximumFractionDigits = 0
        return f
    }()

    /// Public accessor to shared yen formatter
    public static var yenCurrency: NumberFormatter { _yenFormatter }

    /// Parse a yen amount string like "¥1,234", "+1,234", or "1234" into Int
    public static func parseYenAmountInt(_ raw: String) -> Int? {
        let s1 = raw
            .replacingOccurrences(of: "¥", with: "")
            .replacingOccurrences(of: ",", with: "")
            .replacingOccurrences(of: "+", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return Int(s1)
    }

    /// Format an ISO8601 string into a display string.
    /// If parsing fails, returns the original string.
    public static func formatISO(_ iso: String, pattern: String = "yyyy/MM/dd HH:mm") -> String {
        let isoFormatter = ISO8601DateFormatter()
        guard let date = isoFormatter.date(from: iso) else { return iso }
        let f = DateFormatter()
        f.dateFormat = pattern
        f.timeZone = serverTimeZone
        return f.string(from: date)
    }
}
