import Foundation

// MARK: - FinancialEducationTip
//
// 60+ sfaturi de educație financiară în română, grupate pe categorii.
// Solomon afișează câte un sfat pe zi (bazat pe data curentă % pool.count).
// Tonul: coach empatic, nu profesor fiscal. Scurt, acționabil, uman.

public struct FinancialEducationTip: Identifiable, Sendable {
    public let id: Int
    public let category: Category
    public let text: String
    public let emoji: String

    public enum Category: String, Sendable {
        case mindset      = "Mindset"
        case economisire  = "Economisire"
        case datorii      = "Datorii"
        case cheltuieli   = "Cheltuieli"
        case obiective    = "Obiective"
        case protectie    = "Protecție"
        case romania      = "Context RO"
        case investitii   = "Investiții"
    }
}

// MARK: - Pool de sfaturi

extension FinancialEducationTip {

    static let all: [FinancialEducationTip] = [

        // MARK: Mindset
        .init(id: 1, category: .mindset, emoji: "🧠",
              text: "Banii nu sunt scopul — sunt instrumentul. Scopul e liniștea, nu avuția."),
        .init(id: 2, category: .mindset, emoji: "📅",
              text: "Oamenii care bugetează nu sunt zgârciți. Știu exact unde pot cheltui fără vinovăție."),
        .init(id: 3, category: .mindset, emoji: "🔄",
              text: "O greșeală financiară nu e un eșec — e o lecție cu chitanță. Contează ce faci după."),
        .init(id: 4, category: .mindset, emoji: "🎯",
              text: "Cel mai periculos moment financiar e când câștigi mai mult fără să cheltuiești mai mult. Asta e avuție reală."),
        .init(id: 5, category: .mindset, emoji: "😤",
              text: "\"Nu îmi permit\" e o alegere, nu o sentință. De obicei înseamnă \"nu e o prioritate acum\"."),
        .init(id: 6, category: .mindset, emoji: "⚖️",
              text: "Finanțele personale sunt 80% psihologie și 20% matematică. Cifrele sunt ușoare — emoțiile nu."),
        .init(id: 7, category: .mindset, emoji: "🌊",
              text: "Nu trebuie să fii perfect. Un buget urmat 70% din timp e infinit mai bun decât niciunul."),
        .init(id: 8, category: .mindset, emoji: "🪞",
              text: "Fiecare cheltuială e un vot pentru cine vrei să fii. Votezi conștient?"),

        // MARK: Economisire
        .init(id: 9, category: .economisire, emoji: "🏦",
              text: "Plătește-te primul. Înainte de orice altceva, pune deoparte 10% din salariu în ziua în care intră."),
        .init(id: 10, category: .economisire, emoji: "⚡",
              text: "Un fond de urgență de 3 luni de cheltuieli transformă o criză în inconvenient."),
        .init(id: 11, category: .economisire, emoji: "☕",
              text: "Regula de 24 de ore: pentru orice cumpărătură > 200 RON, dormi o noapte înainte."),
        .init(id: 12, category: .economisire, emoji: "📈",
              text: "100 RON economisiți azi la 7% dobândă = 400 RON în 20 ani. Timpul e cel mai bun investitor."),
        .init(id: 13, category: .economisire, emoji: "🎁",
              text: "Cadoul cel mai bun pentru tine din viitor: un fond de urgență bine alimentat."),
        .init(id: 14, category: .economisire, emoji: "🔁",
              text: "Automatizează economiile. Dacă nu trebuie să decizi, nu poți greși. Transfer automat pe 1 ale lunii."),
        .init(id: 15, category: .economisire, emoji: "🪣",
              text: "Metoda \"buckets\": cont curent (cheltuieli), cont economii (urgențe), cont obiective (vacanță/casă). Simplu și eficient."),
        .init(id: 16, category: .economisire, emoji: "💡",
              text: "Dacă primești o mărire, mărește economiile cu jumătate din creștere. Stilul de viață poate crește lin."),

        // MARK: Datorii
        .init(id: 17, category: .datorii, emoji: "❄️",
              text: "Metoda avalanșă: plătești mai întâi datoria cu dobânda cea mai mare. Matematic optimă."),
        .init(id: 18, category: .datorii, emoji: "🪨",
              text: "Metoda bulgăre: plătești mai întâi datoria cea mai mică. Psihologic mai motivantă. Alege ce funcționează pentru tine."),
        .init(id: 19, category: .datorii, emoji: "⚠️",
              text: "DAE (Dobânda Anuală Efectivă) e singurul număr care contează când compari credite. Nu rata lunară."),
        .init(id: 20, category: .datorii, emoji: "🚨",
              text: "IFN-urile practică DAE de 100-3000%. Un credit de 1.000 RON poate deveni 5.000 RON în 2 ani."),
        .init(id: 21, category: .datorii, emoji: "📋",
              text: "BNPL (\"cumpără acum, plătești mai târziu\") nu e gratuit. Stacking-ul de BNPL e una din cauzele principale ale spiralei datoriilor."),
        .init(id: 22, category: .datorii, emoji: "🤝",
              text: "CSALB mediază gratuit între tine și bancă/IFN dacă ai dificultăți. E un drept, nu o favoare."),
        .init(id: 23, category: .datorii, emoji: "🧮",
              text: "Datoria pe card de credit la rata minimă = cel mai scump credit din viața ta. Plătește tot ce poți lunar."),
        .init(id: 24, category: .datorii, emoji: "🛑",
              text: "Regula de aur: datoria de consum (telefoane, vacanțe, haine) nu ar trebui să depășească 15% din venitul net."),

        // MARK: Cheltuieli
        .init(id: 25, category: .cheltuieli, emoji: "🔍",
              text: "Cheltuielile mici sunt cele mai periculoase. 20 RON/zi pe cafea + snacks = 7.200 RON/an."),
        .init(id: 26, category: .cheltuieli, emoji: "📱",
              text: "Abonamentele se adună silențios. Fă un audit lunar: câte plătești, câte folosești cu adevărat?"),
        .init(id: 27, category: .cheltuieli, emoji: "🛒",
              text: "Cumpărăturile cu lista fac economii reale. Impulsul de la raft costă în medie 30% extra față de planul inițial."),
        .init(id: 28, category: .cheltuieli, emoji: "🍕",
              text: "Livrările de mâncare costă de 2-3x față de gătit. O masă livrată săptămânal = 1.500-3.000 RON/an."),
        .init(id: 29, category: .cheltuieli, emoji: "🏷️",
              text: "Prețul per unitate, nu prețul total. Pachetul mare e mai ieftin pe gram, dar nu dacă expire neufolosit."),
        .init(id: 30, category: .cheltuieli, emoji: "🔔",
              text: "Dezactivează notificările de la shopuri și apps de cumpărături. Fiecare notificare e un trigger de impuls."),
        .init(id: 31, category: .cheltuieli, emoji: "🎭",
              text: "Cheltuielile de \"imagine\" (haine, gadgeturi pentru a impresiona) sunt cele mai puțin satisfăcătoare pe termen lung."),
        .init(id: 32, category: .cheltuieli, emoji: "📊",
              text: "Regula 50/30/20: 50% nevoi, 30% dorințe, 20% economii. Nu perfectă pentru România, dar e un start."),

        // MARK: Obiective
        .init(id: 33, category: .obiective, emoji: "🗺️",
              text: "Un obiectiv fără termen limită e un vis. Cu dată și sumă exactă, devine un plan."),
        .init(id: 34, category: .obiective, emoji: "🏖️",
              text: "Vacanța de vis nu costă o moștenire. Costă 30-50 RON/zi timp de 6-12 luni. Calculul e simplu, disciplina nu."),
        .init(id: 35, category: .obiective, emoji: "🏠",
              text: "Avansul la un apartament în Cluj/București = 30.000-80.000 EUR. La 500 EUR/lună economisiți = 5-13 ani. Planifică acum."),
        .init(id: 36, category: .obiective, emoji: "🎓",
              text: "Investiția în educație (cursuri, cărți, mentorat) are cel mai mare ROI din toate investițiile posibile."),
        .init(id: 37, category: .obiective, emoji: "🔢",
              text: "Împarte obiectivele mari în microobiective lunare. \"Economisesc 5.000 RON\" devine \"pun 417 RON de luni viitoare\"."),
        .init(id: 38, category: .obiective, emoji: "📸",
              text: "Vizualizează obiectivul zilnic: o poză cu destinația de vacanță ca wallpaper face decizii mai ușoare."),

        // MARK: Protecție
        .init(id: 39, category: .protectie, emoji: "🛡️",
              text: "Asigurarea de sănătate privată costă 50-150 RON/lună. O operație privată poate costa 10.000-50.000 RON fără ea."),
        .init(id: 40, category: .protectie, emoji: "🏡",
              text: "Asigurarea PAD (obligatorie pentru locuință) e sub 100 RON/an. Fără ea, un cutremur te poate lăsa cu rate și fără casă."),
        .init(id: 41, category: .protectie, emoji: "📄",
              text: "Testamentul nu e pentru bătrâni — e pentru oricine are bunuri sau familie. Fără testament, legea decide, nu tu."),
        .init(id: 42, category: .protectie, emoji: "🔐",
              text: "Nu da niciodată credențialele bancare online în afara aplicației oficiale a băncii. Nici \"suportului tehnic\"."),
        .init(id: 43, category: .protectie, emoji: "📱",
              text: "Activează autentificarea în doi pași la toate conturile financiare. E 2 minute care pot salva ani de economii."),
        .init(id: 44, category: .protectie, emoji: "🕵️",
              text: "Verifică extrasul de cont lunar. Tranzacțiile mici recurente necunoscute sunt semn de compromis al cardului."),

        // MARK: Context Romania
        .init(id: 45, category: .romania, emoji: "📊",
              text: "Inflația RO 2024 a mâncat ~5% din puterea de cumpărare. Banii ținuți sub saltea pierd valoare garantat."),
        .init(id: 46, category: .romania, emoji: "🏛️",
              text: "Pilonul II de pensii (contribuție obligatorie) e banii tăi. Verifică soldul pe platforma administratorului."),
        .init(id: 47, category: .romania, emoji: "💼",
              text: "PFA vs SRL: la venituri sub 100.000 EUR/an, impozitarea diferă semnificativ. Consultă un contabil înainte să alegi."),
        .init(id: 48, category: .romania, emoji: "🧾",
              text: "Declarația 212 (freelanceri/PFA) e o șansă să reglezi CAS/CASS. Ignorată = penalizări 0,03%/zi."),
        .init(id: 49, category: .romania, emoji: "🏦",
              text: "Depozitele bancare în România sunt garantate până la 100.000 EUR prin FGDB. Distribuite la mai multe bănci dacă ai mai mult."),
        .init(id: 50, category: .romania, emoji: "📈",
              text: "BVB (Bursa de Valori București) are dividende medii de 6-8%/an, printre cele mai mari din Europa. Aproape necunoscut."),
        .init(id: 51, category: .romania, emoji: "🌍",
              text: "Revolut nu e bancă reglementată complet în RO. Nu ține acolo suma principală de economii."),
        .init(id: 52, category: .romania, emoji: "💳",
              text: "Cardul de credit cu cashback folosit inteligent = randament de 1-3% pe cheltuielile normale. Dar ZERO dacă nu plătești integral lunar."),

        // MARK: Investiții (intro)
        .init(id: 53, category: .investitii, emoji: "🌱",
              text: "Investițiile nu sunt pentru bogați — sunt pentru oricine poate pune deoparte 100 RON/lună."),
        .init(id: 54, category: .investitii, emoji: "📉",
              text: "Volatilitatea e normală în investiții. Panica în momentele de scădere e cauza principală a pierderilor reale."),
        .init(id: 55, category: .investitii, emoji: "🌐",
              text: "ETF-urile (fonduri indexate) oferă diversificare globală cu comisioane mici. Nu necesită expertiză financiară."),
        .init(id: 56, category: .investitii, emoji: "⏳",
              text: "Timing-ul pieței e imposibil pe termen scurt. \"Time in the market\" bate \"timing the market\" de fiecare dată."),
        .init(id: 57, category: .investitii, emoji: "🔄",
              text: "DCA (Dollar Cost Averaging): investești o sumă fixă lunar, indiferent de piață. Elimini stresul și îmbunătățești prețul mediu."),
        .init(id: 58, category: .investitii, emoji: "💎",
              text: "Cel mai mare inamic al investițiilor nu e piața — e frica care te face să vinzi în scădere și să cumperi în vârf."),
        .init(id: 59, category: .investitii, emoji: "🏗️",
              text: "Investește mai întâi în tine: sănătate, cunoștințe, relații. Nici o acțiune nu te plătește ca tine însuți."),
        .init(id: 60, category: .investitii, emoji: "🎲",
              text: "Crypto nu e o investiție — e speculație. Dacă intri, intri cu bani pe care ți-i permiți să îi pierzi complet."),
    ]

    // MARK: - Daily tip selector

    /// Sfatul zilei — se schimbă zilnic, determinist (nu random la fiecare deschidere).
    static var today: FinancialEducationTip {
        let dayOfYear = Calendar.current.ordinality(of: .day, in: .year, for: Date()) ?? 1
        let index = (dayOfYear - 1) % all.count
        return all[index]
    }

    /// Sfat random dintr-o categorie specifică.
    static func random(for category: Category) -> FinancialEducationTip? {
        all.filter { $0.category == category }.randomElement()
    }
}
