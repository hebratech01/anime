# Anime catalog artwork and episode import

Catalog artwork is edited in **Rights → Artwork**. The title is the current submitted source offer. Title metadata includes genre and synopsis and has a primary thumbnail, poster, banner, and preview slot. Episode metadata uses the exact season and episode and supports its own title, synopsis, thumbnail, preview, and optional stills. Runtime is read from approved media. Artwork metadata does not modify the source proposal, clearance, subscription, or viewing metrics.

## Register artwork

Add reviewed WebP files under `public/artwork/` and deploy from `second`. Register the deployed filenames in `anime_playback.art_asset` with the exact supply item, scope and coordinates. Title scope uses coordinates 0/0. Episode and still scope use positive season and episode numbers. Label classroom generated work as `demo-generated` and intentional blanks as `placeholder`. Existing files are served as public static assets, so use only publishable artwork. Staff can then select primary assets in the editor. Do not overwrite a filename referenced by a live record when replacing artwork. The existing subscriber sample, delivery and publication gates control where associated metadata is displayed. Glass Ferry's initial selections are in [the classroom registration SQL](../scripts/glass-ferry-artwork.sql).

## Import a private MP4

Use Node 22.18+ and FFprobe. In a trusted operator session supply the public Supabase key as `ANIME_PUBLISHABLE_KEY` and the owning supplier's authorized login as `ANIME_SUPPLIER_EMAIL` and `ANIME_SUPPLIER_PASSWORD`. Use the existing Anime project only.

- `node scripts/import-episode.mjs <delivery-id> check` checks ownership and reservation status.
- `node scripts/import-episode.mjs <delivery-id> upload <local-file.mp4>` validates a local H.264 MP4 up to 50 MiB, uploads under the supplier's own session, and attaches the exact private object. It prints the file digest and observed duration for human inspection.
- `node scripts/import-episode.mjs <delivery-id> attach-existing` resumes the receipt after a verified upload. Confirm the existing object is the intended file before using this option. The importer never overwrites a reserved object.

After attachment, an eligible accepting administrator must inspect the private file and record the exact version and measured runtime. Follow the existing acceptance, rights clearance and scheduling workflow. Subscribers can play an approved episode only during the contracted rights window and with valid access. The importer creates no review, legal grant, provider event, listing or viewing metric.
