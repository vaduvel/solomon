import Foundation
import Observation

// MARK: - TodayContextBridge
//
// Singleton care face legătura unidirecțională TodayViewModel → ChatViewModel.
// Când MomentEngine detectează un moment azi, TodayViewModel îl înregistrează here.
// ChatViewModel citește la buildFinancialContext() și îl include în system prompt.

@Observable @MainActor
final class TodayContextBridge {

    // MARK: - Shared

    static let shared = TodayContextBridge()
    private init() {}

    // MARK: - State

    var detectedToday: DetectedMoment?

    // MARK: - DetectedMoment

    struct DetectedMoment {
        let typeRaw: String
        let title: String
        let detectedAt: Date

        /// Text lizibil pentru LLM despre ce a detectat Solomon azi.
        var humanReadable: String {
            switch typeRaw {
            case "spiral_alert":         return "un semn de spiral financiar"
            case "pattern_alert":        return "un pattern neobișnuit în cheltuieli"
            case "subscription_audit":   return "abonamente nefolosite care pot fi anulate"
            case "upcoming_obligation":  return "o obligație financiară scadentă în curând"
            case "payday":               return "intrarea salariului"
            case "weekly_summary":       return "un rezumat al cheltuielilor săptămânale"
            case "wow_moment":           return "o analiză completă a situației financiare"
            case "can_i_afford":         return "o întrebare despre o achiziție posibilă"
            default:                     return title
            }
        }

        /// True dacă momentul a fost detectat azi (nu din sesiuni anterioare).
        var isFromToday: Bool {
            Calendar.current.isDateInToday(detectedAt)
        }
    }
}
