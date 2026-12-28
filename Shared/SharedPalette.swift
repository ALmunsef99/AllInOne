import SwiftUI

/// ألوان مشتركة بين التطبيق والويدجت
enum SharedPalette {
    static let accent = Color(red: 0.18, green: 0.44, blue: 0.41)

    /// لون السماء حسب وقت اليوم (فجر، نهار، عصر، مغرب، ليل)
    static func sky(for date: Date = Date()) -> [Color] {
        let h = Calendar.current.component(.hour, from: date)
        switch h {
        case 4..<7:   return [Color(red: 0.36, green: 0.42, blue: 0.62), Color(red: 0.93, green: 0.66, blue: 0.55)]
        case 7..<15:  return [Color(red: 0.16, green: 0.50, blue: 0.47), Color(red: 0.36, green: 0.68, blue: 0.62)]
        case 15..<17: return [Color(red: 0.62, green: 0.48, blue: 0.24), Color(red: 0.84, green: 0.66, blue: 0.36)]
        case 17..<19: return [Color(red: 0.58, green: 0.30, blue: 0.36), Color(red: 0.90, green: 0.52, blue: 0.38)]
        default:      return [Color(red: 0.10, green: 0.14, blue: 0.28), Color(red: 0.20, green: 0.27, blue: 0.45)]
        }
    }

    /// ألوان فئات المصاريف بالترتيب: أكل، مواصلات، فواتير، تسوق، أخرى
    static let categories: [Color] = [.orange, .blue, .red, .pink, .gray]
}
