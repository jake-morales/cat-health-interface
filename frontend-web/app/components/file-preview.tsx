import { useState } from "react";
import { useFilePreview } from "~/lib/photos";

/**
 * Preview of a picked file that hasn't been uploaded yet. Most browsers can't draw HEIC
 * (Safari can), so when the image fails to load a placeholder is shown instead; the
 * backend converts HEIC to JPEG on upload.
 */
export function FilePreview({ file, className }: { file: File; className: string }) {
  const url = useFilePreview(file);
  const [failed, setFailed] = useState(false);

  return (
    <div className={`overflow-hidden bg-gray-100 shrink-0 ${className}`}>
      {failed ? (
        <div
          className="w-full h-full flex flex-col items-center justify-center text-gray-400 text-[10px] font-semibold leading-tight"
          title={file.name}
        >
          <span className="text-base leading-none">🖼️</span>
          {file.name.split(".").pop()?.toUpperCase()}
        </div>
      ) : (
        url && <img src={url} alt="" className="w-full h-full object-cover" onError={() => setFailed(true)} />
      )}
    </div>
  );
}
