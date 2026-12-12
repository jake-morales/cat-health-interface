import { useCallback, useEffect, useState } from "react";
import { getUserId } from "~/lib/auth";
import type { Cat } from "~/lib/cat-context";
import { errorDetail } from "~/lib/photos";
import {
  type CatMember,
  type SentInvite,
  deleteSentInvite,
  fetchCatMembers,
  fetchSentInvites,
  removeCatMember,
  sendInvite,
} from "~/lib/sharing";

class UnauthorizedError extends Error {}

function check(res: Response): Response {
  if (res.status === 401) throw new UnauthorizedError();
  return res;
}

const CONNECTION_ERROR = "Could not connect to the server";

/**
 * Who manages a cat ("Managed by", with adding and removing parents) and the invites sent
 * for it ("Invites", with revoking pending ones and dismissing declined ones).
 * Shown while editing a cat in Settings. Changes apply immediately, not on Save.
 */
export function CatSharing({
  cat,
  onUnauthorized,
  onLeft,
}: {
  cat: Cat;
  onUnauthorized: () => void;
  /** Called after the current user removes themselves; the cat is no longer theirs. */
  onLeft: () => void;
}) {
  const me = getUserId();
  const [members, setMembers] = useState<CatMember[] | null>(null);
  const [invites, setInvites] = useState<SentInvite[] | null>(null);
  const [loadError, setLoadError] = useState<string | null>(null);

  const load = useCallback(async () => {
    try {
      const [membersRes, invitesRes] = await Promise.all([fetchCatMembers(cat.id), fetchSentInvites(cat.id)]);
      check(membersRes);
      check(invitesRes);
      if (!membersRes.ok || !invitesRes.ok) {
        setLoadError("Couldn't load who manages this cat");
        return;
      }
      setMembers(await membersRes.json());
      setInvites(await invitesRes.json());
      setLoadError(null);
    } catch (err) {
      if (err instanceof UnauthorizedError) onUnauthorized();
      else setLoadError(CONNECTION_ERROR);
    }
  }, [cat.id, onUnauthorized]);

  useEffect(() => {
    load();
  }, [load]);

  /** Runs an action; returns an error message for the caller to show, or null. */
  async function run(action: () => Promise<Response>, fallback: string): Promise<string | null> {
    try {
      const res = check(await action());
      if (!res.ok) return await errorDetail(res, fallback);
      return null;
    } catch (err) {
      if (err instanceof UnauthorizedError) {
        onUnauthorized();
        return null;
      }
      return CONNECTION_ERROR;
    }
  }

  return (
    <div className="space-y-5 border-t border-gray-100 pt-4">
      {loadError && <p className="text-xs text-red-600">{loadError}</p>}
      <ManagedBy
        cat={cat}
        me={me}
        members={members}
        run={run}
        onChanged={load}
        onLeft={onLeft}
      />
      <SentInvites cat={cat} invites={invites} run={run} onChanged={load} />
    </div>
  );
}

type Run = (action: () => Promise<Response>, fallback: string) => Promise<string | null>;

function ManagedBy({
  cat,
  me,
  members,
  run,
  onChanged,
  onLeft,
}: {
  cat: Cat;
  me: string | null;
  members: CatMember[] | null;
  run: Run;
  onChanged: () => Promise<void>;
  onLeft: () => void;
}) {
  const [confirmingId, setConfirmingId] = useState<string | null>(null);
  const [removingId, setRemovingId] = useState<string | null>(null);
  const [removeError, setRemoveError] = useState<string | null>(null);

  const [adding, setAdding] = useState(false);
  const [email, setEmail] = useState("");
  const [sending, setSending] = useState(false);
  const [inviteError, setInviteError] = useState<string | null>(null);
  const [sentTo, setSentTo] = useState<string | null>(null);

  async function handleRemove(member: CatMember) {
    setRemovingId(member.user_id);
    setRemoveError(null);
    const error = await run(() => removeCatMember(cat.id, member.user_id), "Couldn't remove that parent");
    setRemovingId(null);
    setConfirmingId(null);
    if (error) {
      setRemoveError(error);
      return;
    }
    if (member.user_id === me) onLeft();
    else await onChanged();
  }

  async function handleInvite(e: React.FormEvent) {
    e.preventDefault();
    setSending(true);
    setInviteError(null);
    setSentTo(null);
    const address = email.trim();
    const error = await run(() => sendInvite(cat.id, address), "Couldn't send the invite");
    setSending(false);
    if (error) {
      setInviteError(error);
      return;
    }
    // Shown whether or not the address has an account: the server doesn't say.
    setSentTo(address);
    setEmail("");
    setAdding(false);
    await onChanged();
  }

  const onlyParent = members !== null && members.length <= 1;

  return (
    <section>
      <div className="flex items-center justify-between mb-2">
        <h4 className="text-xs font-semibold uppercase tracking-wide text-gray-500">Managed by</h4>
        {!adding && (
          <button
            type="button"
            onClick={() => {
              setAdding(true);
              setSentTo(null);
              setInviteError(null);
            }}
            className="text-sm text-indigo-600 hover:text-indigo-800 font-medium transition-colors"
          >
            + Add parent
          </button>
        )}
      </div>

      {members === null ? (
        <p className="text-sm text-gray-400">Loading…</p>
      ) : (
        <ul className="divide-y divide-gray-100 rounded-lg border border-gray-200">
          {members.map((member) => {
            const isMe = member.user_id === me;
            return (
              <li key={member.user_id} className="flex items-center gap-3 px-3 py-2 text-sm">
                <span className="flex-1 min-w-0 truncate text-gray-800">
                  {member.email}
                  {isMe && <span className="text-gray-400"> (you)</span>}
                </span>
                {!onlyParent &&
                  (confirmingId === member.user_id ? (
                    <span className="flex items-center gap-2 shrink-0">
                      <span className="text-gray-500">
                        {isMe ? `Leave ${cat.name}?` : "Remove?"}
                      </span>
                      <button
                        type="button"
                        onClick={() => handleRemove(member)}
                        disabled={removingId !== null}
                        className="text-red-600 hover:text-red-800 font-medium disabled:opacity-40"
                      >
                        {removingId === member.user_id ? "Removing…" : "Yes"}
                      </button>
                      <button
                        type="button"
                        onClick={() => setConfirmingId(null)}
                        className="text-gray-500 hover:text-gray-700"
                      >
                        No
                      </button>
                    </span>
                  ) : (
                    <button
                      type="button"
                      onClick={() => {
                        setConfirmingId(member.user_id);
                        setRemoveError(null);
                      }}
                      className="text-gray-500 hover:text-red-600 transition-colors shrink-0"
                    >
                      {isMe ? "Leave" : "Remove"}
                    </button>
                  ))}
              </li>
            );
          })}
        </ul>
      )}
      {removeError && <p className="mt-1 text-xs text-red-600">{removeError}</p>}

      {adding && (
        <form onSubmit={handleInvite} className="mt-3 space-y-2">
          <label className="block text-xs font-medium text-gray-600">Parent's email</label>
          <div className="flex gap-2">
            <input
              type="email"
              value={email}
              onChange={(e) => setEmail(e.target.value)}
              required
              autoFocus
              placeholder="name@example.com"
              className="flex-1 min-w-0 border border-gray-300 rounded-lg px-3 py-1.5 text-sm bg-white text-gray-900 focus:outline-none focus:ring-2 focus:ring-indigo-500"
            />
            <button
              type="submit"
              disabled={sending}
              className="px-3 py-1.5 bg-indigo-600 text-white text-sm font-medium rounded-lg hover:bg-indigo-700 transition-colors disabled:opacity-50 shrink-0"
            >
              {sending ? "Sending…" : "Send invite"}
            </button>
            <button
              type="button"
              onClick={() => {
                setAdding(false);
                setEmail("");
                setInviteError(null);
              }}
              className="px-2 py-1.5 text-sm text-gray-500 hover:text-gray-700 transition-colors shrink-0"
            >
              Cancel
            </button>
          </div>
          <p className="text-xs text-gray-400">
            They'll be able to see and change {cat.name}'s details, photos and logs once they accept.
          </p>
          {inviteError && <p className="text-xs text-red-600">{inviteError}</p>}
        </form>
      )}
      {sentTo && (
        <p className="mt-2 text-sm text-green-700" role="status">
          Invite sent to {sentTo}.
        </p>
      )}
    </section>
  );
}

const STATUS_STYLES: Record<SentInvite["status"], string> = {
  pending: "bg-amber-50 text-amber-700 border-amber-200",
  declined: "bg-red-50 text-red-700 border-red-200",
};

function SentInvites({
  cat,
  invites,
  run,
  onChanged,
}: {
  cat: Cat;
  invites: SentInvite[] | null;
  run: Run;
  onChanged: () => Promise<void>;
}) {
  const [busyId, setBusyId] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);

  async function handleDelete(invite: SentInvite) {
    setBusyId(invite.id);
    setError(null);
    const message = await run(
      () => deleteSentInvite(cat.id, invite.id),
      invite.status === "pending" ? "Couldn't revoke the invite" : "Couldn't dismiss the invite",
    );
    if (message) setError(message);
    await onChanged();
    setBusyId(null);
  }

  return (
    <section>
      <h4 className="text-xs font-semibold uppercase tracking-wide text-gray-500 mb-2">Invites</h4>
      {invites === null ? (
        <p className="text-sm text-gray-400">Loading…</p>
      ) : invites.length === 0 ? (
        <p className="text-sm text-gray-400">No invites. Use “Add parent” to invite someone.</p>
      ) : (
        <ul className="divide-y divide-gray-100 rounded-lg border border-gray-200">
          {invites.map((invite) => (
            <li key={invite.id} className="flex items-center gap-3 px-3 py-2 text-sm">
              <div className="flex-1 min-w-0">
                <p className="truncate text-gray-800">{invite.email}</p>
                {invite.invited_by && (
                  <p className="truncate text-xs text-gray-400">Invited by {invite.invited_by}</p>
                )}
              </div>
              <span
                className={`shrink-0 rounded-full border px-2 py-0.5 text-xs font-medium ${STATUS_STYLES[invite.status]}`}
              >
                {invite.status === "pending" ? "Pending" : "Declined"}
              </span>
              <button
                type="button"
                onClick={() => handleDelete(invite)}
                disabled={busyId === invite.id}
                className="text-gray-500 hover:text-red-600 transition-colors disabled:opacity-40 shrink-0"
              >
                {invite.status === "pending"
                  ? busyId === invite.id
                    ? "Revoking…"
                    : "Revoke"
                  : busyId === invite.id
                    ? "Dismissing…"
                    : "Dismiss"}
              </button>
            </li>
          ))}
        </ul>
      )}
      {error && <p className="mt-1 text-xs text-red-600">{error}</p>}
    </section>
  );
}
