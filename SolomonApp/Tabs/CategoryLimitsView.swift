import SwiftUI
import SolomonCore

// MARK: - CategoryLimitsView
//
// Sheet pentru setarea limitelor lunare per categorie de cheltuieli.
// User tastează suma în RON; 0 sau gol = fără limită.

struct CategoryLimitsView: View {

    @State private var store = CategoryLimitsStore.shared
    @State private var editingCategory: TransactionCategory?
    @State private var editText: String = ""
    @FocusState private var isFocused: Bool

    // Categorii care are sens să aibă limite (nu debt / savings)
    private let spendableCategories: [TransactionCategory] = [
        .foodGrocery, .foodDelivery, .foodDining,
        .transport, .utilities, .subscriptions,
        .shoppingOnline, .shoppingOffline,
        .entertainment, .health, .travel
    ]

    var body: some View {
        NavigationStack {
            ZStack {
                Color(red: 0.05, green: 0.05, blue: 0.08)
                    .ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 0) {
                        headerNote
                            .padding(.horizontal, 24)
                            .padding(.top, 20)
                            .padding(.bottom, 16)

                        ForEach(spendableCategories, id: \.self) { category in
                            categoryRow(category)
                        }
                        .padding(.horizontal, 24)

                        Spacer(minLength: 48)
                    }
                }
            }
            .navigationTitle("Limite cheltuieli")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Gata") { editingCategory = nil }
                        .foregroundStyle(Color.solPrimary)
                }
            }
        }
        .sheet(item: $editingCategory) { cat in
            limitEditorSheet(for: cat)
        }
    }

    // MARK: - Header

    private var headerNote: some View {
        Text("Setează un buget lunar per categorie. Solomon te va avertiza când ajungi la 80%.")
            .font(.system(size: 13))
            .foregroundStyle(Color.white.opacity(0.5))
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Category row

    @ViewBuilder
    private func categoryRow(_ category: TransactionCategory) -> some View {
        let limit = store.limit(for: category)
        Button {
            editingCategory = category
        } label: {
            HStack(spacing: 14) {
                Circle()
                    .fill(Color.solPrimary.opacity(0.15))
                    .frame(width: 36, height: 36)
                    .overlay {
                        Image(systemName: iconName(for: category))
                            .font(.system(size: 14))
                            .foregroundStyle(Color.solPrimary)
                    }

                VStack(alignment: .leading, spacing: 2) {
                    Text(category.displayNameRO)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(Color.white)
                    if let lim = limit {
                        Text("\(lim) RON / lună")
                            .font(.system(size: 12))
                            .foregroundStyle(Color.solPrimary)
                    } else {
                        Text("Fără limită")
                            .font(.system(size: 12))
                            .foregroundStyle(Color.white.opacity(0.35))
                    }
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.system(size: 12))
                    .foregroundStyle(Color.white.opacity(0.25))
            }
            .padding(.vertical, 12)
        }
        .buttonStyle(.plain)

        Divider()
            .background(Color.white.opacity(0.06))
    }

    // MARK: - Limit editor sheet

    @ViewBuilder
    private func limitEditorSheet(for category: TransactionCategory) -> some View {
        NavigationStack {
            ZStack {
                Color(red: 0.07, green: 0.07, blue: 0.10)
                    .ignoresSafeArea()

                VStack(spacing: 28) {
                    // Icon + title
                    VStack(spacing: 12) {
                        Circle()
                            .fill(Color.solPrimary.opacity(0.15))
                            .frame(width: 56, height: 56)
                            .overlay {
                                Image(systemName: iconName(for: category))
                                    .font(.system(size: 22))
                                    .foregroundStyle(Color.solPrimary)
                            }
                        Text(category.displayNameRO)
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(.white)
                        Text("Limită lunară în RON")
                            .font(.system(size: 13))
                            .foregroundStyle(.white.opacity(0.45))
                    }
                    .padding(.top, 32)

                    // Input field
                    HStack {
                        Spacer()
                        TextField("0", text: $editText)
                            .keyboardType(.numberPad)
                            .font(.system(size: 36, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                            .multilineTextAlignment(.center)
                            .frame(width: 160)
                            .focused($isFocused)
                        Text("RON")
                            .font(.system(size: 18, weight: .medium))
                            .foregroundStyle(.white.opacity(0.45))
                        Spacer()
                    }
                    .padding(.vertical, 20)
                    .background(Color.white.opacity(0.06))
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .padding(.horizontal, 32)

                    // Presets
                    presetRow(for: category)

                    Spacer()

                    // Save / remove buttons
                    VStack(spacing: 12) {
                        Button {
                            if let amount = Int(editText), amount > 0 {
                                store.set(limit: amount, for: category)
                            } else {
                                store.remove(for: category)
                            }
                            editingCategory = nil
                        } label: {
                            Text("Salvează")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(.black)
                                .frame(maxWidth: .infinity)
                                .frame(height: 52)
                                .background(Color.solPrimary)
                                .clipShape(RoundedRectangle(cornerRadius: 14))
                        }

                        if store.limit(for: category) != nil {
                            Button {
                                store.remove(for: category)
                                editingCategory = nil
                            } label: {
                                Text("Elimină limita")
                                    .font(.system(size: 14))
                                    .foregroundStyle(.white.opacity(0.45))
                            }
                        }
                    }
                    .padding(.horizontal, 32)
                    .padding(.bottom, 32)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Anulează") { editingCategory = nil }
                        .foregroundStyle(Color.white.opacity(0.5))
                }
            }
            .onAppear {
                editText = store.limit(for: category).map(String.init) ?? ""
                isFocused = true
            }
        }
        .presentationDetents([.medium])
    }

    // MARK: - Preset amounts

    @ViewBuilder
    private func presetRow(for category: TransactionCategory) -> some View {
        let presets = categoryPresets(category)
        HStack(spacing: 10) {
            ForEach(presets, id: \.self) { preset in
                Button {
                    editText = "\(preset)"
                } label: {
                    Text("\(preset) RON")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(editText == "\(preset)" ? .black : Color.solPrimary)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(
                            editText == "\(preset)"
                                ? Color.solPrimary
                                : Color.solPrimary.opacity(0.12)
                        )
                        .clipShape(Capsule())
                }
            }
        }
    }

    // MARK: - Helpers

    private func iconName(for category: TransactionCategory) -> String {
        switch category {
        case .foodGrocery:     return "cart.fill"
        case .foodDelivery:    return "bicycle"
        case .foodDining:      return "fork.knife"
        case .transport:       return "car.fill"
        case .utilities:       return "bolt.fill"
        case .subscriptions:   return "play.rectangle.fill"
        case .shoppingOnline:  return "bag.fill"
        case .shoppingOffline: return "storefront.fill"
        case .entertainment:   return "gamecontroller.fill"
        case .health:          return "heart.fill"
        case .travel:          return "airplane"
        default:               return "tag.fill"
        }
    }

    private func categoryPresets(_ category: TransactionCategory) -> [Int] {
        switch category {
        case .foodGrocery:     return [500, 800, 1200]
        case .foodDelivery:    return [200, 300, 500]
        case .foodDining:      return [300, 500, 800]
        case .transport:       return [200, 400, 600]
        case .utilities:       return [400, 600, 900]
        case .subscriptions:   return [100, 200, 350]
        case .shoppingOnline:  return [300, 500, 800]
        case .shoppingOffline: return [400, 700, 1000]
        case .entertainment:   return [200, 400, 600]
        case .health:          return [200, 400, 700]
        case .travel:          return [500, 1000, 2000]
        default:               return [200, 500, 1000]
        }
    }
}

// MARK: - TransactionCategory + Identifiable shim (for sheet(item:))

extension TransactionCategory: @retroactive Identifiable {
    public var id: String { rawValue }
}

#Preview {
    CategoryLimitsView()
        .preferredColorScheme(.dark)
}
