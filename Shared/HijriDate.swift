import Foundation

/// تعديل التاريخ الهجري بالأيام حسب رؤية الهلال (يشمل التطبيق والويدجت)
enum HijriDate {
    static var offset: Int { SharedStore.defaults.integer(forKey: SharedStore.Keys.hijriOffset) }

    static func adjusted(_ date: Date) -> Date {
        let days = offset
        guard days != 0 else { return date }
        return Calendar.current.date(byAdding: .day, value: days, to: date) ?? date
    }

    /// العكس: من التاريخ المعدّل إلى الميلادي الفعلي
    static func original(_ date: Date) -> Date {
        Calendar.current.date(byAdding: .day, value: -offset, to: date) ?? date
    }
}
