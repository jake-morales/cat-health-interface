/** Helpers shared by the poop and vomit log pages. */
import { deleteLogPhoto, errorDetail, uploadLogPhotos, type LogKind } from "~/lib/photos";

/** Longest notes the backend accepts. */
export const MAX_NOTES_LENGTH = 2000;

export class UnauthorizedError extends Error {}

export function failureReason(err: unknown): string {
  // fetch() rejects with a TypeError when the server is unreachable.
  return err instanceof Error && !(err instanceof TypeError) ? err.message : "could not connect to the server";
}

/** Uploads new photos for a log and returns the updated log. */
export async function uploadPhotos<T>(kind: LogKind, logId: string, files: File[]): Promise<T> {
  const res = await uploadLogPhotos(kind, logId, files);
  if (res.status === 401) throw new UnauthorizedError();
  if (!res.ok) throw new Error(await errorDetail(res, "Failed to upload photos"));
  return res.json();
}

export async function removePhoto(kind: LogKind, logId: string, photoId: string): Promise<void> {
  const res = await deleteLogPhoto(kind, logId, photoId);
  if (res.status === 401) throw new UnauthorizedError();
  // 404: already removed by an earlier, partly failed save.
  if (!res.ok && res.status !== 404) throw new Error(await errorDetail(res, "Failed to remove a photo"));
}

export function formatTimestamp(iso: string) {
  return new Date(iso).toLocaleString(undefined, {
    dateStyle: "medium",
    timeStyle: "short",
  });
}

/** A datetime-local input value (YYYY-MM-DDTHH:MM) in the browser's time zone. */
export function toLocalDatetimeValue(date: Date) {
  const pad = (n: number) => String(n).padStart(2, "0");
  return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}T${pad(date.getHours())}:${pad(date.getMinutes())}`;
}

export function newestFirst(a: { timestamp: string }, b: { timestamp: string }) {
  return new Date(b.timestamp).getTime() - new Date(a.timestamp).getTime();
}
