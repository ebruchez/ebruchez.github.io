# AGENTS.md — Guide for `bruchez.name`

Personal blog and collection site for Erik Bruchez (`https://blog.bruchez.name`), built as a standalone **Jekyll** site (originally derived from `jekyll-theme-chirpy` v3, fully decoupled from the theme gem) and deployed via GitHub Actions.

## Build & Local Development

- **Production build** (matches `.github/workflows/pages-deploy.yml` — custom Ruby plugins in `_plugins/` are supported in production):
  ```sh
  JEKYLL_ENV=production bundle exec jekyll build --trace
  ```
- **Local dev server**:
  ```sh
  bundle exec jekyll serve
  ```
- **Excluding repo-only files**: Any root-level documentation, scripts, or scratch directories added to the repository **must** be listed under `exclude:` in `_config.yml` so Jekyll does not copy or render them into `_site/`.
- **Node CLI tools**: Default shell `node` via nvm may point to an older version; prepend `/opt/homebrew/bin` (or a modern nvm Node version) to `PATH` if running modern Node CLIs.

---

## Site Architecture & Custom Plugins

- **Layouts & Widths**:
  - `_layouts/home.html`, `_layouts/books.html`, `_layouts/comics.html`, `_layouts/typewriters.html`, `_layouts/typewriter.html`, `_layouts/typewriter-guide.html`, and `_layouts/type-elements.html` use the full-width `.home-col` container (up to `$main-content-max-width: 1150px`).
  - `_layouts/post.html` and `_layouts/page.html` use the narrower `col-xl-8` column alongside `_includes/panel.html` (right-hand TOC column on posts).
- **Stylesheets & Color Schemes**:
  - Entry point: `assets/css/style.scss` → `_sass/jekyll-theme-chirpy.scss` → `_sass/layout/*.scss`.
  - Automatic light/dark mode follows system `prefers-color-scheme` (`:root { color-scheme: light dark }`), with an optional user override stored in `localStorage('color-scheme')` synced to `<meta name="color-scheme">` and `html[mode]`.
  - Always use theme CSS custom properties (`--card-bg`, `--card-border-color`, `--text-color`, `--text-muted-color`, `--link-color`, `--tb-odd-bg`, `--main-border-color`, `--btn-border-color`) from `_sass/colors/light-typography.scss` and `_sass/colors/dark-typography.scss` rather than hardcoded light-only hex/rgb backgrounds.
  - When using CSS Container Queries (`@container`), declare `container: <name> / inline-size` on the **parent** wrapper (e.g. `.comics-card-list` or `.home-tiles-container`), never on the same element being matched inside `@container`.
- **Client-Side JavaScript (`assets/js/`)**:
  - Zero jQuery / Bootstrap JS dependencies. Site-wide UI interactions (color-scheme toggle, mobile sidebar drawer, lazy on-demand search, post TOC scrollspy, copy-code / copy-link buttons, and category collapse) live in `assets/js/site.js`, alongside `assets/js/carousel.js` and `assets/js/lightbox3.min.js`.
- **Custom Jekyll Plugins (`_plugins/`)**:
  - `build-speedups.rb`: Indexes relative links in O(1), skips unchanged static asset copies, and precomputes related posts in `:pre_render`. Keep new data/Markdown processing in Ruby `:pre_render` hooks rather than expensive Liquid loops or repeated Liquid `markdownify` filters.
  - `code-blocks.rb`: Adds deterministic `id="code-snippet-N"` targets, `data-lang` labels, and accessible copy buttons (`command="--copy"`) to Rouge syntax-highlighted blocks at `:post_convert` time while excluding line numbers from copied text.
  - `search-index.rb`: Precomputes `assets/js/data/search.json` in `:pre_render` across posts, collection pages, and comic book reading logs for lazy client-side search.
  - `lightbox-images.rb` + `assets/js/lightbox3.min.js`: Automatically wraps content `<img>` tags on `post`, `page`, and `typewriter-guide` layouts in `<a class="lightbox-trigger" data-lightbox="page-gallery">`. Opt out with `data-no-lightbox` or `.no-lightbox`. On custom layouts (such as `comics`), render `class="lightbox-trigger" data-lightbox="page-gallery"` directly on the `<a>` element (omit legacy `.img-hyperlink`).
  - `books-data.rb`: Enriches `_data/books/*.yml` and `_data/books_reading.yml` at `:pre_render` time (pre-rendering Markdown notes/spoilers, reading `.webp` cover dimensions, computing stats, and building search tokens for `/pages/books/`).
  - `comics-data.rb`: Enriches `_data/comics/*.yml` at `:pre_render` time (pre-rendering Markdown, reading `.webp` dimensions to prevent CLS, computing per-year stats, and building `site.data['comics_latest_featured']`).
  - `typewriters-data.rb`: Reconciles `_data/typewriters_twdb.yml`, `_data/typewriters_sheet.yml`, and `_data/typewriters_overrides.yml` in a high-priority `Jekyll::Generator`, computes `site.data['typewriters_stats']`, enriches curated guide cards (`_data/typewriter_guides/*.yml`), and generates individual machine detail pages at `/typewriters/<slug>/` for both TWDB and sheet-only machines.

---

## Typewriter Collection & Curated Guides (`tools/sync-typewriters.rb`)

### Sources of Truth (One Authoritative Owner per Field)

Never hand-edit the same field in multiple systems or paper over stale inventory statuses in overrides:

- **TWDB (`typewriterdatabase.com`, `hunter_search=3614`)** — *Master for public photo galleries & typeface specimens*:
  - Owns full photo sets, typeface specimen scans, `My Collection` vs. `Sightings` status, public gallery descriptions, and external Google Photos album links.
  - Mirrored one-way into `_data/typewriters_twdb.yml` + optimized local `.webp` hero (`<= 800px`) and specimen (`<= 1000x1400`) images in `assets/pages/typewriters/<twdb_id>/` via `ruby tools/sync-typewriters.rb --twdb`. Never hand-edit `_data/typewriters_twdb.yml`.
- **Google Sheets (*List of Acquisitions*, spreadsheet ID `1oZktJJt11kJwSZbs6g0RdsMSXqv3PIPYZiglFag5AoA`)** — *Master for inventory, specs & restoration status*:
  - Owns `Seq.`, `Date`, **`Status`** (`To Process`, `In Progress`, `Works/Cleaned`, `Works/Restored`, `Serviced`, `Parts`, `Sold`), `Typeface`, `Weight (lbs)`, `Weight with case`, `Machine Type`, and private financials/location.
  - Allowlisted public fields are mirrored one-way into `_data/typewriters_sheet.yml` via `ruby tools/sync-typewriters.rb --sheet`. Financial columns (`Price`, `S&H / Tax`, `Total`, `Current Value`), `Loc.`, `My Score`, and `Comment` are **never** exported. Never hand-edit `_data/typewriters_sheet.yml`.
- **This Jekyll repository (`bruchez.name`)** — *Master for editorial narrative & curated guides*:
  - `_data/typewriter_guides/*.yml` (`ibm.yml`, `hermes.yml`, `varityper.yml`, `accounting.yml`, `completed_restorations.yml`, `future_restorations.yml`) + `pages/typewriter-*.md` (`layout: typewriter-guide`): Curated guide ordering and narrative blurbs; specs, `/typewriters/<slug>/` links, status badges, and related-item pills (`Blog`, `Specimen`, `Before`, `Progress`, `Restored`, `TWDB`) are enriched automatically by `_plugins/typewriters-data.rb`.
  - `_data/typewriters_overrides.yml`: Site-specific glue only — explicit `by_seq` ↔ `twdb_id` reconciliation links, `related_posts` links to `_posts/`, minor display-model cleanups, and local `hero_image` / `notes` for sheet-only machines not yet on TWDB. Do **not** override `status` here; update Google Sheets instead.
- **Orbeon Forms**: Holds an imported copy of the collection; while Google Sheets remains the inventory master, do not maintain separate competing `Status` edits in Orbeon Forms.

### Updating a Machine's Restoration Status (or Inventory Specs)

When asked to change a typewriter's status (e.g. to `In Progress`, `Works/Cleaned`, or `Works/Restored`):

1. **Locate the live row by `Seq.` via the `gsheets` skill CLI** (never hardcode cached `sheet_row` numbers without checking, as inserting new acquisitions shifts row numbers):
   ```sh
   gsheets readonly read 1oZktJJt11kJwSZbs6g0RdsMSXqv3PIPYZiglFag5AoA "'List of Acquisitions'!A1:Z500" --json
   ```
   Confirm the header index for `Status` (currently column `Q`) and find the live 1-based row matching the machine's `Seq.` / serial.
2. **Write only the single `Status` cell** (or narrowest cell range via `gsheets mutate batch`) so formatting and formulas elsewhere in the sheet remain untouched:
   ```sh
   gsheets mutate write 1oZktJJt11kJwSZbs6g0RdsMSXqv3PIPYZiglFag5AoA "'List of Acquisitions'!Q<row>" "In Progress"
   ```
3. **Re-sync `_data/typewriters_sheet.yml` and run the consistency audit**:
   ```sh
   ruby tools/sync-typewriters.rb --sheet --audit
   ```
4. **Rebuild the site** (`JEKYLL_ENV=production bundle exec jekyll build --trace`) and verify the updated badge on `/typewriters/<slug>/` and any curated guides featuring the machine.

### Sync & Audit CLI

```sh
# Incremental TWDB sync + refresh 15 most recently updated galleries
ruby tools/sync-typewriters.rb --twdb --refresh-recent 15

# Sync allowlisted public fields from Google Sheet
ruby tools/sync-typewriters.rb --sheet

# Sync both and print TWDB <-> Sheet reconciliation, backlog & status-consistency audit
ruby tools/sync-typewriters.rb --all --audit

# Preview (or --apply) writing matched TWDB URLs into the Google Sheet
ruby tools/sync-typewriters.rb --write-sheet-links
```

### Type Elements & Shuttles Catalog (`tools/sync-type-elements.rb`)

The searchable & sortable `/pages/typewriter-type-elements/` catalog (`_layouts/type-elements.html` + `assets/js/type-elements.js`) is synced one-way into `_data/type_elements.yml` from two Google Sheets:

- **IBM Selectric & Selectric Composer elements** (`1wqjhT-GR2QlXTzBEotTYeQajdudQf2agM3GXkM7OcqU`, *List: IBM Selectric and Composer type elements (balls)*): `Catalog` tab (Selectric I/II 88-char and III 96-char elements) and `IBM Selectric Composer type elements` tab (owned counts + reference Composer catalog).
- **Hammond & Varityper shuttles** (`1xyGVWwPpPKMqFB0QrA3HEpd8jREhGjnIt6W1UPlgSQ8`, *List: Varityper and Hammond Shuttles \[INCOMPLETE\]*): `Catalog` tab (owned blocks only; `NOT BOUGHT` and `eBay ...` scratchpad blocks are skipped automatically).
- **Privacy allowlist**: Storage box/machine locations (`Location`), seller/provenance columns (`From`, named contributors, eBay item IDs), `Acquired` dates, and sighting columns are **never** exported. Never hand-edit `_data/type_elements.yml`; update the Google Sheets and run:
  ```sh
  ruby tools/sync-type-elements.rb --audit
  ```

---

## Books Reading Log (`/pages/books/`)

- **Data files**:
  - Currently reading: `_data/books_reading.yml`
  - Yearly reading logs: `_data/books/<year>.yml` (`2009.yml` through `2026.yml`, newest reads at the top of each year's file).
  - Rendered on a single unified filterable page at `pages/books.md` (`layout: books`, client-side filtering in `assets/js/books.js`).
  - Do **not** re-run `tools/migrate-books-to-yaml.rb` (one-time migration tool) after editing `_data/books/*.yml`.
- **Covers (`tools/manage-book-covers.rb`)**:
  - Stored locally as `.webp` (`<= 500x780`) under `assets/pages/books/covers/`.
  - Fetch or manage covers via `ruby tools/manage-book-covers.rb --status | --fetch-online | --clipboard <id> | --set <id> <path-or-url> | --inbox`.

---

## Comic Books Showcase & Reading Log

### Source of Truth

- **Data files**:
  - Yearly reading logs: `_data/comics/<year>.yml` (`2015.yml` through `2026.yml`, plus new `<YYYY>.yml` files for future years).
  - Curated favorites: `_data/comics_favorites.yml` (`individual_works` and `classics` groups rendered on `/pages/comic-books/`).
- **Pages**:
  - Hub page: `pages/comic-books.md` (`layout: comics` — renders Background, year pill bar, `Latest reads & quick reviews`, and Favorites).
  - Yearly pages: `pages/comic-books-YYYY.md` are thin frontmatter stubs (`layout: comics`, `comics_year: YYYY`). Add or edit comic entries in `_data/comics/YYYY.yml`, **not** in `pages/comic-books-YYYY.md`.
  - When starting a new year (e.g. `2027`), create `_data/comics/2027.yml` and a matching `pages/comic-books-2027.md` frontmatter stub; the year pill bar updates automatically from `_data/comics/*.yml`.
  - Do **not** re-run `tools/migrate-comics-to-yaml.rb` (one-time migration tool) on years whose YAML files have been edited.

### YAML Entry Schema (`_data/comics/YYYY.yml`)

Newest reads go at the **top** of the year's YAML file:

```yaml
- id: series-tome-title              # Unique slug (used for #anchor deep-links & cover filenames)
  read_date: '2026-11-16'            # 'YYYY-MM-DD', 'YYYY-MM', or 'YYYY'
  title: Series - 12. Album Title
  year: 2026                         # Publication year (integer or string like '1964-1965')
  edition: version facsimile         # Optional edition / format note
  language: French                   # Optional (French, English, Italian, German, ...)
  authors:                           # Use `authors` when one creator wrote & drew the album;
    - Single Creator                 # otherwise use `writers` and `artists` (+ optional `colors`)
  writers:
    - Writer Name
  artists:
    - Artist Name
  adapted_from: Original Author      # Optional
  bedetheque_url: https://www.bedetheque.com/BD-...html
  url: https://...                   # Optional non-Bédéthèque publisher/reference URL
  cover: series-tome-title.webp      # Optional filename in assets/pages/comic-books/covers/
  rating: 4                          # Optional 1..5
  reread: false                      # Optional boolean
  featured: true                     # Optional: pins entry to /pages/comic-books/ hub showcase
  review: |-
    Public-facing review / impressions (Markdown supported). Shown openly on the card.
  notes: |-
    Optional plot summary or spoilers (Markdown supported).
    Rendered inside a collapsible <details> ("Plot notes & spoilers") disclosure.
  sub_items:                         # Optional: included tomes/stories for Intégrales & anthologies
    - title: Tome 1. Sub-album Title
      bedetheque_url: https://www.bedetheque.com/BD-...html
      review: |-
        Per-tome notes...
```

### Managing Comic Covers (`tools/manage-comic-covers.rb`)

Covers are stored locally as optimized `.webp` images (`<= 600px` wide) under `assets/pages/comic-books/covers/`. Never hotlink external cover images. Cards without a `cover` adapt automatically to a clean full-width single-column layout via CSS `:has()`.

- **`<entry-id>`**: Refers to the `id:` slug of a comic entry in `_data/comics/YYYY.yml` or `_data/comics_favorites.yml` (e.g. `lefranc-36-la-regate` or `fav-maus` — also used as the card's `#<entry-id>` URL anchor). When passed to `manage-comic-covers.rb` (or used as a filename in `_covers_inbox/`), the script locates that `id:`, converts and resizes the image to `assets/pages/comic-books/covers/<entry-id>.webp`, and writes `cover: <entry-id>.webp` into the matching YAML entry automatically. Run `--status --year YYYY` (or `--status --favorites`) to list all `<entry-id>` values and see which entries are missing covers.

> **Note on `bedetheque.com`**: `www.bedetheque.com` serves a Cloudflare anti-bot challenge (`HTTP 403`) to automated CLI HTTP requests. Never attempt to scrape `bedetheque.com` HTML or bypass challenges; use `--clipboard`, `--inbox`, `--set`, or `--fetch-online` below.

```sh
# Audit cover, Bédéthèque link, and review status (use --favorites for _data/comics_favorites.yml)
ruby tools/manage-comic-covers.rb --status --year 2026
ruby tools/manage-comic-covers.rb --status --favorites

# Save cover copied to macOS clipboard (e.g. right-click "Copy Image" in browser)
ruby tools/manage-comic-covers.rb --clipboard <entry-id>

# Process scans/photos dropped into _covers_inbox/<entry-id>.{jpg,png,heic,webp}
ruby tools/manage-comic-covers.rb --inbox

# Set cover from a local image file or direct image URL
ruby tools/manage-comic-covers.rb --set <entry-id> /path/to/image-or-url

# Fetch high-confidence covers from open publisher og:image tags, Apple Books API, and Open Library
ruby tools/manage-comic-covers.rb --fetch-online --year 2026 --limit 20
```

## Testing in a browser

Use playwright-cli to access the local deployed site, as a human would. The main instance is usually at http://localhost:4000/.

## Styling, Typography

- **Em-Dashes (`—`)**: Format inline em-dashes with a **non-breaking space before** and a **regular breakable space after**