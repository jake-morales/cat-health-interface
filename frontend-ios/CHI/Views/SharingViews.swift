import SwiftUI

// Shared management of cats (docs/shared-cats.md): who manages a cat, the invites sent for it,
// and the invites the signed-in user has received.

/// "Managed by" and "Invites" sections for the cat editor. Changes apply right away, not on Save.
struct CatSharingSections: View {
    let cat: Cat
    /// Called after the signed-in user removes themselves: the cat is no longer theirs.
    let onLeft: () -> Void

    @Environment(APIClient.self) private var api
    @Environment(Session.self) private var session

    @State private var members: [CatMember]?
    @State private var invites: [SentInvite]?
    @State private var error: String?
    @State private var busy = false

    @State private var showingInviteAlert = false
    @State private var inviteEmail = ""
    @State private var sentTo: String?
    @State private var pendingRemoval: CatMember?

    init(cat: Cat, onLeft: @escaping () -> Void) {
        self.cat = cat
        self.onLeft = onLeft
    }

    var body: some View {
        // Sections inside a Form: the alert, dialog and loading hang off the first one only
        // (modifiers on a Group would be applied to each section separately).
        membersSection
            .alert("Add a parent", isPresented: $showingInviteAlert) {
                TextField("Email", text: $inviteEmail)
                    .keyboardType(.emailAddress)
                    .textContentType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button("Send invite") { Task { await sendInvite() } }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("They can help manage \(cat.name) once they accept.")
            }
            .confirmationDialog(
                removalTitle,
                isPresented: Binding(get: { pendingRemoval != nil }, set: { if !$0 { pendingRemoval = nil } }),
                titleVisibility: .visible,
                presenting: pendingRemoval
            ) { member in
                Button(isMe(member) ? "Leave" : "Remove", role: .destructive) {
                    Task { await remove(member) }
                }
            } message: { member in
                if isMe(member) {
                    Text("\(cat.name) will no longer appear in your account. The other parents keep it.")
                } else {
                    Text("\(member.email) will no longer be able to see or manage \(cat.name).")
                }
            }
            .task { await load() }
        invitesSection
    }

    private var membersSection: some View {
        Section {
            if let members {
                ForEach(members) { member in
                    memberRow(member, canRemove: members.count > 1)
                }
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
            Button {
                inviteEmail = ""
                showingInviteAlert = true
            } label: {
                Label("Add parent", systemImage: "person.badge.plus")
            }
            .disabled(busy)
        } header: {
            Text("Managed by")
        } footer: {
            VStack(alignment: .leading, spacing: 4) {
                if let sentTo {
                    Text("Invite sent to \(sentTo).").foregroundStyle(.green)
                }
                if let error {
                    Text(error).foregroundStyle(.red)
                }
                Text("Every parent can see and change \(cat.name)'s details, photos and logs. Changes here apply right away.")
            }
        }
    }

    private var invitesSection: some View {
        Section("Invites") {
            if let invites {
                if invites.isEmpty {
                    Text("No invites. Use Add parent to invite someone.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(invites) { invite in
                        inviteRow(invite)
                    }
                }
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
        }
    }

    // MARK: Rows

    private func memberRow(_ member: CatMember, canRemove: Bool) -> some View {
        HStack {
            Text(member.email).lineLimit(1).truncationMode(.middle)
            if isMe(member) {
                Text("(you)").foregroundStyle(.secondary)
            }
            Spacer()
            if canRemove {
                Button(isMe(member) ? "Leave" : "Remove", role: .destructive) {
                    pendingRemoval = member
                }
                .buttonStyle(.borderless)
                .font(.subheadline)
                .disabled(busy)
            }
        }
    }

    private func inviteRow(_ invite: SentInvite) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(invite.email).lineLimit(1).truncationMode(.middle)
                if let invitedBy = invite.invitedBy {
                    Text("Invited by \(invitedBy)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            Spacer()
            InviteStatusBadge(status: invite.status)
            Button(invite.status == .pending ? "Revoke" : "Dismiss", role: invite.status == .pending ? .destructive : nil) {
                Task { await deleteInvite(invite) }
            }
            .buttonStyle(.borderless)
            .font(.subheadline)
            .disabled(busy)
        }
    }

    // MARK: Actions

    private func isMe(_ member: CatMember) -> Bool { member.userId == session.userId }

    private var removalTitle: String {
        guard let member = pendingRemoval else { return "" }
        return isMe(member) ? "Leave \(cat.name)?" : "Remove \(member.email)?"
    }

    private func load() async {
        do {
            async let loadedMembers = api.catMembers(catId: cat.id)
            async let loadedInvites = api.sentInvites(catId: cat.id)
            let (newMembers, newInvites) = try await (loadedMembers, loadedInvites)
            members = newMembers
            invites = newInvites
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func sendInvite() async {
        let email = inviteEmail.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !email.isEmpty else { return }
        await perform {
            _ = try await api.sendInvite(catId: cat.id, email: email)
            // Shown whether or not the address has an account: the server doesn't say.
            sentTo = email
        }
    }

    private func remove(_ member: CatMember) async {
        guard isMe(member) else {
            await perform { try await api.removeCatMember(catId: cat.id, userId: member.userId) }
            return
        }
        // Leaving: there's nothing left to reload (the cat is no longer this user's).
        busy = true
        error = nil
        defer { busy = false }
        do {
            try await api.removeCatMember(catId: cat.id, userId: member.userId)
            onLeft()
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func deleteInvite(_ invite: SentInvite) async {
        await perform {
            try await api.deleteSentInvite(catId: cat.id, inviteId: invite.id)
        }
    }

    /// Runs an action, then reloads the members and invites.
    private func perform(_ action: () async throws -> Void) async {
        busy = true
        error = nil
        sentTo = nil
        defer { busy = false }
        do {
            try await action()
        } catch {
            self.error = error.localizedDescription
            return
        }
        await load()
    }
}

private struct InviteStatusBadge: View {
    let status: SentInvite.Status

    var body: some View {
        Text(status == .pending ? "Pending" : "Declined")
            .font(.caption.weight(.medium))
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .foregroundStyle(status == .pending ? Color.orange : Color.red)
            .background((status == .pending ? Color.orange : Color.red).opacity(0.12), in: Capsule())
    }
}

/// Red circle with a count, e.g. pending invites.
struct CountBadge: View {
    let count: Int

    var body: some View {
        Text(count > 99 ? "99+" : "\(count)")
            .font(.caption2.weight(.bold))
            .foregroundStyle(.white)
            .padding(.horizontal, 6)
            .frame(minWidth: 20, minHeight: 20)
            .background(Color.red, in: Capsule())
            .accessibilityLabel("\(count) pending invite\(count == 1 ? "" : "s")")
    }
}

/// Invites from other parents to help manage their cats, with Accept and Decline. Shown at the
/// top of Settings > Cats while there are any.
struct ReceivedInvitesSection: View {
    @Environment(APIClient.self) private var api
    @Environment(CatStore.self) private var catStore

    @State private var busyId: String?
    @State private var error: String?

    var body: some View {
        Section {
            ForEach(catStore.receivedInvites) { invite in
                VStack(alignment: .leading, spacing: 8) {
                    Text("\(Text(invite.invitedBy ?? "A parent").bold()) invited you to help manage \(Text(invite.catName).bold()).")
                    HStack {
                        Spacer()
                        Button("Decline") { Task { await respond(invite, accept: false) } }
                            .buttonStyle(.bordered)
                        Button("Accept") { Task { await respond(invite, accept: true) } }
                            .buttonStyle(.borderedProminent)
                    }
                    .disabled(busyId != nil)
                }
                .padding(.vertical, 4)
            }
        } header: {
            HStack(spacing: 6) {
                Text("Invites")
                CountBadge(count: catStore.receivedInvites.count)
            }
        } footer: {
            if let error {
                Text(error).foregroundStyle(.red)
            }
        }
    }

    private func respond(_ invite: ReceivedInvite, accept: Bool) async {
        busyId = invite.id
        error = nil
        defer { busyId = nil }
        do {
            if accept {
                try await api.acceptInvite(id: invite.id)
                await catStore.refresh()
                if catStore.selectedCat == nil { catStore.selectedCatId = invite.catId }
            } else {
                try await api.declineInvite(id: invite.id)
            }
        } catch {
            // e.g. the invite was revoked meanwhile.
            self.error = error.localizedDescription
        }
        await catStore.refreshInvites()
    }
}
