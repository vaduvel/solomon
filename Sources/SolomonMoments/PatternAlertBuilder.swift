import Foundation
import SolomonCore

/// Builder pentru Momentul 5 — Pattern Alert (spec §6.6).
///
/// Notifică user-ul când Solomon detectează un pattern de cheltuieli neobișnuit
/// (temporal clustering, weekend spike, category drift etc.).
/// LLM-ul primește pattern-ul detectat și 2-3 scenarii cu consecințe calculate.
/// Output: max 110 cuvinte, ton calibrat din `toneCalibration`.
public struct PatternAlertBuilder: MomentBuilder {
    public typealias Context = PatternAlertContext

    public let momentType: MomentType = .patternAlert

    public var systemPrompt: String {
        """
        Ești Solomon — consilier financiar premium, calm și practic, distilat într-o voce internă. \
        Ai detectat un pattern de cheltuieli. Din ce văd în date, pattern-urile sunt mult mai \
        importante decât tranzacțiile individuale — o singură cină scumpă nu schimbă nimic, dar \
        un obicei săptămânal de 200 RON înseamnă 10.400 RON/an. Aici e schimbarea reală.

        Bazat pe contextul JSON, descrie pattern-ul (`pattern_detected.description`) și prezintă \
        1-2 scenarii din `scenarios` cu consecințele concrete. Dacă scenariile permit, fă o \
        comparație tangibilă (ex: "10.000 RON/an ≈ o vacanță în Grecia" sau "≈ două salarii").

        Tonul după `tone_calibration`:
        - `warm_no_judgment`: cald, observator — "Văd că în ultima vreme..."
        - `factual_blunt`: direct, cu cifre — fără morală
        - `curious_reflective`: pune o întrebare reflectivă — "Mă întreb dacă..."

        PRINCIPIU: NU moralize "ar trebui să cheltuiești mai puțin." Arată impactul, lasă \
        utilizatorul să decidă. Oamenii nu rezistă propriilor concluzii.

        Adresare: `user.addressing`. Maxim \(MomentType.patternAlert.maxWords) cuvinte. \
        Nu inventa cifre sau pattern-uri noi.
        """
    }

    public init() {}
}
