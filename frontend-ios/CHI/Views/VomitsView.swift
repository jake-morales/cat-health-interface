import SwiftUI

struct VomitsView: View {
    @Environment(APIClient.self) private var api
    @Environment(CatStore.self) private var catStore
    @Environment(\.scenePhase) private var scenePhase

    @State private var vomits: [Vomit] = []
    @State private var freeDays: Set<String> = []
    /// The cat that `vomits` and `freeDays` belong to.
    @State private var loadedCatId: String?
    @State private var savingDay: String?
    @State private var loading = false
    @State private var error: String?
    @State private var editing: EditorTarget?

    private enum EditorTarget: Identifiable {
        case new(catId: String)
        case existing(Vomit)

        var id: String {
            switch self {
            case .new: "new"
            case .existing(let vomit): vomit.id
            }
        }
    }

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("Vomits")
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) { CatPickerMenu() }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            if let cat = catStore.selectedCat { editing = .new(catId: cat.id) }
                        } label: {
                            Label("Log a vomit", systemImage: "plus")
                        }
                        .disabled(catStore.selectedCat == nil)
                    }
                }
                .sheet(item: $editing) { target in
                    switch target {
                    case .new(let catId):
                        VomitEditorView(catId: catId, vomit: nil) { saved in showNew(saved) } onDelete: { _ in }
                    case .existing(let vomit):
                        VomitEditorView(catId: vomit.catId, vomit: vomit) { saved in upsert(saved) } onDelete: { id in
                            vomits.removeAll { $0.id == id }
                        }
                    }
                }
                // Not selectedCatId: that is restored at launch, before the cats have loaded.
                .task(id: catStore.selectedCat?.id) { await load() }
                .onChange(of: scenePhase) { _, phase in
                    // It may be a new day, or another parent may have logged something.
                    if phase == .active, loadedCatId != nil { Task { await load() } }
                }
        }
    }

    @ViewBuilder
    private var content: some View {
        if catStore.selectedCat == nil {
            if !catStore.loaded && catStore.loading {
                ProgressView()
            } else {
                ContentUnavailableView(
                    "No cat selected",
                    systemImage: "pawprint",
                    description: Text("Add a cat in the Cats tab first.")
                )
            }
        } else if loadedCatId != catStore.selectedCatId {
            if let error, !loading {
                ContentUnavailableView {
                    Label("Couldn't load vomits", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(error)
                } actions: {
                    Button("Try again") { Task { await load() } }
                }
            } else {
                ProgressView()
            }
        } else {
            List {
                if let error {
                    Text(error).foregroundStyle(.red)
                }
                Section {
                    VomitCalendar(vomits: vomits, freeDays: freeDays, savingDay: savingDay) { day in
                        Task { await toggleFreeDay(day) }
                    }
                    .id(loadedCatId)
                } footer: {
                    Text("Tap a past day to mark it as no vomit, or to undo it.")
                }
                Section("Log") {
                    if vomits.isEmpty {
                        Text("No vomits logged yet").foregroundStyle(.secondary)
                    }
                    ForEach(vomits) { vomit in
                        Button {
                            editing = .existing(vomit)
                        } label: {
                            VomitRow(vomit: vomit)
                        }
                        .tint(.primary)
                    }
                    .onDelete { offsets in
                        let doomed = offsets.map { vomits[$0] }
                        Task { for vomit in doomed { await delete(vomit) } }
                    }
                }
            }
            .refreshable { await load() }
        }
    }

    private func load() async {
        guard let cat = catStore.selectedCat else {
            vomits = []
            freeDays = []
            loadedCatId = nil
            return
        }
        loading = true
        defer { loading = false }
        do {
            async let vomitsRequest = api.vomits(catId: cat.id)
            async let daysRequest = api.vomitFreeDays(catId: cat.id)
            let (loadedVomits, loadedDays) = try await (vomitsRequest, daysRequest)
            // The selected cat may have changed while this was loading.
            guard cat.id == catStore.selectedCatId else { return }
            vomits = loadedVomits
            freeDays = Set(loadedDays)
            loadedCatId = cat.id
            error = nil
        } catch {
            // A cancelled load has been replaced by a newer one, or the view has gone.
            guard !Task.isCancelled, cat.id == catStore.selectedCatId else { return }
            self.error = error.localizedDescription
        }
    }

    /// Marks a day as having no vomit, or puts it back to "not recorded".
    private func toggleFreeDay(_ day: String) async {
        guard savingDay == nil, let catId = loadedCatId else { return }
        savingDay = day
        defer { savingDay = nil }
        let remove = freeDays.contains(day)
        do {
            if remove {
                try await api.deleteVomitFreeDay(catId: catId, day: day)
            } else {
                try await api.addVomitFreeDay(catId: catId, day: day)
            }
            error = nil
            guard catId == loadedCatId else { return }
            if remove { freeDays.remove(day) } else { freeDays.insert(day) }
        } catch {
            self.error = error.localizedDescription
        }
    }

    /// Shows a new log, switching to its cat if another one was picked in the editor.
    private func showNew(_ vomit: Vomit) {
        if vomit.catId == catStore.selectedCatId {
            upsert(vomit)
        } else {
            // Changing the selection loads that cat's list, including this log.
            catStore.selectedCatId = vomit.catId
        }
    }

    private func upsert(_ vomit: Vomit) {
        guard vomit.catId == catStore.selectedCatId else { return }
        vomits.removeAll { $0.id == vomit.id }
        vomits.append(vomit)
        vomits.sort { $0.timestamp > $1.timestamp }
    }

    private func delete(_ vomit: Vomit) async {
        do {
            try await api.deleteVomit(id: vomit.id)
            vomits.removeAll { $0.id == vomit.id }
        } catch {
            self.error = error.localizedDescription
        }
    }
}

private struct VomitRow: View {
    let vomit: Vomit

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(vomit.timestamp.formatted(date: .abbreviated, time: .shortened))
                    .font(.subheadline.weight(.semibold))
                if let notes = vomit.notes {
                    Text(notes).font(.footnote).lineLimit(2)
                }
            }
            Spacer()
            if !vomit.photoIds.isEmpty {
                Label("\(vomit.photoIds.count)", systemImage: "photo")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .contentShape(Rectangle())
    }
}
