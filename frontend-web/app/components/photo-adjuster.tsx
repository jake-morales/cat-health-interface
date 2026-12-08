import { useEffect, useRef, useState } from "react";
import Cropper, { type Area } from "react-easy-crop";
import { fetchPreviewUrl, type PhotoCrop } from "~/lib/photos";

/**
 * Modal for framing a newly picked profile photo in the avatar circle: drag to move, slider or
 * scroll/pinch to zoom. On confirm it hands back the crop and a displayable URL for the photo
 * (the caller then owns that URL and should revoke it when done).
 */
export function PhotoAdjuster({
  file,
  onConfirm,
  onCancel,
}: {
  file: File;
  onConfirm: (crop: PhotoCrop, displayUrl: string) => void;
  onCancel: () => void;
}) {
  const [src, setSrc] = useState<string | null>(null);
  const [loadError, setLoadError] = useState<string | null>(null);
  const [position, setPosition] = useState({ x: 0, y: 0 });
  const [zoom, setZoom] = useState(1);
  const [area, setArea] = useState<Area | null>(null);
  const handedOver = useRef(false);

  // Show the file directly if the browser can decode it; otherwise (HEIC outside Safari) ask the
  // backend for a JPEG preview. Its pixels are rotated the same way as the stored photo, so the
  // crop percentages apply to both.
  useEffect(() => {
    let cancelled = false;
    let url = URL.createObjectURL(file);
    const probe = new Image();
    probe.onload = () => !cancelled && setSrc(url);
    probe.onerror = () => {
      // Also fires when the cleanup below revoked the URL; nothing to do then.
      if (cancelled) return;
      URL.revokeObjectURL(url);
      fetchPreviewUrl(file)
        .then((previewUrl) => {
          url = previewUrl;
          if (cancelled) URL.revokeObjectURL(previewUrl);
          else setSrc(previewUrl);
        })
        .catch((err) => !cancelled && setLoadError(err instanceof Error && !(err instanceof TypeError) ? err.message : "Couldn't open this photo"));
    };
    probe.src = url;
    return () => {
      cancelled = true;
      if (!handedOver.current) URL.revokeObjectURL(url);
    };
  }, [file]);

  useEffect(() => {
    function onKey(e: KeyboardEvent) {
      if (e.key === "Escape") onCancel();
    }
    document.addEventListener("keydown", onKey);
    return () => document.removeEventListener("keydown", onKey);
  }, [onCancel]);

  function confirm() {
    if (!src || !area) return;
    handedOver.current = true;
    onConfirm({ x: area.x, y: area.y, width: area.width, height: area.height }, src);
  }

  return (
    <div className="fixed inset-0 z-50 bg-black/60 flex items-center justify-center p-4" onClick={onCancel}>
      <div
        className="bg-white rounded-2xl shadow-xl w-full max-w-md overflow-hidden"
        onClick={(e) => e.stopPropagation()}
        role="dialog"
        aria-label="Adjust profile photo"
      >
        <div className="px-5 pt-4 pb-3">
          <h3 className="text-base font-semibold text-gray-900">Adjust photo</h3>
          <p className="text-xs text-gray-500">Drag to position, and zoom to fill the circle.</p>
        </div>
        <div className="relative h-80 bg-gray-900">
          {src ? (
            <Cropper
              image={src}
              crop={position}
              zoom={zoom}
              minZoom={1}
              maxZoom={4}
              aspect={1}
              cropShape="round"
              showGrid={false}
              onCropChange={setPosition}
              onZoomChange={setZoom}
              onCropComplete={(croppedArea) => setArea(croppedArea)}
            />
          ) : (
            <div className="absolute inset-0 flex items-center justify-center text-sm text-gray-300">
              {loadError ?? "Loading photo…"}
            </div>
          )}
        </div>
        <div className="px-5 py-4 space-y-4">
          <label className="flex items-center gap-3 text-xs text-gray-500">
            <span aria-hidden>－</span>
            <input
              type="range"
              min={1}
              max={4}
              step={0.01}
              value={zoom}
              onChange={(e) => setZoom(Number(e.target.value))}
              disabled={!src}
              aria-label="Zoom"
              className="flex-1 accent-indigo-600"
            />
            <span aria-hidden>＋</span>
          </label>
          <div className="flex justify-end gap-2">
            <button
              type="button"
              onClick={onCancel}
              className="px-3 py-1.5 text-sm text-gray-500 hover:text-gray-700 transition-colors"
            >
              Cancel
            </button>
            <button
              type="button"
              onClick={confirm}
              disabled={!src || !area}
              className="px-4 py-1.5 bg-indigo-600 text-white text-sm font-medium rounded-lg hover:bg-indigo-700 transition-colors disabled:opacity-50"
            >
              Use photo
            </button>
          </div>
        </div>
      </div>
    </div>
  );
}
