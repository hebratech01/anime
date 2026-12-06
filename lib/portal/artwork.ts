export type Asset = {
  asset_key: string;
  path: string;
  alt: string;
  scope: "title" | "episode" | "still";
  season: number;
  episode: number;
  origin: "uploaded" | "demo-generated" | "placeholder";
};
export type Presentation = {
  synopsis: string | null;
  genre: string | null;
  episode_title: string | null;
  revision: number;
  thumbnail: Asset | null;
  poster: Asset | null;
  hero: Asset | null;
  preview: Asset | null;
  stills: Asset[];
};
export type ListingPresentation = {
  title: Presentation | null;
  episode: Presentation | null;
  duration_seconds: number;
};
export function artworkPath(value: string | undefined) {
  return value && /^\/artwork\/[a-z0-9-]+\.webp$/.test(value) ? value : undefined;
}
export const artworkId = (value: unknown): value is string => typeof value === "string" &&
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(value);
export function episodeCoordinate(value: unknown) {
  if (typeof value !== "string" || !/^[1-9]\d{0,3}$/.test(value)) return null;
  return Number(value);
}
