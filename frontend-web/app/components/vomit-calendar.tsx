import { useEffect, useState } from "react";
import { useNavigate } from "react-router";
import { API_BASE, clearAuth, getToken } from "~/lib/auth";
import { toLocalDatetimeValue } from "~/lib/logs";
import { errorDetail } from "~/lib/photos";

/** "YYYY-MM-DD" in the browser's time zone. */
function dayKey(date: Date) {
  return toLocalDatetimeValue(date).slice(0, 10);
}

function daysUrl(catId: string, day = "") {
  return `${API_BASE}/cats/${catId}/vomit-free-days/${day}`;
}

const WEEKDAYS = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];

/**
 * Month calendar of vomited, confirmed vomit-free and unrecorded days, with a button for today.
 * A vomit log always wins over a "no vomit" confirmation for the same day.
 * Render it with key={catId} so nothing carries over between cats.
 */
export function VomitCalendar({ catId, vomits }: { catId: string; vomits: { timestamp: string }[] }) {
  const navigate = useNavigate();
  const [freeDays, setFreeDays] = useState<Set<string> | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [savingDay, setSavingDay] = useState<string | null>(null);
  const [month, setMonth] = useState(() => {
    const now = new Date();
    return new Date(now.getFullYear(), now.getMonth(), 1);
  });

  function signOut() {
    clearAuth();
    navigate("/login");
  }

  useEffect(() => {
    let cancelled = false;
    (async () => {
      try {
        const res = await fetch(daysUrl(catId), { headers: { Authorization: `Bearer ${getToken()}` } });
        if (cancelled) return;
        if (res.status === 401) return signOut();
        if (!res.ok) throw new Error();
        const days: string[] = await res.json();
        if (!cancelled) setFreeDays(new Set(days));
      } catch {
        if (!cancelled) setError("Could not load no-vomit days");
      }
    })();
    return () => {
      cancelled = true;
    };
  }, [catId]);

  const vomitCounts = new Map<string, number>();
  for (const vomit of vomits) {
    const key = dayKey(new Date(vomit.timestamp));
    vomitCounts.set(key, (vomitCounts.get(key) ?? 0) + 1);
  }

  async function toggle(day: string) {
    if (!freeDays || savingDay) return;
    const remove = freeDays.has(day);
    setSavingDay(day);
    setError(null);
    try {
      const res = await fetch(daysUrl(catId, day), {
        method: remove ? "DELETE" : "PUT",
        headers: { Authorization: `Bearer ${getToken()}` },
      });
      if (res.status === 401) return signOut();
      if (!res.ok) {
        setError(await errorDetail(res, "Failed to save"));
        return;
      }
      setFreeDays((prev) => {
        const next = new Set(prev);
        if (remove) next.delete(day);
        else next.add(day);
        return next;
      });
    } catch {
      setError("Could not connect to the server");
    } finally {
      setSavingDay(null);
    }
  }

  if (!freeDays) {
    return error ? <p className="text-sm text-red-600">{error}</p> : null;
  }

  const now = new Date();
  const today = dayKey(now);
  const vomitedToday = vomitCounts.has(today);
  const todayFree = !vomitedToday && freeDays.has(today);
  const isCurrentMonth = month.getFullYear() === now.getFullYear() && month.getMonth() === now.getMonth();
  const dayCount = new Date(month.getFullYear(), month.getMonth() + 1, 0).getDate();
  const navButton =
    "w-9 h-9 rounded-lg text-gray-600 hover:bg-gray-100 transition-colors disabled:opacity-30 disabled:hover:bg-transparent";

  return (
    <section className="bg-white border border-gray-200 rounded-2xl p-5 space-y-4">
      {vomitedToday ? (
        <p className="text-sm text-gray-700">A vomit is logged for today.</p>
      ) : (
        <button
          type="button"
          onClick={() => toggle(dayKey(new Date()))}
          disabled={savingDay !== null}
          aria-pressed={todayFree}
          className={`w-full py-2.5 font-medium rounded-lg border transition-colors disabled:opacity-50 ${
            todayFree
              ? "bg-green-50 border-green-600 text-green-800 hover:bg-green-100"
              : "bg-white border-gray-300 text-gray-900 hover:bg-gray-50"
          }`}
        >
          {todayFree ? "✓ No vomit today (undo)" : "No vomit today"}
        </button>
      )}

      <div>
        <div className="flex items-center justify-between mb-2">
          <h2 className="text-base font-semibold text-gray-900" aria-live="polite">
            {month.toLocaleDateString(undefined, { month: "long", year: "numeric" })}
          </h2>
          <div>
            <button
              type="button"
              aria-label="Previous month"
              className={navButton}
              onClick={() => setMonth(new Date(month.getFullYear(), month.getMonth() - 1, 1))}
            >
              ‹
            </button>
            <button
              type="button"
              aria-label="Next month"
              className={navButton}
              disabled={isCurrentMonth}
              onClick={() => setMonth(new Date(month.getFullYear(), month.getMonth() + 1, 1))}
            >
              ›
            </button>
          </div>
        </div>
        <div className="grid grid-cols-7 gap-1 text-center">
          {WEEKDAYS.map((name) => (
            <div key={name} className="text-xs text-gray-500 py-1">{name}</div>
          ))}
          {Array.from({ length: month.getDay() }, (_, i) => <div key={`blank-${i}`} />)}
          {Array.from({ length: dayCount }, (_, i) => {
            const date = new Date(month.getFullYear(), month.getMonth(), i + 1);
            const key = dayKey(date);
            const count = vomitCounts.get(key) ?? 0;
            const free = count === 0 && freeDays.has(key);
            const future = key > today;
            const status = count > 0 ? `${count} vomit${count === 1 ? "" : "s"}` : free ? "no vomit" : "not recorded";
            const label = `${date.toLocaleDateString(undefined, { dateStyle: "long" })}${future ? "" : `, ${status}`}`;
            return (
              <button
                key={key}
                type="button"
                aria-label={label}
                title={label}
                aria-pressed={count > 0 || future ? undefined : free}
                disabled={future || count > 0 || savingDay !== null}
                onClick={() => toggle(key)}
                className={`h-11 rounded-lg text-sm leading-tight flex flex-col items-center justify-center ${
                  count > 0
                    ? "bg-orange-200 text-orange-950 font-semibold"
                    : free
                      ? "bg-green-100 text-green-900 hover:bg-green-200"
                      : future
                        ? "text-gray-300"
                        : "text-gray-700 hover:bg-gray-100"
                } ${key === today ? "ring-2 ring-inset ring-indigo-500" : ""}`}
              >
                <span>{i + 1}</span>
                {count > 0 && <span className="text-xs">×{count}</span>}
                {free && <span className="text-xs">✓</span>}
              </button>
            );
          })}
        </div>
      </div>

      <div className="flex flex-wrap gap-x-4 gap-y-1 text-xs text-gray-600">
        <span><span className="inline-block px-1 rounded bg-orange-200 text-orange-950">×1</span> Vomited</span>
        <span><span className="inline-block px-1 rounded bg-green-100 text-green-900">✓</span> No vomit</span>
        <span>Plain: not recorded</span>
      </div>
      <p className="text-xs text-gray-600">Select a past day to mark it as no vomit, or to undo it.</p>
      {error && <p className="text-sm text-red-600">{error}</p>}
    </section>
  );
}
