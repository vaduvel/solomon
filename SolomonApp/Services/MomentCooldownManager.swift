import Foundation
import SolomonCore

// MARK: - MomentCooldownManager
//
// Previne afișarea repetitivă a aceluiași tip de moment la fiecare deschidere de app.
// Cooldown-urile per tip sunt stocate în UserDefaults ca Date-uri (ultimul afișaj).
//
// Durate:
//   spiralAlert         — fără cooldown (mereu critic, se arată la fiecare detectare)
//   canIAfford          — fără cooldown (reactiv, declanșat explicit)
//   upcomingObligation  — 12h
//   payday              — 24h
//   patternAlert        — 72h
//   subscriptionAudit   — 7 zile
//   weeklySummary       — 7 zile
//   wowMoment           — arătat o singură dată (one-shot)

@MainActor
final class MomentCooldownManager {

    // MARK: - Shared instance

    static let shared = MomentCooldownManager()
    private init() {}

    // MARK: - UserDefaults keys

    private static let keyPrefix   = "ro.solomon.momentCooldown.v1."
    private static let wowShownKey = "ro.solomon.wowMoment.hasShown.v1"

    // MARK: - Cooldown durations (seconds); 0 = no cooldown, -1 = one-shot

    private static let cooldowns: [MomentType: TimeInterval] = [
        .spiralAlert:        0,                  // always critical — no cooldown
        .canIAfford:         0,                  // reactive — no cooldown
        .upcomingObligation: 12 * 3600,          // 12 ore
        .payday:             24 * 3600,          // 24 ore
        .patternAlert:       72 * 3600,          // 3 zile
        .subscriptionAudit:  7  * 24 * 3600,     // 7 zile
        .weeklySummary:      7  * 24 * 3600,     // 7 zile
        .wowMoment:         -1,                  // one-shot: arătat o singură dată
    ]

    // MARK: - API

    /// `true` dacă tipul e pe cooldown și nu ar trebui generat acum.
    func isOnCooldown(_ type: MomentType) -> Bool {
        guard let cooldown = Self.cooldowns[type] else { return false }

        // One-shot: blocat după prima afișare
        if cooldown < 0 {
            return UserDefaults.standard.bool(forKey: Self.wowShownKey)
        }

        // No cooldown
        if cooldown == 0 { return false }

        // Normal cooldown: compară cu ultima dată înregistrată
        guard let lastShown = lastShownDate(for: type) else { return false }
        return Date().timeIntervalSince(lastShown) < cooldown
    }

    /// Marchează tipul ca afișat acum — pornește cooldown-ul.
    func record(_ type: MomentType) {
        if type == .wowMoment {
            UserDefaults.standard.set(true, forKey: Self.wowShownKey)
        } else {
            UserDefaults.standard.set(Date(), forKey: key(for: type))
        }
    }

    /// Data ultimei afișări (nil dacă nu a fost afișat niciodată).
    func lastShownDate(for type: MomentType) -> Date? {
        UserDefaults.standard.object(forKey: key(for: type)) as? Date
    }

    /// Resetează cooldown-ul pentru un tip (util în teste sau debug).
    func reset(_ type: MomentType) {
        if type == .wowMoment {
            UserDefaults.standard.removeObject(forKey: Self.wowShownKey)
        } else {
            UserDefaults.standard.removeObject(forKey: key(for: type))
        }
    }

    // MARK: - Private

    private func key(for type: MomentType) -> String {
        Self.keyPrefix + type.rawValue
    }
}
