import SwiftUI

struct PoopsView: View {
    @Environment(APIClient.self) private var api
    @Environment(CatStore.self) private var cats

    @State private var poops: [Poop] = []
    @State private var loading = false
    @State private var showingForm = false

    var body: some View {
        VStack(spacing: 0) {
            if let cat = cats.selectedCat {
                ScreenHeader(title: "Poops", subtitle: "— \(cat.name)") {
                    if !showingForm {
                        HeaderButton("+ Add") { showingForm = true }
                    }
                }
                list(for: cat)
            } else {
                ScreenHeader(title: "Poops")
                if cats.isLoading && cats.cats.isEmpty {
                    ProgressView()
                        .tint(Theme.primary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    EmptyState("No cat selected. Add a cat first.") {
                        Image(systemName: "pawprint.fill")
                            .font(.system(size: 48))
                            .foregroundStyle(Theme.iconFaint)
                    }
                    Spacer(minLength: 0)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.background)
        .task(id: cats.selectedCat?.id) {
            showingForm = false
            await load(reset: true)
        }
    }

    private func list(for cat: Cat) -> some View {
        ScrollView {
            VStack(spacing: 12) {
                if showingForm {
                    AddPoopForm(catId: cat.id) { newPoop in
                        poops = ([newPoop] + poops).sortedNewestFirst()
                        showingForm = false
                    } onCancel: {
                        showingForm = false
                    }
                }

                if loading {
                    ProgressView()
                        .tint(Theme.primary)
                        .padding(.top, 32)
                } else if poops.isEmpty {
                    if !showingForm {
                        EmptyState("No poops logged yet.") {
                            PoopIcon(size: 48, color: Theme.iconFaint)
                        }
                    }
                } else {
                    HardnessBreakdown(poops: poops)
                    ForEach(poops) { poop in
                        PoopRow(poop: poop) { updated in
                            poops = poops.map { $0.id == updated.id ? updated : $0 }.sortedNewestFirst()
                        } onDeleted: { id in
                            poops.removeAll { $0.id == id }
                        }
                    }
                }
            }
            .padding(16)
        }
        .scrollDismissesKeyboard(.interactively)
        .refreshable {
            await load(reset: false)
        }
    }

    private func load(reset: Bool) async {
        guard let cat = cats.selectedCat else {
            poops = []
            return
        }
        if reset {
            poops = []
            loading = true
        }
        let fetched = try? await api.json(
            [Poop].self, "GET", "/poops/?cat_id=\(cat.id)", failure: "Could not load poops"
        )
        // A newer load (another cat was selected) has replaced this one.
        guard !Task.isCancelled else { return }
        loading = false
        if let fetched {
            poops = fetched.sortedNewestFirst()
        }
    }
}

// MARK: - Breakdown chart

private struct HardnessBreakdown: View {
    private struct Row: Identifiable {
        let hardness: Hardness
        let count: Int
        var id: Int { hardness.value }
    }

    let poops: [Poop]

    var body: some View {
        let total = max(poops.count, 1)
        let rows = Hardness.all.compactMap { hardness -> Row? in
            let count = poops.filter { $0.hardness == hardness.value }.count
            return count > 0 ? Row(hardness: hardness, count: count) : nil
        }

        VStack(alignment: .leading, spacing: 10) {
            Text("Hardness breakdown")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)

            ForEach(rows) { row in
                let fraction = Double(row.count) / Double(total)
                HStack(spacing: 8) {
                    Swatch(color: row.hardness.color)
                    Text(row.hardness.label)
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                        .frame(width: 130, alignment: .leading)
                    GeometryReader { proxy in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Theme.divider)
                            Capsule()
                                .fill(row.hardness.color)
                                .frame(width: proxy.size.width * fraction)
                        }
                    }
                    .frame(height: 8)
                    Text("\(row.count) (\(Int((fraction * 100).rounded()))%)")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.textFaint)
                        .monospacedDigit()
                        .frame(width: 56, alignment: .trailing)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(row.hardness.label): \(row.count), \(Int((fraction * 100).rounded())) percent")
            }
        }
        .card()
    }
}

// MARK: - Hardness picking

/// Looks like a text field; opens the hardness sheet.
private struct HardnessField: View {
    let selection: Int?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let hardness = selection.flatMap(Hardness.of) {
                    Swatch(color: hardness.color)
                    Text(hardness.label).foregroundStyle(Theme.textPrimary)
                } else {
                    Text("Select hardness…").foregroundStyle(Theme.textFaint)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.down")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.textMuted)
            }
            .font(.system(size: 14))
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 8))
            .overlay {
                RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.inputBorder, lineWidth: 1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Hardness")
        .accessibilityValue(selection.flatMap(Hardness.of)?.label ?? "Not selected")
    }
}

private struct HardnessPickerSheet: View {
    let selection: Int?
    let onSelect: (Int) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 4) {
                Text("Select Hardness")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .padding(.bottom, 8)

                ForEach(Hardness.all) { hardness in
                    option(hardness)
                }
            }
            .padding(20)
            .padding(.top, 8)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func option(_ hardness: Hardness) -> some View {
        let active = hardness.value == selection
        return Button {
            onSelect(hardness.value)
            dismiss()
        } label: {
            HStack(spacing: 10) {
                Swatch(color: hardness.color)
                Text(hardness.label)
                    .font(.system(size: 14, weight: active ? .medium : .regular))
                    .foregroundStyle(active ? Theme.primaryDark : Theme.textSecondary)
                Spacer(minLength: 0)
                if active {
                    Image(systemName: "checkmark")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.primaryDark)
                }
            }
            .padding(12)
            .background(active ? Theme.primarySoft : Color.clear, in: RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}

// MARK: - Add form

private struct AddPoopForm: View {
    @Environment(APIClient.self) private var api

    let catId: String
    let onAdded: (Poop) -> Void
    let onCancel: () -> Void

    @State private var hardness: Int? = nil
    @State private var pickerOpen = false
    @State private var errorMessage: String? = nil
    @State private var submitting = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Log a poop")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)

            Text("Hardness")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Theme.textSecondary)
            HardnessField(selection: hardness) { pickerOpen = true }

            if let errorMessage {
                ErrorText(errorMessage)
            }

            PrimaryButton("Log Poop", loading: submitting) {
                Task { await submit() }
            }

            TextButton("Cancel", action: onCancel)
                .frame(maxWidth: .infinity)
        }
        .card()
        .sheet(isPresented: $pickerOpen) {
            HardnessPickerSheet(selection: hardness) { hardness = $0 }
        }
    }

    private func submit() async {
        guard let hardness else {
            errorMessage = "Please select a hardness"
            return
        }
        errorMessage = nil
        submitting = true
        defer { submitting = false }
        do {
            let payload = NewPoopPayload(catId: catId, timestamp: APIDate.string(from: Date()), hardness: hardness)
            let poop = try await api.json(Poop.self, "POST", "/poops/", body: payload, failure: "Failed to add poop")
            onAdded(poop)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

// MARK: - Row

private struct PoopRow: View {
    @Environment(APIClient.self) private var api

    let poop: Poop
    let onUpdated: (Poop) -> Void
    let onDeleted: (String) -> Void

    @State private var editing = false
    @State private var hardness = 4
    @State private var pickerOpen = false
    @State private var saving = false
    @State private var deleting = false
    @State private var confirmingDelete = false
    @State private var errorMessage: String? = nil

    var body: some View {
        Group {
            if editing {
                editor
            } else {
                summary
            }
        }
        .sheet(isPresented: $pickerOpen) {
            HardnessPickerSheet(selection: hardness) { hardness = $0 }
        }
        .confirmationDialog("Delete this log?", isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                Task { await delete() }
            }
        }
    }

    private var summary: some View {
        HStack(spacing: 12) {
            PoopIcon(size: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(poop.displayTimestamp)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                Text("Hardness: \(poop.hardness) – \(Hardness.of(poop.hardness)?.name ?? "Unknown")")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.textMuted)
                if let errorMessage {
                    ErrorText(errorMessage)
                }
            }
            Spacer(minLength: 0)
            HStack(spacing: 12) {
                TextButton("Edit", color: Theme.primary, weight: .medium, action: startEdit)
                TextButton(deleting ? "…" : "Delete", color: Theme.danger, weight: .medium) {
                    confirmingDelete = true
                }
                .disabled(deleting)
                .opacity(deleting ? 0.4 : 1)
            }
        }
        .card()
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(poop.displayTimestamp)
                .font(.system(size: 13))
                .foregroundStyle(Theme.textMuted)
            Text("Hardness")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Theme.textSecondary)
            HardnessField(selection: hardness) { pickerOpen = true }

            if let errorMessage {
                ErrorText(errorMessage)
            }

            HStack(spacing: 12) {
                Spacer(minLength: 0)
                TextButton("Cancel") { editing = false }
                PrimaryButton("Save", loading: saving, compact: true) {
                    Task { await save() }
                }
            }
        }
        .card(borderColor: Theme.primaryBorder)
    }

    private func startEdit() {
        hardness = poop.hardness
        errorMessage = nil
        editing = true
    }

    private func save() async {
        errorMessage = nil
        saving = true
        defer { saving = false }
        do {
            let payload = PoopUpdatePayload(timestamp: poop.timestamp, hardness: hardness)
            let updated = try await api.json(Poop.self, "PATCH", "/poops/\(poop.id)", body: payload, failure: "Failed to save")
            editing = false
            onUpdated(updated)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func delete() async {
        errorMessage = nil
        deleting = true
        defer { deleting = false }
        do {
            try await api.send("DELETE", "/poops/\(poop.id)", failure: "Failed to delete")
            onDeleted(poop.id)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
