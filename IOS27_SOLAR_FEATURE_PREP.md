# IOS 27 Readiness — Solomon

Data compilată: 2026-06-09

## Ce chiar ne ajută acum

- Nu există acces generic la notificările complete din alte aplicații (inclusiv Apple Pay) din iOS.
- Siri poate chema acțiuni din aplicație (App Intents), dar nu citește automat notificările băncilor.
- Calea sigură și sustenabilă pentru date financiare rămâne fluxul curent pe Shortcuts + import text + banking API integrat.
- FinanceKit e relevant, dar depinde de regiune/actori disponibili.

## Patchuri prioritizate (să le facem)

1. Întărim App Intents ca „portal de comandă” pentru funcții Solomon.
   - `Importă tranzacție`, `Generează raport`, `Diagnosticul zilei` etc.
2. Adăugăm text clar în UX: limitele actuale ale ingestiei (parțialitate Apple Pay / notificări). 
3. Pregătim un modul de extensie „iOS provider” fără să schimbăm arhitectura existentă.
4. Păstrăm parserul curent de notificări și îl facem mai robust pe aliasuri/variabilitate text.
5. Dacă/atunci FinanceKit este disponibil pe dispozitiv, activăm flux opțional cu feature flag.

## Cum testăm fix „as-is”

1. Verificăm App Intents în Siri/Shortcuts cu texturi simple.
2. Verificăm import manual + duplicate prevention după text.
3. Verificăm raport lunar și flux de risc pe set de date mic.
4. Test rapid pe dispozitiv cu notificare nouă reală + apel App Intent.

## Rezultat așteptat

- Flux stabil pe ce avem acum.
- Când apar actualizări suplimentare iOS, adăugăm doar noi surse de ingestie fără să rescriem motorul Solomon.
