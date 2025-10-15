// Utilities.swift — 共通拡張・Utility群
// DateFormatter.withSeconds拡張と、今後拡張予定の共通機能を集約

import Foundation

extension DateFormatter {
    /// 秒まで表示する共通日付フォーマッタ（例: 2025-08-03 12:34:56）
    public static var withSeconds: DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ja_JP")
        formatter.timeZone = TimeZone.current
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter
    }
}

extension NumberFormatter {
    /// 金額表示用の3桁区切り・小数点最大2桁
    public static var sharedAmountFormatter: NumberFormatter {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.maximumFractionDigits = 2
        return formatter
    }
}
