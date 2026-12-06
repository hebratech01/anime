import Image from "next/image";
import { artworkPath, type Asset } from "@/lib/portal/artwork";
import "./anime-artwork.css";

export default function AnimeArtwork({asset, className = ""}: {asset?: Asset | null; className?: string}) {
  const src = artworkPath(asset?.path);
  if (!src || !asset) return null;
  return <figure className={"anime-artwork " + className}>
    <Image src={src} alt={asset.alt} width={640} height={360} sizes="(max-width: 600px) 90vw, 640px" />
    {asset.origin === "demo-generated" && <figcaption>AI-generated demo art</figcaption>}
  </figure>;
}
