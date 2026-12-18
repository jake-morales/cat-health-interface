import { useId } from "react";
import { useCats } from "~/lib/cat-context";

/** Which cat a new log is for. Hidden when there's only one to choose from. */
export function CatField({ value, onChange }: { value: string; onChange: (catId: string) => void }) {
  const id = useId();
  const { cats } = useCats();
  if (cats.length < 2) return null;
  return (
    <div>
      <label htmlFor={id} className="block text-sm font-medium text-gray-700 mb-1">
        Cat <span className="text-red-500">*</span>
      </label>
      <select
        id={id}
        value={value}
        onChange={(e) => onChange(e.target.value)}
        required
        className="w-full border border-gray-300 rounded-lg px-3 py-2 text-sm bg-white text-gray-900 focus:outline-none focus:ring-2 focus:ring-indigo-500"
      >
        {cats.map((cat) => (
          <option key={cat.id} value={cat.id}>{cat.name}</option>
        ))}
      </select>
    </div>
  );
}
