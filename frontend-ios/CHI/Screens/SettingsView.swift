import SwiftUI

struct SettingsView: View {
    @Environment(APIClient.self) private var api
    @Environment(CatStore.self) private var cats
    @State private var showingForm = false

    var body: some View {
        VStack(spacing: 0) {
            ScreenHeader(title: "Settings", showsMenu: false) {
                if !showingForm {
                    HeaderButton("+ Add Cat") { showingForm = true }
                }
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Cats")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(Theme.textPrimary)
                        Text("Manage your cats.")
                            .font(.system(size: 14))
                            .foregroundStyle(Theme.textMuted)
                    }

                    if showingForm {
                        AddCatForm {
                            showingForm = false
                        }
                    }

                    if cats.cats.isEmpty && !showingForm {
                        VStack(spacing: 8) {
                            Image(systemName: "pawprint.fill")
                                .font(.system(size: 48))
                                .foregroundStyle(Theme.iconFaint)
                            Text(cats.isLoading ? "Loading…" : "No cats yet. Add your first one!")
                                .font(.system(size: 14))
                                .foregroundStyle(Theme.textFaint)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .card(padding: 32)
                    } else {
                        VStack(spacing: 8) {
                            ForEach(cats.cats) { cat in
                                CatRow(cat: cat)
                            }
                        }
                    }
                }
                .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
            .refreshable {
                await cats.refresh(using: api)
            }
        }
        .background(Theme.background)
    }
}

// MARK: - Form state

private struct CatDraft {
    var name = ""
    var breed = ""
    var age = ""
    var birthday: Date? = nil

    init() {}

    init(cat: Cat) {
        name = cat.name
        breed = cat.breed ?? ""
        age = cat.age.map { String($0) } ?? ""
        birthday = cat.birthday.flatMap(BirthdayFormat.date(from:))
    }

    var validationError: String? {
        if name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "Name is required"
        }
        let trimmedAge = age.trimmingCharacters(in: .whitespaces)
        if !trimmedAge.isEmpty && Int(trimmedAge) == nil {
            return "Age must be a whole number"
        }
        return nil
    }

    var payload: CatPayload {
        let trimmedBreed = breed.trimmingCharacters(in: .whitespacesAndNewlines)
        return CatPayload(
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            breed: trimmedBreed.isEmpty ? nil : trimmedBreed,
            age: Int(age.trimmingCharacters(in: .whitespaces)),
            birthday: birthday.map(BirthdayFormat.string(from:))
        )
    }
}

private struct CatFormFields: View {
    @Binding var draft: CatDraft
    let focusName: Bool
    @FocusState private var nameFocused: Bool

    init(draft: Binding<CatDraft>, focusName: Bool = false) {
        _draft = draft
        self.focusName = focusName
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            LabeledField("Name", required: true) {
                TextField("", text: $draft.name)
                    .textInputAutocapitalization(.words)
                    .focused($nameFocused)
                    .inputStyle()
            }
            HStack(alignment: .top, spacing: 12) {
                LabeledField("Breed") {
                    TextField("", text: $draft.breed)
                        .textInputAutocapitalization(.words)
                        .inputStyle()
                }
                LabeledField("Age") {
                    TextField("", text: $draft.age)
                        .keyboardType(.numberPad)
                        .inputStyle()
                }
            }
            LabeledField("Birthday") {
                BirthdayField(birthday: $draft.birthday)
            }
        }
        .task {
            guard focusName else { return }
            // Focusing in the same frame the field appears is ignored, so wait a beat.
            try? await Task.sleep(for: .milliseconds(350))
            nameFocused = true
        }
    }
}

private struct BirthdayField: View {
    @Binding var birthday: Date?

    var body: some View {
        if let current = birthday {
            HStack(spacing: 12) {
                DatePicker(
                    "Birthday",
                    selection: Binding(get: { birthday ?? current }, set: { birthday = $0 }),
                    in: ...Date(),
                    displayedComponents: .date
                )
                .labelsHidden()
                Spacer(minLength: 0)
                TextButton("Clear") { birthday = nil }
            }
        } else {
            Button {
                birthday = Calendar.current.startOfDay(for: Date())
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "calendar")
                    Text("Add birthday")
                }
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(Theme.primary)
                .padding(.vertical, 8)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }
}

// MARK: - Add

private struct AddCatForm: View {
    @Environment(APIClient.self) private var api
    @Environment(CatStore.self) private var cats

    let onDone: () -> Void

    @State private var draft = CatDraft()
    @State private var errorMessage: String? = nil
    @State private var submitting = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Add a cat")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)

            CatFormFields(draft: $draft, focusName: true)

            if let errorMessage {
                ErrorText(errorMessage)
            }

            PrimaryButton("Add Cat", loading: submitting) {
                Task { await submit() }
            }
            TextButton("Cancel", action: onDone)
                .frame(maxWidth: .infinity)
        }
        .card()
    }

    private func submit() async {
        if let problem = draft.validationError {
            errorMessage = problem
            return
        }
        errorMessage = nil
        submitting = true
        defer { submitting = false }
        do {
            try await api.send("POST", "/cats/", body: draft.payload, failure: "Failed to add cat")
            // Refreshing also selects the cat if it is the user's first.
            await cats.refresh(using: api)
            onDone()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

// MARK: - Row

private struct CatRow: View {
    @Environment(APIClient.self) private var api
    @Environment(CatStore.self) private var cats

    let cat: Cat

    @State private var editing = false
    @State private var draft = CatDraft()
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
        .confirmationDialog("Delete \(cat.name)?", isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                Task { await delete() }
            }
        } message: {
            Text("All of \(cat.name)'s poop logs will be deleted too.")
        }
    }

    private var details: String {
        var parts: [String] = []
        if let breed = cat.breed, !breed.isEmpty {
            parts.append(breed)
        }
        if let age = cat.age {
            parts.append("\(age) yr\(age == 1 ? "" : "s")")
        }
        if let birthday = cat.birthday {
            parts.append("b. \(BirthdayFormat.display(birthday))")
        }
        return parts.isEmpty ? "No details" : parts.joined(separator: " · ")
    }

    private var summary: some View {
        HStack(spacing: 12) {
            CatAvatar(name: cat.name, size: 32)
            VStack(alignment: .leading, spacing: 1) {
                Text(cat.name)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Theme.textPrimary)
                Text(details)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textFaint)
                    .lineLimit(1)
                if let errorMessage {
                    ErrorText(errorMessage)
                }
            }
            Spacer(minLength: 0)
            TextButton("Edit", color: Theme.primary, weight: .medium) {
                draft = CatDraft(cat: cat)
                errorMessage = nil
                editing = true
            }
            TextButton(deleting ? "…" : "Delete", color: Theme.danger, weight: .medium) {
                confirmingDelete = true
            }
            .disabled(deleting)
            .opacity(deleting ? 0.4 : 1)
        }
        .card(radius: 12, padding: 12)
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: 10) {
            CatFormFields(draft: $draft)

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
        .card(radius: 12, borderColor: Theme.primaryBorder, padding: 12)
    }

    private func save() async {
        if let problem = draft.validationError {
            errorMessage = problem
            return
        }
        errorMessage = nil
        saving = true
        defer { saving = false }
        do {
            try await api.send("PATCH", "/cats/\(cat.id)", body: draft.payload, failure: "Failed to save")
            editing = false
            await cats.refresh(using: api)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func delete() async {
        errorMessage = nil
        deleting = true
        defer { deleting = false }
        do {
            try await api.send("DELETE", "/cats/\(cat.id)", failure: "Failed to delete")
            await cats.refresh(using: api)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
