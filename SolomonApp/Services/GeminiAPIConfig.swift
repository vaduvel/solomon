import Foundation

// MARK: - GeminiAPIConfig
//
// Gestionează cheile API Gemini cu rotație automată la 429 (quota exhausted).
//
// Ordine chei (toate din proiectul SUNDAY):
//   Primary  — GOOGLE_API_KEY    (cheie nouă, quota proaspătă — text/reasoning)
//   Fallback1 — GEMINI_API_KEY_3 (Live relay + research + imaging)
//   Fallback2 — GEMINI_API_KEY_4 (rezervă)
//
// Rotația se face în GeminiLLMProvider când primim HTTP 429.
// Cheia activă se persistă în UserDefaults pentru sesiunea curentă.

public enum GeminiAPIConfig {

    /// Model REST — gemini-3.5-flash (cel mai nou disponibil în API).
    public static let model: String = "gemini-3.5-flash"

    // MARK: - Key pool (ordine prioritate)

    /// Toate cheile disponibile, în ordinea în care le rotăm.
    static let keyPool: [String] = [
        "AIzaSyDNykpUW4FdTqt4-CJmZJFJVZfrB3GFURw",  // PRIMARY  — quota proaspătă
        "AIzaSyCf99OH_H-81pM8GuLU4O6YUGd17TrtOXY",  // FALLBACK1 — research / imaging
        "AIzaSyB9cxFSc3QC3S_XAM6kS3py4emEZs30cII",  // FALLBACK2 — rezervă
    ]

    private static let activeKeyIndexUD = "GEMINI_ACTIVE_KEY_INDEX"

    // MARK: - Active key

    /// Index-ul cheii active (0-2). Resetat la 0 la reinstalare.
    static var activeKeyIndex: Int {
        get { UserDefaults.standard.integer(forKey: activeKeyIndexUD) }
        set { UserDefaults.standard.set(max(0, min(newValue, keyPool.count - 1)), forKey: activeKeyIndexUD) }
    }

    /// Cheia activă curentă.
    static var apiKey: String? {
        // UserDefaults override manual (debug / setări)
        if let ud = UserDefaults.standard.string(forKey: "GEMINI_API_KEY"),
           !ud.isEmpty, ud.hasPrefix("AIza") {
            return ud
        }
        // Cheia din pool la index-ul activ
        let idx = activeKeyIndex
        guard idx < keyPool.count else { return nil }
        return keyPool[idx]
    }

    /// Trece la următoarea cheie din pool când primim 429.
    /// Returnează true dacă există o cheie de fallback, false dacă am epuizat pool-ul.
    @discardableResult
    static func rotateToNextKey() -> Bool {
        let next = activeKeyIndex + 1
        guard next < keyPool.count else { return false }
        activeKeyIndex = next
        return true
    }

    /// Resetează la cheia primară (apelat la pornirea app-ului dacă e o zi nouă).
    static func resetToprimaryIfNewDay() {
        let lastReset = UserDefaults.standard.object(forKey: "GEMINI_KEY_RESET_DATE") as? Date ?? .distantPast
        let daysSince = Calendar.current.dateComponents([.day], from: lastReset, to: Date()).day ?? 999
        if daysSince >= 1 {
            activeKeyIndex = 0
            UserDefaults.standard.set(Date(), forKey: "GEMINI_KEY_RESET_DATE")
        }
    }

    /// True dacă providerul Gemini poate fi folosit.
    static var isConfigured: Bool { apiKey != nil }
}
