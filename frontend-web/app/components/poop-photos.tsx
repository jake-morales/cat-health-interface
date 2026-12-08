import { useRef, useState } from "react";
import { FilePreview } from "~/components/file-preview";
import { PhotoLightbox } from "~/components/photo-lightbox";
import {
  IMAGE_INPUT_ACCEPT,
  MAX_POOP_PHOTOS,
  useAuthedImage,
  validateImageFile,
} from "~/lib/photos";

const THUMB_BASE = "relative rounded-lg overflow-hidden bg-gray-100 border border-gray-200 shrink-0";
const THUMB = `${THUMB_BASE} w-16 h-16`;

function SavedThumb({ photoId }: { photoId: string }) {
  const url = useAuthedImage(photoId);
  return url ? (
    <img src={url} alt="" className="w-full h-full object-cover" />
  ) : (
    <div className="w-full h-full animate-pulse bg-gray-200" />
  );
}

function RemoveButton({ onClick, label }: { onClick: () => void; label: string }) {
  return (
    <button
      type="button"
      onClick={onClick}
      aria-label={label}
      className="absolute top-0.5 right-0.5 w-5 h-5 rounded-full bg-black/60 text-white text-xs leading-none hover:bg-black/80"
    >
      ×
    </button>
  );
}

/** Read-only row of a poop log's photos; clicking one opens the viewer. */
export function PoopPhotoStrip({ photoIds }: { photoIds: string[] }) {
  const [openIndex, setOpenIndex] = useState<number | null>(null);
  if (photoIds.length === 0) return null;

  return (
    <>
      <div className="flex gap-2 mt-2 flex-wrap">
        {photoIds.map((id, i) => (
          <button key={id} type="button" onClick={() => setOpenIndex(i)} className={`${THUMB_BASE} w-12 h-12`}>
            <SavedThumb photoId={id} />
          </button>
        ))}
      </div>
      {openIndex !== null && (
        <PhotoLightbox photoIds={photoIds} startIndex={openIndex} onClose={() => setOpenIndex(null)} />
      )}
    </>
  );
}

/**
 * Photo editor for the poop log forms: saved photos the user can remove, plus newly picked
 * files that haven't been uploaded yet. Up to MAX_POOP_PHOTOS in total.
 */
export function PoopPhotoPicker({
  savedIds,
  onRemoveSaved,
  files,
  onFilesChange,
}: {
  savedIds: string[];
  onRemoveSaved: (photoId: string) => void;
  files: File[];
  onFilesChange: (files: File[]) => void;
}) {
  const input = useRef<HTMLInputElement>(null);
  const [error, setError] = useState<string | null>(null);
  const total = savedIds.length + files.length;
  const remaining = MAX_POOP_PHOTOS - total;

  function handlePick(list: FileList | null) {
    const picked = Array.from(list ?? []);
    if (input.current) input.current.value = "";
    if (picked.length === 0) return;

    const problems: string[] = [];
    const valid = picked.filter((f) => {
      const problem = validateImageFile(f);
      if (problem) problems.push(problem);
      return !problem;
    });
    if (valid.length > remaining) {
      problems.push(`A log can have at most ${MAX_POOP_PHOTOS} photos, so only the first ${remaining} were added.`);
    }
    setError(problems.length ? problems.join(" ") : null);
    onFilesChange([...files, ...valid.slice(0, remaining)]);
  }

  return (
    <div>
      <label className="block text-xs font-medium text-gray-600 mb-1">Photos</label>
      <div className="flex gap-2 flex-wrap">
        {savedIds.map((id) => (
          <div key={id} className={THUMB}>
            <SavedThumb photoId={id} />
            <RemoveButton onClick={() => onRemoveSaved(id)} label="Remove photo" />
          </div>
        ))}
        {files.map((file, i) => (
          <div key={`${file.name}-${i}`} className={THUMB}>
            <FilePreview file={file} className="w-full h-full" />
            <RemoveButton
              onClick={() => onFilesChange(files.filter((_, j) => j !== i))}
              label={`Remove ${file.name}`}
            />
          </div>
        ))}
        {remaining > 0 && (
          <button
            type="button"
            onClick={() => input.current?.click()}
            className="w-16 h-16 rounded-lg border-2 border-dashed border-gray-300 text-gray-400 text-2xl hover:border-indigo-400 hover:text-indigo-500 transition-colors"
            aria-label="Add photos"
          >
            +
          </button>
        )}
      </div>
      <input
        ref={input}
        type="file"
        accept={IMAGE_INPUT_ACCEPT}
        multiple
        className="hidden"
        onChange={(e) => handlePick(e.target.files)}
      />
      {error && <p className="mt-1 text-xs text-red-600">{error}</p>}
    </div>
  );
}
