import Foundation
import Observation
import SolomonCore

// MARK: - CategoryLimitsStore
//
// Persistă limitele de cheltuieli per categorie în UserDefaults.
// UserDefaults key: ["food_grocery": 1200, "food_delivery": 400, ...]
//
// La 80% din limită → TodayViewModel setează hasUnreadAlert = true.
// La 100% → alertă explicită.

@Observable @MainActor
final class CategoryLimitsStore {

    // MARK: - Shared

    static let shared = CategoryLimitsStore()
    private init() { load() }

    // MARK: - State

    /// Limitele active: categorie → RON/lună
    var limits: [TransactionCategory: Int] = [:]

    // MARK: - UserDefaults

    private static let key = "ro.solomon.categoryLimits.v1"

    func limit(for category: TransactionCategory) -> Int? {
        let v = limits[category]
        return (v ?? 0) > 0 ? v : nil
    }

    func set(limit: Int, for category: TransactionCategory) {
        if limit <= 0 {
            limits.removeValue(forKey: category)
        } else {
            limits[category] = limit
        }
        save()
    }

    func remove(for category: TransactionCategory) {
        limits.removeValue(forKey: category)
        save()
    }

    // MARK: - Persistence

    private func save() {
        let dict = Dictionary(uniqueKeysWithValues: limits.map { ($0.key.rawValue, $0.value) })
        UserDefaults.standard.set(dict, forKey: Self.key)
    }

    private func load() {
        guard let dict = UserDefaults.standard.dictionary(forKey: Self.key) as? [String: Int] else { return }
        var result: [TransactionCategory: Int] = [:]
        for (key, value) in dict {
            if let cat = TransactionCategory(rawValue: key), value > 0 {
                result[cat] = value
            }
        }
        limits = result
    }
}

// MARK: - CategoryLimitWarning

struct CategoryLimitWarning: Identifiable {
    let id = UUID()
    let category: TransactionCategory
    let spentRON: Int
    let limitRON: Int
    var spentPercent: Int { limitRON > 0 ? min(200, Int(Double(spentRON) / Double(limitRON) * 100)) : 0 }
    var isExceeded: Bool { spentRON >= limitRON }
    var isNear: Bool { spentPercent >= 80 }
}
