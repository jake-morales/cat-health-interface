import { useState } from "react";
import { useCats } from "~/lib/cat-context";
import { errorDetail } from "~/lib/photos";
import { type ReceivedInvite, respondToInvite } from "~/lib/sharing";

/** Red circle with a count, e.g. pending invites. Renders nothing for zero. */
export function CountBadge({ count, className = "" }: { count: number; className?: string }) {
  if (count <= 0) return null;
  return (
    <span
      className={`inline-flex min-w-5 h-5 items-center justify-center rounded-full bg-red-600 px-1.5 text-xs font-semibold leading-none text-white ${className}`}
      aria-label={`${count} pending invite${count === 1 ? "" : "s"}`}
    >
      {count > 99 ? "99+" : count}
    </span>
  );
}

/**
 * Invites from other parents to help manage their cats, with Accept / Decline.
 * Shown in Settings, under Cats.
 */
export function ReceivedInvites({ onUnauthorized }: { onUnauthorized: () => void }) {
  const { receivedInvites, refreshInvites, refreshCats, setSelectedCat, cats } = useCats();
  const [busyId, setBusyId] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);

  async function respond(invite: ReceivedInvite, answer: "accept" | "decline") {
    setBusyId(invite.id);
    setError(null);
    try {
      const res = await respondToInvite(invite.id, answer);
      if (res.status === 401) {
        onUnauthorized();
        return;
      }
      if (!res.ok) {
        // e.g. the invite was revoked meanwhile.
        setError(await errorDetail(res, "Couldn't answer the invite"));
      } else if (answer === "accept") {
        await refreshCats();
        // With no cat selected yet, start with the one just joined.
        if (cats.length === 0) setSelectedCat(invite.cat_id);
      }
    } catch {
      setError("Could not connect to the server");
    } finally {
      await refreshInvites();
      setBusyId(null);
    }
  }

  return (
    <div className="bg-white border border-gray-200 rounded-2xl p-4">
      <div className="flex items-center gap-2 mb-2">
        <h3 className="text-sm font-semibold text-gray-900">Invites</h3>
        <CountBadge count={receivedInvites.length} />
      </div>
      {receivedInvites.length === 0 ? (
        <p className="text-sm text-gray-400">
          No invites. When another parent invites you to help manage their cat, it shows up here.
        </p>
      ) : (
        <ul className="space-y-2">
          {receivedInvites.map((invite) => (
            <li
              key={invite.id}
              className="flex flex-wrap items-center gap-3 rounded-lg border border-gray-200 px-3 py-2 text-sm"
            >
              <p className="flex-1 min-w-48 text-gray-700">
                <span className="font-medium text-gray-900">{invite.invited_by ?? "A parent"}</span> invited
                you to help manage <span className="font-medium text-gray-900">{invite.cat_name}</span>.
              </p>
              <div className="flex gap-2 shrink-0">
                <button
                  type="button"
                  onClick={() => respond(invite, "decline")}
                  disabled={busyId !== null}
                  className="px-3 py-1 rounded-lg border border-gray-300 text-gray-600 hover:bg-gray-50 transition-colors disabled:opacity-40"
                >
                  Decline
                </button>
                <button
                  type="button"
                  onClick={() => respond(invite, "accept")}
                  disabled={busyId !== null}
                  className="px-3 py-1 rounded-lg bg-indigo-600 text-white font-medium hover:bg-indigo-700 transition-colors disabled:opacity-40"
                >
                  {busyId === invite.id ? "…" : "Accept"}
                </button>
              </div>
            </li>
          ))}
        </ul>
      )}
      {error && <p className="mt-2 text-xs text-red-600">{error}</p>}
    </div>
  );
}
