# Shared management of cats

A cat in CHI can have more than one **parent**. Every parent of a cat manages it equally: they
see and edit its details and profile photo, view and log poops, and add or delete photos. This
lets a household (partners, roommates, a pet sitter) keep one shared record for each cat instead
of separate copies.

A parent brings in another parent by **inviting them by email**. The invited person accepts or
declines from their own account.

## The flow

The steps below are for the web app. The iOS app has the same screens, in slightly different
places; see [On iOS](#on-ios).

### Parent 1: inviting someone

1. Go to **Settings → Cats** and click **Edit** on the cat.
2. Under the cat's details, **Managed by** lists everyone who manages the cat. You're marked
   "(you)".
3. Click **+ Add parent**, enter the other parent's email and click **Send invite**.
4. The page says **"Invite sent to …"**. It always says this, whether or not an account exists
   for that email (see [Privacy](#privacy-no-account-enumeration)).
5. The invite appears in the cat's **Invites** section, below Managed by, with its status:
   - **Pending**: not answered yet. **Revoke** withdraws it.
   - **Declined**: the person turned it down. **Dismiss** clears it from the list.

   Once accepted, the invite leaves this list and the person appears under **Managed by**.

Invites are per cat, not per inviter: every parent of the cat sees all of its invites, with who
sent each one, and any of them can revoke or dismiss them.

### Parent 2: answering an invite

1. A red badge with the number of pending invites appears on **Settings** in the sidebar.
2. In **Settings → Cats**, the **Invites** box shows each invite, for example
   *"parent1@example.com invited you to help manage Mochi."*, and the same red count.
3. **Accept** adds the cat to your cats right away. **Decline** removes the invite from your
   list. The inviting parents see it as *Declined*.

An invite is addressed to an email, not an account. If nobody has an account with that email,
the invite stays pending. If someone later signs up with that email, they see it.

### Removing a parent

Under **Managed by**, any parent can **Remove** any other parent, after a confirmation. You can
also remove yourself with **Leave**, and the cat disappears from your account. Everything you
logged stays with the cat.

A cat always keeps at least one parent: the last one can't be removed or leave, and deletes the
cat instead.

> **Note:** deleting a cat deletes it, with all its logs and photos, **for every parent**. To stop
> managing a shared cat without affecting the others, use **Leave**.

```mermaid
stateDiagram-v2
    [*] --> Pending: a parent sends an invite
    Pending --> Member: invitee accepts
    Pending --> Declined: invitee declines
    Pending --> [*]: a parent revokes it
    Declined --> [*]: a parent dismisses it
    Declined --> Pending: a parent invites the same email again
    Member --> [*]: removed by a parent, or leaves
```

### On iOS

- **Inviting and managing parents:** in the **Cats** tab, tap a cat. Its edit sheet has the
  same **Managed by** section (with **Add parent**, **Remove** and **Leave**) and the same
  **Invites** section (Pending / Declined, with **Revoke** / **Dismiss**). These apply right away,
  not when you tap Save.
- **Answering invites:** the **Cats** tab shows a red badge with the number of pending invites,
  and an **Invites** section at the top of its list with **Accept** and **Decline**. The app checks
  for new invites whenever it comes to the foreground, and on pull to refresh.

The iOS app has no Cats area inside Settings; its Cats tab plays that role.

## Privacy: no account enumeration

Sending an invite must not reveal whether someone has a CHI account. So the server never looks
up accounts when an invite is sent. It stores the invite against the (lower-cased) email and
returns the same response, the same status and the same timing for any address. Each user only
sees invites addressed to their own email, when they ask for them.

The only email the server refuses is one belonging to someone who already manages the cat. That
reveals nothing, because the parents can already see each other's emails under Managed by.

There is also a cap of 20 pending invites per cat, so the invite form can't be used to spam
addresses.

## How it works

### Data model

| Table | Purpose |
| --- | --- |
| `cat_members` | One row per (cat, user) who manages the cat. **This decides access**: every cat, poop and photo query filters on it (`app/access.py`). |
| `cat_invites` | Invites: `cat_id`, `inviter_id`, `invitee_email`, `status` (`pending` / `declined`), timestamps. At most one pending invite per cat and email. Accepting deletes the invite and adds a `cat_members` row. |

`owner_id` on `cats`, `poops` and `photos` now only records who created the row. It no longer
controls access. Cats created before shared management existed are given their creator as
their only member when the backend starts.

### API

All endpoints need a logged-in user. A user who doesn't manage the cat gets `404`, the same as
for a cat that doesn't exist.

| Endpoint | Who | What |
| --- | --- | --- |
| `GET /cats/{id}/members` | parents | List the parents: `[{user_id, email}]` |
| `DELETE /cats/{id}/members/{user_id}` | parents | Remove a parent, or yourself. `400` for the last one. |
| `GET /cats/{id}/invites` | parents | Pending and declined invites, with `invited_by` |
| `POST /cats/{id}/invites` `{email}` | parents | Send an invite. `201` with the invite for any email. Repeating it returns the existing pending invite. |
| `DELETE /cats/{id}/invites/{invite_id}` | parents | Revoke a pending invite or dismiss a declined one |
| `GET /invites/` | invitee | Pending invites addressed to me: `[{id, cat_id, cat_name, invited_by, created_at}]` |
| `POST /invites/{id}/accept` | invitee | Become a parent of the cat |
| `POST /invites/{id}/decline` | invitee | Turn the invite down |

### Where the code is

- Backend: `backend/app/models/cat_member.py`, `backend/app/models/cat_invite.py`,
  `backend/app/access.py`, the sharing endpoints at the end of `backend/app/routers/cats.py`,
  and `backend/app/routers/invites.py`.
- Web: `frontend-web/app/lib/sharing.ts` (API calls), `components/cat-sharing.tsx` (Managed by
  and the cat's Invites, in the cat's edit form), `components/received-invites.tsx` (the invitee's
  Invites box and the red count badge). The received invites are loaded in `lib/cat-context.tsx`
  so the sidebar can show the badge.
- iOS: `frontend-ios/CHI/Views/SharingViews.swift` (`CatSharingSections` in the cat editor
  sheet, `ReceivedInvitesSection` at the top of the Cats tab), API calls in `Core/APIClient.swift`
  (the Sharing section), and `CatStore.receivedInvites` for the tab badge.
