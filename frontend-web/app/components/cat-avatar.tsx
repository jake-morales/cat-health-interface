import { CroppedImage } from "~/components/cropped-image";
import type { Cat } from "~/lib/cat-context";
import { useAuthedImage } from "~/lib/photos";

/**
 * The cat's profile photo, or the first letter of its name when it has none.
 * `className` sets the size, colors and text style of the circle.
 */
export function CatAvatar({ cat, className }: { cat: Cat | null; className: string }) {
  const url = useAuthedImage(cat?.photo_id ?? null);

  return (
    <div className={`relative rounded-full overflow-hidden flex items-center justify-center font-bold shrink-0 ${className}`}>
      {url ? (
        <CroppedImage src={url} crop={cat?.photo_crop ?? null} alt={cat?.name ?? ""} />
      ) : cat ? (
        cat.name.charAt(0).toUpperCase()
      ) : (
        "?"
      )}
    </div>
  );
}
