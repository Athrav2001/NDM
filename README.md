# NDM (`Neo-downloader-2`)

Clean **Flutter (Material 3) Story Studio UI** recreation of **Neo Downloader** — designed for **60–120 FPS smoothness** with full OG feature parity.

## Themes (AMOLED + Auto System Detection)

- **Violet Glass (Dark AMOLED — Default):** `#000000` background, `#111116` frosted glass cards, `#8B5CF6` / `#A78BFA` accents, stage colors (`DL`, `AUD`, `MUX`, `PAU`, `OK`, `ERR`).
- **Minimal Mono (Dark AMOLED):** `#000000` background, `#121212` cards, crisp `#FFFFFF` Swiss monochrome.
- **Daylight Light:** `#F5F6FA` background, `#FFFFFF` cards, `#6D28D9` accent.
- **Auto Mode:** Automatically follows phone Dark / Light mode.

## Screens & Features (OG Parity)

- **Onboarding & Permissions** (Welcome, Language, inline 3-theme grid, Notifications / Storage / Battery).
- **Home (`NDM`):** Single header (`<N> active · <M> total`), Search pill swap, Sort sheet, Empty State, Long-press multi-select, **Active Now** circular-ring carousel (`DL`/`AUD`/`MUX`/`PAU`), **Library** cards, Floating frosted pill nav bar.
- **Add Download Sheet:** Single URL, Batch pattern mode, thread count slider, queue picker.
- **Download Detail Sheet:** `Info` | `Speed / Parts` | `On Done` segmented pill tabs, Resume Support row, SHA-256 verifier UI, Rename / Delete (with disk checkbox) / Error details copy dialog.
- **Queues & Categories:** Queue list, new queue, concurrency, category tiles.
- **In-App Browser + Grabber:** Story Studio bottom frosted pill chrome, custom Home (purple→orange emblem, 2x4 Quick Access, Bookmarks), Tabs, History, Edit Bookmark, User Agent Selector, **Grabber Sheet** (`All | Video | Audio | Streams | Files`, numeric sort, `yt-dlp` status card, Bulk Select).
- **AdBlocker Manager:** Filter lists, active rule count, quick URL tester.
- **Per-Host Settings:** Domain rules (threads, speed limit, User Agent, Ignore SSL).
- **Settings (all 13 OG groups):** Theme, Language & UI Scale, Units, Notifications, Download Engine, Per-Host, AdBlock, Proxy, SSL, File Allocation, Browser Icon, Permissions.
- **About & Credits:** Updater sheet, Libraries, Translators, Crash Reports.

## CI Build (Manual Only · `arm64-v8a` Only)

GitHub Actions workflow `.github/workflows/flutter_debug_apk.yml` is **manual (`workflow_dispatch`) only** and builds a single **`NDM-arm64-v8a-debug.apk`** artifact — no automatic workflow runs on push.
