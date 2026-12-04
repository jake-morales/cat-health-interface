import { useEffect, useState } from "react";
import { useAuthedImage } from "~/lib/photos";

/** Full-screen viewer for a set of photos. Arrow keys move between them, Esc closes. */
export function PhotoLightbox({
  photoIds,
  startIndex,
  onClose,
}: {
  photoIds: string[];
  startIndex: number;
  onClose: () => void;
}) {
  const [index, setIndex] = useState(startIndex);
  const url = useAuthedImage(photoIds[index] ?? null);
  const multiple = photoIds.length > 1;

  useEffect(() => {
    function onKey(e: KeyboardEvent) {
      if (e.key === "Escape") onClose();
      if (e.key === "ArrowRight") setIndex((i) => (i + 1) % photoIds.length);
      if (e.key === "ArrowLeft") setIndex((i) => (i - 1 + photoIds.length) % photoIds.length);
    }
    document.addEventListener("keydown", onKey);
    return () => document.removeEventListener("keydown", onKey);
  }, [onClose, photoIds.length]);

  const navButton =
    "absolute top-1/2 -translate-y-1/2 w-10 h-10 rounded-full bg-white/15 text-white text-xl hover:bg-white/30 transition-colors";

  return (
    <div
      className="fixed inset-0 z-50 bg-black/85 flex flex-col items-center justify-center p-6"
      onClick={onClose}
    >
      {url ? (
        <img
          src={url}
          alt=""
          className="max-w-full max-h-[85vh] rounded-lg shadow-2xl"
          onClick={(e) => e.stopPropagation()}
        />
      ) : (
        <div className="w-16 h-16 rounded-full border-4 border-white/30 border-t-white animate-spin" />
      )}
      {multiple && (
        <>
          <button
            className={`${navButton} left-4`}
            aria-label="Previous photo"
            onClick={(e) => {
              e.stopPropagation();
              setIndex((i) => (i - 1 + photoIds.length) % photoIds.length);
            }}
          >
            ‹
          </button>
          <button
            className={`${navButton} right-4`}
            aria-label="Next photo"
            onClick={(e) => {
              e.stopPropagation();
              setIndex((i) => (i + 1) % photoIds.length);
            }}
          >
            ›
          </button>
          <p className="mt-3 text-sm text-gray-300">
            {index + 1} of {photoIds.length}
          </p>
        </>
      )}
    </div>
  );
}
