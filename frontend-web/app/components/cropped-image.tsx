import type { PhotoCrop } from "~/lib/photos";

/**
 * Fills its (square) parent with the `crop` area of the image, or the centred image when there's
 * no crop. The parent must be `position: relative` with `overflow: hidden`.
 */
export function CroppedImage({ src, crop, alt = "" }: { src: string; crop: PhotoCrop | null; alt?: string }) {
  if (!crop) {
    return <img src={src} alt={alt} className="absolute inset-0 w-full h-full object-cover" />;
  }
  // Scale the image so the crop area is exactly the parent's size, then shift it into place.
  return (
    <img
      src={src}
      alt={alt}
      className="absolute max-w-none"
      style={{
        width: `${10000 / crop.width}%`,
        height: `${10000 / crop.height}%`,
        left: `${(-crop.x * 100) / crop.width}%`,
        top: `${(-crop.y * 100) / crop.height}%`,
      }}
    />
  );
}
