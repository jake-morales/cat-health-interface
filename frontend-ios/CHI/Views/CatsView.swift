import PhotosUI
import SwiftUI

struct CatsView: View {
    @Environment(APIClient.self) private var api
    @Environment(CatStore.self) private var catStore

    @State private var editing: EditorTarget?
    @State private var pendingDelete: Cat?
    @State private var error: String?

    private enum EditorTarget: Identifiable {
        case new
        case existing(Cat)

        var id: String {
            switch self {
            case .new: "new"
            case .existing(let cat): cat.id
            }
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if catStore.cats.isEmpty && catStore.receivedInvites.isEmpty && catStore.loading {
                    ProgressView()
                } else if catStore.cats.isEmpty && catStore.receivedInvites.isEmpty {
                    ContentUnavailableView {
                        Label("No cats yet", systemImage: "pawprint")
                    } description: {
                        Text(catStore.error ?? "Add your first one!")
                    } actions: {
                        Button("Add a cat") { editing = .new }
                            .buttonStyle(.borderedProminent)
                    }
                } else {
                    List {
                        if !catStore.receivedInvites.isEmpty {
                            ReceivedInvitesSection()
                        }
                        if let error = error ?? catStore.error {
                            Text(error).foregroundStyle(.red)
                        }
                        if catStore.cats.isEmpty {
                            Text("No cats yet. Accept an invite above, or add your own with +.")
                                .foregroundStyle(.secondary)
                        }
                        ForEach(catStore.cats) { cat in
                            Button {
                                editing = .existing(cat)
                            } label: {
                                CatRow(cat: cat, selected: cat.id == catStore.selectedCatId)
                            }
                            .tint(.primary)
                            .swipeActions {
                                Button("Delete", role: .destructive) { pendingDelete = cat }
                            }
                        }
                    }
                }
            }
            .refreshable {
                await catStore.refresh()
                await catStore.refreshInvites()
            }
            .navigationTitle("Cats")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { editing = .new } label: { Label("Add cat", systemImage: "plus") }
                }
            }
            .sheet(item: $editing) { target in
                switch target {
                case .new: CatEditorView(cat: nil)
                case .existing(let cat): CatEditorView(cat: cat)
                }
            }
            .confirmationDialog(
                "Delete \(pendingDelete?.name ?? "cat")?",
                isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
                titleVisibility: .visible,
                presenting: pendingDelete
            ) { cat in
                Button("Delete", role: .destructive) { Task { await delete(cat) } }
            } message: { _ in
                Text("All of this cat's poop and vomit logs and photos are deleted too, for every parent who manages it. This can't be undone. To stop managing a shared cat, open it and choose Leave instead.")
            }
        }
    }

    private func delete(_ cat: Cat) async {
        do {
            try await api.deleteCat(id: cat.id)
            error = nil
            await catStore.refresh()
        } catch {
            self.error = error.localizedDescription
        }
    }
}

private struct CatRow: View {
    let cat: Cat
    let selected: Bool

    var body: some View {
        HStack(spacing: 12) {
            CatAvatar(cat: cat, size: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(cat.name).font(.body.weight(.medium))
                Text(cat.details.isEmpty ? "No details" : cat.details)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            if selected {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.tint)
                    .accessibilityLabel("Selected")
            }
        }
        .contentShape(Rectangle())
    }
}

/// Sheet for adding or editing a cat, including its profile photo.
struct CatEditorView: View {
    let cat: Cat?

    @Environment(APIClient.self) private var api
    @Environment(CatStore.self) private var catStore
    @Environment(\.dismiss) private var dismiss

    @State private var name: String
    @State private var breed: String
    @State private var age: String
    @State private var hasBirthday: Bool
    @State private var birthday: Date
    @State private var photoItem: PhotosPickerItem?
    @State private var newPhoto: PendingPhoto?
    @State private var removePhoto = false
    @State private var saving = false
    @State private var error: String?
    /// Set once a new cat is created, so retrying after a photo failure doesn't add it twice.
    @State private var createdId: String?

    init(cat: Cat?) {
        self.cat = cat
        _name = State(initialValue: cat?.name ?? "")
        _breed = State(initialValue: cat?.breed ?? "")
        _age = State(initialValue: cat?.age.map(String.init) ?? "")
        _hasBirthday = State(initialValue: cat?.birthdayDate != nil)
        _birthday = State(initialValue: cat?.birthdayDate ?? .now)
    }

    private var hasStoredPhoto: Bool { cat?.photoId != nil && !removePhoto }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(spacing: 12) {
                        avatar
                        HStack(spacing: 16) {
                            PhotosPicker(selection: $photoItem, matching: .images) {
                                Text(hasStoredPhoto || newPhoto != nil ? "Change photo" : "Add photo")
                            }
                            if hasStoredPhoto || newPhoto != nil {
                                Button("Remove", role: .destructive) {
                                    newPhoto = nil
                                    removePhoto = true
                                }
                            }
                        }
                        .buttonStyle(.borderless)
                        .font(.subheadline)
                    }
                    .frame(maxWidth: .infinity)
                    .listRowBackground(Color.clear)
                }

                Section {
                    TextField("Name (required)", text: $name)
                        .textInputAutocapitalization(.words)
                    TextField("Breed", text: $breed)
                    TextField("Age (years)", text: $age)
                        .keyboardType(.numberPad)
                    Toggle("Birthday", isOn: $hasBirthday.animation())
                    if hasBirthday {
                        DatePicker("Date", selection: $birthday, in: ...Date.now, displayedComponents: .date)
                    }
                }

                if let error {
                    Section { Text(error).foregroundStyle(.red) }
                }

                if let cat {
                    CatSharingSections(cat: cat) {
                        Task { await catStore.refresh() }
                        dismiss()
                    }
                }
            }
            .navigationTitle(cat == nil ? "Add a cat" : "Edit \(cat!.name)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if saving {
                        ProgressView()
                    } else {
                        Button("Save") { Task { await save() } }
                            .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
            }
            .interactiveDismissDisabled(saving)
            .onChange(of: photoItem) { _, item in
                guard let item else { return }
                Task {
                    if let photo = await PendingPhoto.load([item]).first {
                        newPhoto = photo
                        removePhoto = false
                    } else {
                        error = "That photo couldn't be read"
                    }
                    photoItem = nil
                }
            }
        }
    }

    @ViewBuilder
    private var avatar: some View {
        let size: CGFloat = 96
        if let preview = newPhoto?.preview {
            Image(uiImage: preview)
                .resizable()
                .scaledToFill()
                .frame(width: size, height: size)
                .clipShape(Circle())
        } else if hasStoredPhoto {
            CatAvatar(cat: cat, size: size)
        } else {
            CatAvatar(cat: Cat(id: "", name: name.isEmpty ? "?" : name), size: size)
        }
    }

    private func save() async {
        let trimmedName = name.trimmingCharacters(in: .whitespaces)
        guard !trimmedName.isEmpty else { return }
        let trimmedAge = age.trimmingCharacters(in: .whitespaces)
        var parsedAge: Int?
        if !trimmedAge.isEmpty {
            guard let value = Int(trimmedAge), value >= 0 else {
                error = "Age must be a whole number"
                return
            }
            parsedAge = value
        }
        let trimmedBreed = breed.trimmingCharacters(in: .whitespaces)
        let input = CatInput(
            name: trimmedName,
            breed: trimmedBreed.isEmpty ? nil : trimmedBreed,
            age: parsedAge,
            birthday: hasBirthday ? DateCoding.formatDay(birthday) : nil
        )

        saving = true
        error = nil
        defer { saving = false }
        do {
            let saved: Cat
            if let id = cat?.id ?? createdId {
                saved = try await api.updateCat(id: id, input)
            } else {
                saved = try await api.createCat(input)
                createdId = saved.id
                if catStore.selectedCat == nil { catStore.selectedCatId = saved.id }
            }
            if let newPhoto {
                _ = try await api.setCatPhoto(catId: saved.id, image: newPhoto.data)
            } else if removePhoto, saved.photoId != nil {
                try await api.deleteCatPhoto(catId: saved.id)
            }
            await catStore.refresh()
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}

private extension Cat {
    /// A placeholder used only to draw an initial in the avatar.
    init(id: String, name: String) {
        self.init(id: id, name: name, breed: nil, age: nil, birthday: nil, photoId: nil, photoCrop: nil)
    }
}
