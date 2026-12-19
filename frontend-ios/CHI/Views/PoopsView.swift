import SwiftUI

struct PoopsView: View {
    @Environment(APIClient.self) private var api
    @Environment(CatStore.self) private var catStore

    @State private var poops: [Poop] = []
    @State private var loading = false
    @State private var error: String?
    @State private var editing: EditorTarget?

    private enum EditorTarget: Identifiable {
        case new(catId: String)
        case existing(Poop)

        var id: String {
            switch self {
            case .new: "new"
            case .existing(let poop): poop.id
            }
        }
    }

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("Poops")
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) { CatPickerMenu() }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            if let cat = catStore.selectedCat { editing = .new(catId: cat.id) }
                        } label: {
                            Label("Log a poop", systemImage: "plus")
                        }
                        .disabled(catStore.selectedCat == nil)
                    }
                }
                .sheet(item: $editing) { target in
                    switch target {
                    case .new(let catId):
                        PoopEditorView(catId: catId, poop: nil) { saved in showNew(saved) } onDelete: { _ in }
                    case .existing(let poop):
                        PoopEditorView(catId: poop.catId, poop: poop) { saved in upsert(saved) } onDelete: { id in
                            poops.removeAll { $0.id == id }
                        }
                    }
                }
                // Not selectedCatId: that is restored at launch, before the cats have loaded.
                .task(id: catStore.selectedCat?.id) { await load() }
        }
    }

    @ViewBuilder
    private var content: some View {
        if catStore.selectedCat == nil {
            if !catStore.loaded && catStore.loading {
                ProgressView()
            } else {
                NoCatView()
            }
        } else if loading && poops.isEmpty {
            ProgressView()
        } else if poops.isEmpty {
            ContentUnavailableView {
                Label {
                    Text("No poops logged yet")
                } icon: {
                    // Unlike a symbol, an asset image doesn't scale with the label's font.
                    Image("LitterScoop").resizable().scaledToFit().frame(width: 56, height: 56)
                }
            } description: {
                if let error { Text(error) }
            } actions: {
                if let cat = catStore.selectedCat {
                    Button("Log a poop") { editing = .new(catId: cat.id) }
                        .buttonStyle(.borderedProminent)
                }
            }
            .refreshable { await load() }
        } else {
            List {
                if let error {
                    Text(error).foregroundStyle(.red)
                }
                Section("Hardness breakdown") {
                    HardnessBreakdown(poops: poops)
                }
                Section("Log") {
                    ForEach(poops) { poop in
                        Button {
                            editing = .existing(poop)
                        } label: {
                            PoopRow(poop: poop)
                        }
                        .tint(.primary)
                    }
                    .onDelete { offsets in
                        let doomed = offsets.map { poops[$0] }
                        Task { for poop in doomed { await delete(poop) } }
                    }
                }
            }
            .refreshable { await load() }
        }
    }

    private func load() async {
        guard let cat = catStore.selectedCat else {
            poops = []
            return
        }
        if poops.first.map({ $0.catId != cat.id }) ?? false { poops = [] }
        loading = true
        defer { loading = false }
        do {
            let loaded = try await api.poops(catId: cat.id)
            // The selected cat may have changed while this was loading.
            guard cat.id == catStore.selectedCatId else { return }
            poops = loaded
            error = nil
        } catch is CancellationError {
        } catch {
            self.error = error.localizedDescription
        }
    }

    /// Shows a new log, switching to its cat if another one was picked in the editor.
    private func showNew(_ poop: Poop) {
        if poop.catId == catStore.selectedCatId {
            upsert(poop)
        } else {
            // Changing the selection loads that cat's list, including this log.
            catStore.selectedCatId = poop.catId
        }
    }

    private func upsert(_ poop: Poop) {
        guard poop.catId == catStore.selectedCatId else { return }
        poops.removeAll { $0.id == poop.id }
        poops.append(poop)
        poops.sort { $0.timestamp > $1.timestamp }
    }

    private func delete(_ poop: Poop) async {
        do {
            try await api.deletePoop(id: poop.id)
            poops.removeAll { $0.id == poop.id }
        } catch {
            self.error = error.localizedDescription
        }
    }
}

private struct PoopRow: View {
    let poop: Poop

    var body: some View {
        let hardness = Hardness(rawValue: poop.hardness)
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 3)
                .fill(hardness?.color ?? .gray)
                .frame(width: 6, height: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(poop.timestamp.formatted(date: .abbreviated, time: .shortened))
                    .font(.subheadline.weight(.semibold))
                Text("Hardness: \(hardness?.label ?? "\(poop.hardness)")")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                if let notes = poop.notes {
                    Text(notes).font(.footnote).lineLimit(2)
                }
            }
            Spacer()
            if !poop.photoIds.isEmpty {
                Label("\(poop.photoIds.count)", systemImage: "photo")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .contentShape(Rectangle())
    }
}

private struct HardnessBreakdown: View {
    let poops: [Poop]

    var body: some View {
        let total = poops.count
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Hardness.allCases) { hardness in
                let count = poops.filter { $0.hardness == hardness.rawValue }.count
                if count > 0 {
                    let fraction = Double(count) / Double(total)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(hardness.label).font(.footnote)
                            Spacer()
                            Text("\(count) (\(Int((fraction * 100).rounded()))%)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color(.systemGray5))
                                Capsule().fill(hardness.color).frame(width: geo.size.width * fraction)
                            }
                        }
                        .frame(height: 8)
                    }
                }
            }
        }
        .padding(.vertical, 4)
    }
}

/// Toolbar menu for switching the selected cat.
struct CatPickerMenu: View {
    @Environment(CatStore.self) private var catStore

    var body: some View {
        @Bindable var catStore = catStore
        if !catStore.cats.isEmpty {
            Menu {
                Picker("Cat", selection: $catStore.selectedCatId) {
                    ForEach(catStore.cats) { cat in
                        Text(cat.name).tag(Optional(cat.id))
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    CatAvatar(cat: catStore.selectedCat, size: 28)
                    Text(catStore.selectedCat?.name ?? "Select a cat")
                        .font(.subheadline.weight(.medium))
                        .lineLimit(1)
                    Image(systemName: "chevron.down")
                        .font(.caption2.weight(.semibold))
                }
                .foregroundStyle(.primary)
            }
        }
    }
}
