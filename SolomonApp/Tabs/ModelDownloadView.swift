import SwiftUI

struct ModelDownloadView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Label("Gemini Hydrogen", systemImage: "sparkles")
                        .font(.headline)
                    Text("Gemini este asistentul implicit. Nu trebuie să descarci un model sau să ții calculatorul pornit.")
                }
                Section("Ce ajunge la Google") {
                    Text("Când pui o întrebare, Gemini primește mesajul și contextul conversației și al bugetului. Pentru import primește doar bonul sau textul trimis.")
                    Text("Folosește date fictive. Nu include numere de card, parole sau coduri de securitate.")
                }
                Section("Când folosești aplicația") {
                    Text("Deschiderea aplicației nu trimite o cerere. Pentru răspunsuri ai nevoie de internet și de cotă disponibilă. O întrebare cu analiză poate necesita două cereri.")
                    Text("Solomon îți cere acordul înainte de a salva o modificare propusă în chat.")
                }
            }
            .navigationTitle("Asistentul tău")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Închide") { dismiss() }
                }
            }
        }
    }
}
