# Loxada department portal

- For any analytics or reporting work, follow the [Loxada OLAP reporting standard](https://github.com/hilocarloarmenion03/admin/blob/main/loxada/olap-reporting.md) and the [department BI guide](docs/bi-standard.md). Keep operational forms separate from reports.
- For supplier application decisions, only an exact pending submission can be reviewed. Preserve the submission revision check and the read-only record for saved decisions.

- Loading UI must reflect the actual destination layout, including responsive breakpoints, real content shape, and the current role. Reuse the page's own layout classes or shared structural components; do not invent cards, columns, controls, or content. Keep known navigation and headings stable, skeleton only unresolved data, and distinguish loading from empty, error, and unauthorized states. Use accessible loading announcements, hide decorative skeletons from assistive technology, respect reduced-motion preferences, and verify slow-network desktop/mobile transitions before declaring a route complete. When the layout depends on unresolved permissions or data, use a neutral status until the correct structure is known.
