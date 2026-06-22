import Foundation
import Observation
import SolomonCore
import SolomonStorage
import SolomonAnalytics

// MARK: - SolomonMission
//
// Mini-misiune generată automat din datele financiare ale utilizatorului.
// Legată de obiectivul declarat → context personal, nu generic.
// Durată: 7-14 zile. Progress: tracked în UserDefaults.

public struct SolomonMission: Codable, Identifiable, Sendable {
    public let id: UUID
    public let title: String
    public let description: String
    public let category: TransactionCategory
    public let targetSavingsRON: Int          // cât economisești dacă reușești
    public let durationDays: Int
    public let startDate: Date
    public var linkedGoalName: String?        // obiectivul la care contribuie
    public var isAccepted: Bool
    public var isCompleted: Bool
    public var completedDate: Date?

    public var endDate: Date {
        Calendar.current.date(byAdding: .day, value: durationDays, to: startDate) ?? startDate
    }

    public var daysRemaining: Int {
        max(0, Calendar.current.dateComponents([.day], from: Date(), to: endDate).day ?? 0)
    }

    public var progressFraction: Double {
        let total = Double(durationDays)
        let elapsed = Double(durationDays - daysRemaining)
        return total > 0 ? min(1.0, elapsed / total) : 0
    }
}

// MARK: - MissionEngine

@Observable @MainActor
public final class MissionEngine {

    public static let shared = MissionEngine()

    // MARK: - State

    public private(set) var activeMission: SolomonMission?
    public private(set) var pendingMission: SolomonMission?   // ofertă nouă, neacceptată

    private static let missionKey  = "ro.solomon.mission.active.v1"
    private static let pendingKey  = "ro.solomon.mission.pending.v1"

    private init() {
        loadFromDisk()
        checkExpiry()
    }

    // MARK: - Public API

    /// Generează o misiune nouă din datele de cheltuieli + obiective.
    /// Apelat după un Pattern Alert sau manual.
    public func generateMission(
        patternReport: PatternDetectorReport,
        goals: [Goal]
    ) {
        // Nu propunem misiune nouă dacă există una activă sau una în așteptare
        guard activeMission == nil, pendingMission == nil else { return }

        // Găsim cel mai mare spike de frecvență sau categorie
        let candidate = pickBestCandidate(from: patternReport)
        guard let (category, monthlyRON) = candidate else { return }

        // Economiile potențiale = jumătate din cheltuiala pe 2 săptămâni
        let twoWeekRON = monthlyRON / 2
        let savings = max(50, twoWeekRON / 2)   // cel puțin 50 RON

        // Linkăm la primul obiectiv activ dacă există
        let goalName = goals.first(where: { !$0.isReached })?
            .destination ?? goals.first?.kind.displayNameRO

        let mission = buildMission(
            category: category,
            twoWeekSpend: twoWeekRON,
            savings: savings,
            goalName: goalName
        )

        pendingMission = mission
        saveToDisk()
    }

    /// Userul acceptă misiunea propusă.
    public func acceptMission() {
        guard var m = pendingMission else { return }
        m.isAccepted = true
        activeMission = m
        pendingMission = nil
        saveToDisk()
    }

    /// Userul refuză misiunea propusă.
    public func declineMission() {
        pendingMission = nil
        saveToDisk()
    }

    /// Marchează misiunea curentă ca completată (apelat manual sau automat din LLM tool).
    public func completeMission() {
        guard var m = activeMission else { return }
        m.isCompleted = true
        m.completedDate = Date()
        activeMission = m
        saveToDisk()
    }

    /// Abandonează misiunea activă.
    public func abandonMission() {
        activeMission = nil
        saveToDisk()
    }

    // MARK: - Internals

    private func checkExpiry() {
        // Misiunea expirată e marcată automat
        if let m = activeMission, !m.isCompleted, Date() > m.endDate {
            activeMission = nil
            saveToDisk()
        }
    }

    private func pickBestCandidate(
        from report: PatternDetectorReport
    ) -> (TransactionCategory, Int)? {
        // Prioritate 1: frequency spike semnificativ
        if let spike = report.frequencySpikes.first {
            let monthlyRON = spike.monthlyProjection.amount
            if monthlyRON >= 200 {
                return (spike.category, monthlyRON)
            }
        }
        // Prioritate 2: top categorie cu cel puțin 300 RON/lună
        if let top = report.topCategories.first, top.totalAmount.amount >= 300 {
            return (top.category, top.totalAmount.amount)
        }
        return nil
    }

    private func buildMission(
        category: TransactionCategory,
        twoWeekSpend: Int,
        savings: Int,
        goalName: String?
    ) -> SolomonMission {
        let catName = category.displayNameRO.lowercased()
        let title: String
        let description: String

        switch category {
        case .foodDelivery:
            title = "2 săptămâni fără livrări"
            description = goalName.map {
                "Gătești acasă 14 zile — economisești ~\(savings) RON direct spre \($0)."
            } ?? "Gătești acasă 14 zile și economisești ~\(savings) RON."
        case .foodDining:
            title = "Pauză de restaurant 10 zile"
            description = goalName.map {
                "Evita mesele la restaurant 10 zile — ~\(savings) RON merg spre \($0)."
            } ?? "Evita mesele la restaurant 10 zile și economisești ~\(savings) RON."
        case .entertainment:
            title = "Weekend fără cheltuieli divertisment"
            description = goalName.map {
                "2 weekenduri fără cheltuieli pe distracție — ~\(savings) RON merg spre \($0)."
            } ?? "2 weekenduri fără cheltuieli pe distracție — ~\(savings) RON economisiți."
        case .shoppingOnline:
            title = "Pauză cumpărături online 14 zile"
            description = goalName.map {
                "Nicio comandă online 14 zile — ~\(savings) RON merg spre \($0)."
            } ?? "Nicio comandă online 14 zile — ~\(savings) RON economisiți."
        default:
            title = "Reducere \(catName) 2 săptămâni"
            description = goalName.map {
                "Tai cheltuielile pe \(catName) la jumătate 14 zile — ~\(savings) RON spre \($0)."
            } ?? "Tai cheltuielile pe \(catName) la jumătate 14 zile — ~\(savings) RON economisiți."
        }

        return SolomonMission(
            id: UUID(),
            title: title,
            description: description,
            category: category,
            targetSavingsRON: savings,
            durationDays: 14,
            startDate: Date(),
            linkedGoalName: goalName,
            isAccepted: false,
            isCompleted: false
        )
    }

    // MARK: - Persistence

    private func saveToDisk() {
        let enc = JSONEncoder()
        if let m = activeMission, let data = try? enc.encode(m) {
            UserDefaults.standard.set(data, forKey: Self.missionKey)
        } else {
            UserDefaults.standard.removeObject(forKey: Self.missionKey)
        }
        if let p = pendingMission, let data = try? enc.encode(p) {
            UserDefaults.standard.set(data, forKey: Self.pendingKey)
        } else {
            UserDefaults.standard.removeObject(forKey: Self.pendingKey)
        }
    }

    private func loadFromDisk() {
        let dec = JSONDecoder()
        if let data = UserDefaults.standard.data(forKey: Self.missionKey),
           let m = try? dec.decode(SolomonMission.self, from: data) {
            activeMission = m
        }
        if let data = UserDefaults.standard.data(forKey: Self.pendingKey),
           let p = try? dec.decode(SolomonMission.self, from: data) {
            pendingMission = p
        }
    }
}
