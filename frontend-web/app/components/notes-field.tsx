import { useId } from "react";
import { MAX_NOTES_LENGTH } from "~/lib/logs";

/** Optional notes input for the log forms. */
export function NotesField({
  value,
  onChange,
  placeholder,
}: {
  value: string;
  onChange: (value: string) => void;
  placeholder?: string;
}) {
  const id = useId();
  return (
    <div>
      <label htmlFor={id} className="block text-xs font-medium text-gray-600 mb-1">Notes</label>
      <textarea
        id={id}
        value={value}
        onChange={(e) => onChange(e.target.value)}
        maxLength={MAX_NOTES_LENGTH}
        rows={3}
        placeholder={placeholder}
        className="w-full border border-gray-300 rounded-lg px-3 py-2 text-sm bg-white text-gray-900 placeholder:text-gray-500 focus:outline-none focus:ring-2 focus:ring-indigo-500"
      />
    </div>
  );
}

/** A log's notes in the list, keeping the line breaks the user typed. */
export function NotesText({ notes }: { notes: string | null }) {
  if (!notes) return null;
  return <p className="mt-1 text-sm text-gray-700 whitespace-pre-wrap break-words">{notes}</p>;
}
