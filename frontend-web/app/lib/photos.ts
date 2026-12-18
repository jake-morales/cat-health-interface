import { useEffect, useState } from "react";
import { API_BASE, getToken } from "~/lib/auth";

const ACCEPTED_IMAGE_TYPES = ["image/jpeg", "image/png", "image/gif", "image/webp"];
const HEIC_TYPES = ["image/heic", "image/heif"];
export const MAX_PHOTO_BYTES = 15 * 1024 * 1024;
/** Most photos one poop or vomit log can have. */
export const MAX_LOG_PHOTOS = 5;

/** The kinds of log that can have photos, named as in the API's paths. */
export type LogKind = "poops" | "vomits";

/** Square area of a photo shown in the avatar circle, as percentages (0-100) of its width/height. */
export interface PhotoCrop {
  x: number;
  y: number;
  width: number;
  height: number;
}

/**
 * Value for file inputs' `accept`. HEIC is listed by extension too because some browsers
 * (e.g. Chrome on Windows) report an empty type for .heic files.
 */
export const IMAGE_INPUT_ACCEPT = [...ACCEPTED_IMAGE_TYPES, ...HEIC_TYPES, ".heic", ".heif"].join(",");

/** iPhone photos. The backend converts them to JPEG. */
export function isHeic(file: File): boolean {
  return HEIC_TYPES.includes(file.type) || /\.(heic|heif)$/i.test(file.name);
}

/** Returns an error message if the file can't be uploaded, else null. */
export function validateImageFile(file: File): string | null {
  if (!ACCEPTED_IMAGE_TYPES.includes(file.type) && !isHeic(file)) {
    return `${file.name} is not a supported image (use JPEG, PNG, GIF, WebP or HEIC)`;
  }
  if (file.size > MAX_PHOTO_BYTES) {
    return `${file.name} is larger than 15 MB`;
  }
  return null;
}

/** Reads the `detail` message from a failed API response. */
export async function errorDetail(res: Response, fallback: string): Promise<string> {
  const data = await res.json().catch(() => ({}));
  return typeof data.detail === "string" ? data.detail : fallback;
}

/**
 * Photo files need the auth header, so they're fetched as blobs and shown via object URLs.
 * The browser caches the response, so the same photo in several places is fetched once.
 */
export function useAuthedImage(photoId: string | null): string | null {
  const [url, setUrl] = useState<string | null>(null);

  useEffect(() => {
    setUrl(null);
    if (!photoId) return;
    let objectUrl: string | null = null;
    let cancelled = false;
    fetch(`${API_BASE}/photos/${photoId}/file`, {
      headers: { Authorization: `Bearer ${getToken()}` },
    })
      .then((res) => (res.ok ? res.blob() : null))
      .then((blob) => {
        if (!blob || cancelled) return;
        objectUrl = URL.createObjectURL(blob);
        setUrl(objectUrl);
      })
      .catch(() => {});
    return () => {
      cancelled = true;
      if (objectUrl) URL.revokeObjectURL(objectUrl);
    };
  }, [photoId]);

  return url;
}

/** Object URL for a local File (e.g. a photo picked but not uploaded yet). */
export function useFilePreview(file: File): string | null {
  const [url, setUrl] = useState<string | null>(null);
  useEffect(() => {
    const objectUrl = URL.createObjectURL(file);
    setUrl(objectUrl);
    return () => URL.revokeObjectURL(objectUrl);
  }, [file]);
  return url;
}

function authHeader() {
  return { Authorization: `Bearer ${getToken()}` };
}

export function uploadCatPhoto(catId: string, file: File, crop: PhotoCrop | null): Promise<Response> {
  const form = new FormData();
  form.append("file", file);
  if (crop) {
    form.append("crop_x", String(crop.x));
    form.append("crop_y", String(crop.y));
    form.append("crop_width", String(crop.width));
    form.append("crop_height", String(crop.height));
  }
  return fetch(`${API_BASE}/cats/${catId}/photo`, { method: "PUT", headers: authHeader(), body: form });
}

export function deleteCatPhoto(catId: string): Promise<Response> {
  return fetch(`${API_BASE}/cats/${catId}/photo`, { method: "DELETE", headers: authHeader() });
}

export function uploadLogPhotos(kind: LogKind, logId: string, files: File[]): Promise<Response> {
  const form = new FormData();
  for (const file of files) form.append("files", file);
  return fetch(`${API_BASE}/${kind}/${logId}/photos`, { method: "POST", headers: authHeader(), body: form });
}

export function deleteLogPhoto(kind: LogKind, logId: string, photoId: string): Promise<Response> {
  return fetch(`${API_BASE}/${kind}/${logId}/photos/${photoId}`, { method: "DELETE", headers: authHeader() });
}

/**
 * A JPEG preview of a picked file, made by the backend without storing anything.
 * Used for HEIC, which most browsers can't display. Returns an object URL.
 */
export async function fetchPreviewUrl(file: File): Promise<string> {
  const form = new FormData();
  form.append("file", file);
  const res = await fetch(`${API_BASE}/photos/preview`, { method: "POST", headers: authHeader(), body: form });
  if (!res.ok) throw new Error(await errorDetail(res, "Couldn't open this photo"));
  return URL.createObjectURL(await res.blob());
}
