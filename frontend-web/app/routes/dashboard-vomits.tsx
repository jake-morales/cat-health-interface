import { useState, useEffect, useCallback, useRef } from "react";
import { useNavigate } from "react-router";
import { API_BASE, clearAuth, getToken } from "~/lib/auth";
import { useCats } from "~/lib/cat-context";
import { CatField } from "~/components/cat-field";
import { LogPhotoPicker, LogPhotoStrip } from "~/components/log-photos";
import { NotesField, NotesText } from "~/components/notes-field";
import { VomitCalendar } from "~/components/vomit-calendar";
import {
  UnauthorizedError,
  failureReason,
  formatTimestamp,
  newestFirst,
  removePhoto,
  toLocalDatetimeValue,
  uploadPhotos,
} from "~/lib/logs";

interface Vomit {
  id: string;
  cat_id: string;
  timestamp: string;
  notes: string | null;
  photo_ids: string[];
}

export function meta() {
  return [{ title: "Vomits – Cat Health" }];
}

function VomitRow({
  vomit,
  onUpdated,
  onDeleted,
}: {
  vomit: Vomit;
  onUpdated: (updated: Vomit) => void;
  onDeleted: (id: string) => void;
}) {
  const navigate = useNavigate();
  const [editing, setEditing] = useState(false);
  const [deleting, setDeleting] = useState(false);
  const [timestamp, setTimestamp] = useState("");
  const [notes, setNotes] = useState("");
  const [error, setError] = useState<string | null>(null);
  const [saving, setSaving] = useState(false);
  const [keptPhotoIds, setKeptPhotoIds] = useState<string[]>([]);
  const [newFiles, setNewFiles] = useState<File[]>([]);

  function startEdit() {
    setTimestamp(toLocalDatetimeValue(new Date(vomit.timestamp)));
    setNotes(vomit.notes ?? "");
    setKeptPhotoIds(vomit.photo_ids);
    setNewFiles([]);
    setError(null);
    setEditing(true);
  }

  async function handleSave(e: React.FormEvent) {
    e.preventDefault();
    setSaving(true);
    setError(null);
    try {
      const res = await fetch(`${API_BASE}/vomits/${vomit.id}`, {
        method: "PATCH",
        headers: {
          Authorization: `Bearer ${getToken()}`,
          "Content-Type": "application/json",
        },
        body: JSON.stringify({
          timestamp: new Date(timestamp).toISOString(),
          notes,
        }),
      });
      if (res.status === 401) {
        clearAuth();
        navigate("/login");
        return;
      }
      if (!res.ok) {
        const data = await res.json().catch(() => ({}));
        setError(data.detail ?? "Failed to save");
        return;
      }
      let latest: Vomit = await res.json();
      try {
        for (const photoId of vomit.photo_ids.filter((id) => !keptPhotoIds.includes(id))) {
          await removePhoto("vomits", vomit.id, photoId);
          latest = { ...latest, photo_ids: latest.photo_ids.filter((id) => id !== photoId) };
        }
        if (newFiles.length > 0) {
          latest = await uploadPhotos<Vomit>("vomits", vomit.id, newFiles);
          setNewFiles([]);
        }
      } catch (err) {
        if (err instanceof UnauthorizedError) throw err;
        onUpdated(latest);
        setError(`Details saved, but photos weren't: ${failureReason(err)}`);
        return;
      }
      setEditing(false);
      onUpdated(latest);
    } catch (err) {
      if (err instanceof UnauthorizedError) {
        clearAuth();
        navigate("/login");
        return;
      }
      setError("Could not connect to the server");
    } finally {
      setSaving(false);
    }
  }

  async function handleDelete() {
    setDeleting(true);
    try {
      const res = await fetch(`${API_BASE}/vomits/${vomit.id}`, {
        method: "DELETE",
        headers: { Authorization: `Bearer ${getToken()}` },
      });
      if (res.status === 401) {
        clearAuth();
        navigate("/login");
        return;
      }
      if (res.ok) onDeleted(vomit.id);
    } catch {
      // silently ignore
    } finally {
      setDeleting(false);
    }
  }

  if (editing) {
    return (
      <li className="bg-white border border-indigo-200 rounded-2xl px-5 py-4">
        <form onSubmit={handleSave} className="space-y-3">
          <div>
            <label className="block text-xs font-medium text-gray-600 mb-1">
              When <span className="text-red-500">*</span>
            </label>
            <input
              type="datetime-local"
              value={timestamp}
              onChange={(e) => setTimestamp(e.target.value)}
              required
              className="w-full border border-gray-300 rounded-lg px-3 py-1.5 text-sm bg-white text-gray-900 focus:outline-none focus:ring-2 focus:ring-indigo-500"
            />
          </div>
          <NotesField value={notes} onChange={setNotes} placeholder="What it looked like, what they ate before…" />
          <LogPhotoPicker
            savedIds={keptPhotoIds}
            onRemoveSaved={(id) => setKeptPhotoIds((ids) => ids.filter((x) => x !== id))}
            files={newFiles}
            onFilesChange={setNewFiles}
          />
          {error && <p className="text-xs text-red-600">{error}</p>}
          <div className="flex gap-2 justify-end">
            <button
              type="button"
              onClick={() => setEditing(false)}
              className="px-3 py-1.5 text-sm text-gray-500 hover:text-gray-700 transition-colors"
            >
              Cancel
            </button>
            <button
              type="submit"
              disabled={saving}
              className="px-4 py-1.5 bg-indigo-600 text-white text-sm font-medium rounded-lg hover:bg-indigo-700 transition-colors disabled:opacity-50"
            >
              {saving ? "Saving…" : "Save"}
            </button>
          </div>
        </form>
      </li>
    );
  }

  return (
    <li className="bg-white border border-gray-200 rounded-2xl px-5 py-4 flex items-start gap-4">
      <div className="text-3xl">🤮</div>
      <div className="flex-1 min-w-0">
        <p className="font-semibold text-gray-900">{formatTimestamp(vomit.timestamp)}</p>
        <NotesText notes={vomit.notes} />
        <LogPhotoStrip photoIds={vomit.photo_ids} />
      </div>
      <button
        onClick={startEdit}
        className="text-sm text-indigo-500 hover:text-indigo-700 transition-colors"
      >
        Edit
      </button>
      <button
        onClick={handleDelete}
        disabled={deleting}
        className="text-sm text-red-500 hover:text-red-700 transition-colors disabled:opacity-40"
      >
        {deleting ? "Deleting…" : "Delete"}
      </button>
    </li>
  );
}

export default function DashboardVomits() {
  const navigate = useNavigate();
  const { cats, selectedCat, setSelectedCat } = useCats();

  const [vomits, setVomits] = useState<Vomit[]>([]);
  const [loading, setLoading] = useState(false);
  const [loadError, setLoadError] = useState(false);

  const [showForm, setShowForm] = useState(false);
  // The cat picked in the form; null means the selected cat.
  const [pickedCatId, setPickedCatId] = useState<string | null>(null);
  const formCat = cats.find((c) => c.id === pickedCatId) ?? selectedCat;
  const [timestamp, setTimestamp] = useState(() => toLocalDatetimeValue(new Date()));
  const [notes, setNotes] = useState("");
  const [newFiles, setNewFiles] = useState<File[]>([]);
  const [formError, setFormError] = useState<string | null>(null);
  const [submitting, setSubmitting] = useState(false);

  // The cat on screen, so a slow response for a previously selected one is dropped.
  const currentCatId = useRef<string | null>(null);
  currentCatId.current = selectedCat?.id ?? null;

  const fetchVomits = useCallback(async () => {
    if (!selectedCat) return;
    setLoading(true);
    setLoadError(false);
    try {
      const res = await fetch(`${API_BASE}/vomits/?cat_id=${selectedCat.id}`, {
        headers: { Authorization: `Bearer ${getToken()}` },
      });
      if (res.status === 401) {
        clearAuth();
        navigate("/login");
        return;
      }
      if (!res.ok) throw new Error();
      const data: Vomit[] = await res.json();
      if (currentCatId.current === selectedCat.id) setVomits(data);
    } catch {
      if (currentCatId.current === selectedCat.id) setLoadError(true);
    } finally {
      if (currentCatId.current === selectedCat.id) setLoading(false);
    }
  }, [selectedCat, navigate]);

  useEffect(() => {
    setVomits([]);
    fetchVomits();
  }, [fetchVomits]);

  // Selecting another cat resets the form's choice to it.
  useEffect(() => {
    setPickedCatId(null);
  }, [selectedCat?.id]);

  async function handleAddVomit(e: React.FormEvent) {
    e.preventDefault();
    if (!formCat) return;
    setFormError(null);
    setSubmitting(true);

    try {
      const res = await fetch(`${API_BASE}/vomits/`, {
        method: "POST",
        headers: {
          Authorization: `Bearer ${getToken()}`,
          "Content-Type": "application/json",
        },
        body: JSON.stringify({
          cat_id: formCat.id,
          timestamp: new Date(timestamp).toISOString(),
          notes,
        }),
      });

      if (res.status === 401) {
        clearAuth();
        navigate("/login");
        return;
      }
      if (!res.ok) {
        const data = await res.json().catch(() => ({}));
        setFormError(data.detail ?? "Failed to add vomit");
        return;
      }

      let newVomit: Vomit = await res.json();
      let photoError: string | null = null;
      if (newFiles.length > 0) {
        try {
          newVomit = await uploadPhotos<Vomit>("vomits", newVomit.id, newFiles);
        } catch (err) {
          if (err instanceof UnauthorizedError) throw err;
          photoError = `Vomit logged, but the photos weren't uploaded: ${failureReason(err)}. You can add them with Edit.`;
        }
      }
      if (newVomit.cat_id === currentCatId.current) {
        setVomits((prev) => [newVomit, ...prev].sort(newestFirst));
      } else {
        // Show the cat it was logged for; its list is fetched, including this log.
        setSelectedCat(newVomit.cat_id);
      }
      setPickedCatId(null);
      setTimestamp(toLocalDatetimeValue(new Date()));
      setNotes("");
      setNewFiles([]);
      if (photoError) setFormError(photoError);
      else setShowForm(false);
    } catch (err) {
      if (err instanceof UnauthorizedError) {
        clearAuth();
        navigate("/login");
        return;
      }
      setFormError("Could not connect to the server");
    } finally {
      setSubmitting(false);
    }
  }

  if (!selectedCat || !formCat) {
    return (
      <div className="flex flex-col items-center justify-center h-full min-h-64 text-center">
        <div className="text-5xl mb-3">🐾</div>
        <p className="text-gray-500">No cat selected. Add a cat first.</p>
      </div>
    );
  }

  return (
    <div className="max-w-2xl space-y-6">
      <div className="flex items-center justify-between">
        <h1 className="text-2xl font-bold text-gray-900">
          Vomits
          <span className="ml-2 text-base font-normal text-gray-500">— {selectedCat.name}</span>
        </h1>
        <button
          onClick={() => {
            if (!showForm) setTimestamp(toLocalDatetimeValue(new Date()));
            setPickedCatId(null);
            setShowForm(!showForm);
          }}
          className="px-4 py-2 bg-indigo-600 text-white text-sm font-medium rounded-lg hover:bg-indigo-700 transition-colors"
        >
          {showForm ? "Cancel" : "+ Add Vomit"}
        </button>
      </div>

      {showForm && (
        <div className="bg-white border border-gray-200 rounded-2xl p-6">
          <h2 className="text-lg font-semibold text-gray-900 mb-4">Log a vomit</h2>
          <form onSubmit={handleAddVomit} className="space-y-4">
            <CatField value={formCat.id} onChange={setPickedCatId} />
            <div>
              <label className="block text-sm font-medium text-gray-700 mb-1">
                When <span className="text-red-500">*</span>
              </label>
              <input
                type="datetime-local"
                value={timestamp}
                onChange={(e) => setTimestamp(e.target.value)}
                required
                className="w-full border border-gray-300 rounded-lg px-3 py-2 text-sm bg-white text-gray-900 focus:outline-none focus:ring-2 focus:ring-indigo-500"
              />
            </div>
            <NotesField value={notes} onChange={setNotes} placeholder="What it looked like, what they ate before…" />
            <LogPhotoPicker savedIds={[]} onRemoveSaved={() => {}} files={newFiles} onFilesChange={setNewFiles} />
            {formError && <p className="text-sm text-red-600">{formError}</p>}
            <button
              type="submit"
              disabled={submitting}
              className="w-full py-2.5 bg-indigo-600 text-white font-medium rounded-lg hover:bg-indigo-700 transition-colors disabled:opacity-50"
            >
              {submitting ? "Logging…" : "Log Vomit"}
            </button>
          </form>
        </div>
      )}

      {!loading && !loadError && <VomitCalendar key={selectedCat.id} catId={selectedCat.id} vomits={vomits} />}

      {loading ? (
        <p className="text-gray-400 text-sm">Loading…</p>
      ) : loadError ? (
        <p className="text-sm text-red-600">Could not load vomits</p>
      ) : vomits.length === 0 ? (
        <div className="text-center py-16 text-gray-400">
          <div className="text-5xl mb-3">🤮</div>
          <p>No vomits logged yet.</p>
        </div>
      ) : (
        <ul className="space-y-3">
          {vomits.map((vomit) => (
            <VomitRow
              key={vomit.id}
              vomit={vomit}
              onUpdated={(updated) =>
                setVomits((prev) =>
                  prev
                    .map((p) => (p.id === updated.id ? updated : p))
                    .sort(newestFirst)
                )
              }
              onDeleted={(id) => setVomits((prev) => prev.filter((p) => p.id !== id))}
            />
          ))}
        </ul>
      )}
    </div>
  );
}
