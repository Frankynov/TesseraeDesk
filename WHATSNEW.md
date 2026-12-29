# What's new

## 2026-12-29 11:41 · 1.6.9
- The red **Now** time line and `HH:MM` pill on **Fleet Schedule** and **Panel Detail** timelines now tick live every minute from the system clock (respecting the server's timezone), so the bar is always at the exact current time even while refreshing or offline.

## 2026-12-29 11:39 · 1.6.8
- Fixed a startup race where opening the app from cache could send `view.json` before login finished, leaving the window stuck showing the previous session's time (e.g. `01:12`) and stale heartbeats while falsely displaying *Connected*.
- The app now waits for the live session cookie before running section refreshes, refreshes automatically when brought back to the foreground after sleeping/backgrounding, and surfaces sync errors instead of keeping a stale *Connected* status.

## 2026-12-29 01:08 · 1.6.7
- Fixed **Fleet Schedule** and panel timelines across **Mac**, **iPad**, and **iPhone** so **quiet hours (`Sleep`)** now mask over scheduled color blocks instead of rendering behind them — making it immediately clear that pushes are held during quiet hours (e.g. `02:00–06:00`), with hover/tap notes showing *Held* and lineup pills shifted clear of morning sleep windows.

## 2026-12-28 14:24 · 1.6.6
- Improved **Fleet Schedule** across **Mac**, **iPad**, and **iPhone**:
  - **Solid, native fold/unfold drawer:** expanded lineup rows now open with a clipped disclosure animation, rotating chevron, and opaque surface — and the red `Now` line stops cleanly at the bar row instead of slicing through expanded text (also raised the `Now` time pill above the hour axis so it never overlaps `16`).
  - **Separated lineups & closer actions:** each lineup sits in its own bordered card with a single **Open Panel** button in the drawer header, and **Push Now** / **Edit** sit right beside the lineup title instead of far off to the right edge.
  - **Cleaner mobile Fleet Schedule:** on iPhone, rows use divider-separated flat rows, `[0, 6, 12, 18, 24]` hour ticks, a compact 2-column summary grid, and move the lineup name above the 24h bar so the entire colored schedule reads cleanly without a pill covering half the track.

## 2026-12-28 14:12 · 1.6.5
- Fixed a bug where switching tabs quickly while a sync was in flight could cancel the lineup/dashboard fetch, silently wipe **Lineups** and **Dashboards** to `0` (making every **Fleet Schedule** row appear paused), and leave **Fleet Overview** waiting without re-fetching.
- Background polling now also recovers lineups and dashboards automatically if they are empty or stale (every 2 minutes), and switching tabs no longer cancels an in-flight refresh.

## 2026-12-28 14:08 · 1.6.4
### macOS
- Full native macOS visual polish pass across every screen:
  - Switched from rounded/monospace UI typography to standard **SF Pro** with tabular `.monospacedDigit()` numbers and times (keeping monospace strictly for raw JSON, URLs, and IDs).
  - Replaced tinted metric card washes, oversized colored icon squares, and rainbow metadata pills with neutral surfaces, calm secondary tags, hairline borders, and macOS's system accent color — reserving color strictly for real status, warnings, staged changes, and schedule bars.
  - Adopted native macOS controls: toolbar `.searchable` on **Lineups** and **Dashboards**, segmented pickers for day selection and filters, removed redundant inline refresh buttons, unwrapped empty states from card boxes, neutralized Dark Mode charcoal surfaces, switched badges to title case, and removed the decorative dot grid on Sign In.

## 2026-12-28 13:29 · 1.6.3
- Replaced the beige **Light** theme across **Mac**, **iPad**, and **iPhone** with a crisp, neutral gray-white palette (`#F5F5F7` background, pure `#FFFFFF` cards, `#EFEFF2` inset tiles, `#26272B` bezels, and neutral slate accents), including the iOS/iPadOS launch screen and Settings theme cards (renamed *Paper Light* to *Light*).

## 2026-12-28 12:20 · 1.6.2
- The demo now shows made-up rooms, events and panels.

## 2026-12-28 11:51 · 1.6.1
- Replaced the vague **`OUT OF SYNC`** pill across **Mac**, **iPad**, and **iPhone** with clear, human-readable sync states derived from Tesserae's scheduler:
  - **Queued for wake** (blue) — next frame is ready and waiting for the sleeping display to check in.
  - **Manual override · resumes HH:MM** (teal) — showing a manually sent frame while the lineup remains enabled and takes over automatically next.
  - **Held until HH:MM** (amber) — paused by a manual hold timer until expiry.
- Added a calm contextual status card with a one-tap **`Resume Lineup Now`** button in **Panel Detail** (plus compact sync pills on **Fleet Overview** cards and sidebar/panel rows), and updated direct **Push** toasts to tell you exactly when rotation resumes or how long the hold lasts.

## 2026-12-28 10:54 · 1.6.0
### iPhone
- **Tesserae Desk now runs natively on iPhone** (universal iPhone + iPad app) with a 5-tab bottom bar (**Fleet**, **Lineups** with staged badge, **Dashboards**, **Panels** with stale-heartbeat badge, and **More** for Rules, Activity Log, Presets, and Settings), 2-column compact dashboard gallery, wrapped lineup/step action rows, single-letter weekday chips, and touch-scrubbing battery telemetry charts.

## 2026-12-28 09:54 · 1.5.4
- **Firmware version & update alerts** on both **Mac** and **iPad** (read directly from Tesserae's `/settings/firmware` page — no MCP token required):
  - **Panel Detail:** shows the installed firmware version (`vX.Y.Z`) as a chip and **Firmware** property tile, turning amber with an inline banner and clickable **Release Notes** link when a newer firmware version is available (or showing `USB update only` / `Not reported`).
  - **Fleet Overview:** panel cards display an amber `FW vX.Y.Z` update badge whenever newer firmware is available.

## 2026-12-28 09:43 · 1.5.3
- Added **stale & missing heartbeat detection** across both **Mac** and **iPad** (matching Tesserae's 3-wake-cycle rule with a 45-minute floor, using battery telemetry, device events, and link status):
  - **Sidebar:** stale displays show an amber dot + `No heartbeat · 3d 13h` subtitle + warning icon (red `wifi.slash` when offline).
  - **Fleet Overview:** the **Panels Online** KPI notes how many panels are stale, and affected panel cards highlight with a heartbeat warning badge and tinted border.
  - **Panel Detail:** added a **Last Heartbeat** property tile and an inline warning banner explaining the last contact age and expected wake interval.
- Fixed always-on/polling displays with old `"Checked in Xh/Xd ago"` labels being colored green as live.

## 2026-12-28 09:37 · 1.5.2
- You can now **push any dashboard directly to a panel** (no lineup needed):
  - **Dashboards** cards now have a **Push** menu alongside **Lineup** — push straight to bound panel(s) with an optional hold duration (*Until next step*, *15m*, *30m*, *1h*, *2h*, *4h*, *8h*, *1 day*, *7 days*), or to any panel when an MCP token is configured.
  - **Panel Detail** views now include a **Push Dashboard** menu right next to **New Lineup**.

## 2026-12-28 09:00 · 1.5.1
- **Automatic updates:** copies installed from the download site update themselves. **Check for Updates…** is in the Tesserae Desk menu.
- **Security hardening:**
  - **Sign Out** now clears the saved MCP Bearer token from Keychain, wipes in-memory credentials in both the UI and API client, and resets cached sync/error state.
  - Switched `URLSession` to an **ephemeral** in-memory session so auth cookies are never persisted to `httpstorages.sqlite`, and tightened cookie policy to `.onlyFromMainDocumentDomain`.
  - Restricted image fetches to **same-origin** (or relative) paths and percent-encoded lineup/device ID path segments to prevent cross-origin requests and path traversal.
  - Tightened App Transport Security (removed `NSAllowsArbitraryLoads`, kept `NSAllowsLocalNetworking`) and added subtle plain-HTTP notices on **Sign In** and **Settings → Connection** plus a privacy reminder under **Diagnostics**.
  - Updated Keychain accessibility to `WhenUnlocked` (and surfaced unexpected save errors), and restricted `TesseraeDesk` cache/preset folders and files to owner-only permissions (`0700` / `0600`).

### iPad
- First **iPadOS** version of Tesserae Desk (`iPad/`), sharing `TesseraeCore` directly with touch-first controls, adaptive landscape/portrait/Split View layouts, Bonjour LAN discovery, stacked priority schedule lanes with tap-to-inspect slices, touch-scrubbing battery telemetry charts, drag-and-drop & arrow step reordering, weekday toggle chips, searchable Home Assistant entity picker, expandable Event Inspector, and JSON preset import/export.

## 2026-12-28 00:09 · 1.5.0
- Added **stacked overlap & priority lanes** on **Fleet Schedule** — displays with multiple overlapping lineups now split cleanly into priority-ordered lanes with `P<n>` badges, dimmed/hatched preemption spans (*Yields to P10*), equal-priority clash markers, a secondary priority timing hint, and an inline legend (single-lineup rows stay compact).
- Upgraded the **Lineup & Rule Editor**:
  - Drag-and-drop step reordering (grab any step card by its `⋮⋮` handle).
  - Editable weekday toggle chips (`Mon`–`Sun` + quick presets) inside `time_window` conditions.
  - Searchable **Home Assistant entity picker popover** across all loaded entities with domain filter chips and custom entity ID entry.
  - Dedicated **Fallback Dashboard (MCP-backed)** picker directly under the steps list.

## 2026-12-28 00:04 · 1.4.0
- Removed the hardcoded LAN server IP from the app defaults for a clean first-run setup (with a neutral `http://tesserae.local:8765` placeholder, saved **Recent** server quick-picks, and **Scan LAN** Bonjour `_http._tcp` discovery on the Sign In screen). Existing saved settings and Keychain entries are untouched.
- Added an **expandable Event Inspector** in **Activity Log** — click any event row to inspect condition evaluation details (pass/fail) and a scrollable, copyable JSON payload.
- Added **Preset JSON Export & Import** (**Import JSON…**, **Export All…**, and per-preset export) plus a **Diagnostics** section in **Settings → Sync & Cache** showing server version, auth mode, MCP token status, snapshot cache state, last error, and **Copy Diagnostics**.

## 2026-12-27 23:54 · 1.3.0
- **Activity Log** now loads the latest 100 historical events from Tesserae on launch and whenever you open the tab, then merges new live SSE events on top (with matching event-type filters, date/time column, loading state, and a manual Refresh button).
- **Battery Telemetry** now includes a **`24h · 3d · 7d · 14d · 30d`** range picker backed by Tesserae's `card.json?hours=` endpoint, plus accurate `Charging` / `Est. Xd left` badges using Tesserae's real prediction fields.

## 2026-12-27 23:49 · 1.2.6
- Added interactive hover readout on the **Battery Telemetry** chart (crosshair line, highlighted point, and exact `% · mV · date/time` badge as you move your mouse across the curve).
- Labeled the lineup **Push** button clearly, hid the overlapping dropdown chevron on the `⋯` actions menu, and updated the mini 24-hour bar below each lineup so paused lineups show their dimmed scheduled window (`00:00 · paused · 24:00`) instead of an empty track.
- Smoothly animated lineup card reordering when toggling lineups on or off.

## 2026-12-27 23:24 · 1.2.5
- Significantly improved scrolling and hover smoothness across the main window:
  - Moved thumbnail disk reads and WebP decoding off the main thread, and stopped image cache writes from re-rendering unrelated views.
  - Replaced hundreds of individual slice button views in **Fleet Schedule** with a single hardware-accelerated `Canvas` per display row (keeping full hover tooltips and click-to-edit hit testing).
  - Switched **Lineups** to lazy row rendering, precomputed dashboard lineup counts once per render, and softened card shadows for faster compositing.

## 2026-12-27 23:20 · 1.2.4
- Added live loading and syncing indicators to **Lineups**, **Dashboards**, **Rules & Conditions**, the **sidebar**, and every loading thumbnail — no more blank/empty views with no sign of life.
- Added manual per-section refresh buttons in **Lineups** and **Dashboards**.
- Fixed dashboard thumbnail merging so parallel lineup fetches never overwrite a valid preview URL with an empty string.

## 2026-12-27 23:15 · 1.2.3
- Redesigned **Settings** (`⌘,`) into a clean 4-tab macOS window with no cramped scrolling:
  - **Connection:** Live server status banner, URL & connection test with inline result, Keychain-backed account fields, **Save & Reconnect**, and **Sign Out**.
  - **Integrations:** Optional MCP Bearer token with clear unlocked-feature badges and **Clear Token**, plus Home Assistant entity count & manual refresh.
  - **Sync & Cache:** Auto-refresh cadence, live SSE status pill & toggle, **Clear Cache**, and **Show in Finder** for saved presets.
  - **Appearance:** Visual 3-card theme picker (*Follow System*, *Paper Light*, *Charcoal Dark*) and an **About** summary card.

## 2026-12-27 23:12 · 1.2.2
- Removed the cryptic always-on `Staged` toggle from the Fleet Schedule day picker row.
- Added a clear **Live on Tesserae** vs. **After Deploy** comparison banner inside **Fleet Schedule** that only appears when you actually have unpublished local edits — explaining how many changes are waiting, offering a quick **Review & Deploy…** button, and accurately switching between the true deployed server baseline and your pending edits.

## 2026-12-27 22:46 · 1.2.1
- Fixed missing panel preview thumbnails after instant cached launch (thumbnails now retry automatically once the live session authenticates instead of stopping after an early pre-auth request).
- Added a persistent thumbnail disk cache and ImageIO WebP fallback so panel previews display instantaneously on launch alongside your cached schedule.

## 2026-12-27 22:40 · 1.2.0
- Instant launch with local snapshot caching: **Tesserae Desk** now opens straight into your last-known panels, schedules, and dashboards immediately (no 4–5s blocking loading screen or login flash), and refreshes live data silently in the background.
- True section-level partial refreshes: Fleet Overview, Lineups, Dashboards, Rules & Conditions (HA entities), and per-display battery telemetry each sync independently with subtle inline progress badges.
- Automatic background refresh when switching sections or returning from **New Lineup**, the **Lineup Editor**, or **Deploy Review**, without losing staged edits.
- First-time launches still show the connecting splash only until the fast `view.json` status arrives instead of waiting for every lineup detail.

## 2026-12-27 22:37 · 1.1.1
- Removed the brief login prompt flash on launch when your password is already saved in Keychain — a clean connecting splash now stays visible until live data finishes loading (sign-in only appears if credentials are missing or connection fails).
- Fixed **Fleet Schedule** briefly showing all displays as "Paused" during initial fetch; it now shows explicit **Refreshing… / Loading schedule…** indicators and loads lineup details in parallel for much faster startup.
- Fixed 2×15m rotations (like two panels sharing a rotation) so both steps alternate visibly instead of rendering as a single color.
- Updated bar summary pills to show actual step dwells (e.g. `4×15m`) and avoid repeating `"every 15 min"` when already in the lineup name.

## 2026-12-27 22:33 · 1.1.0
- Redesigned **Fleet Schedule** as a hybrid step-slice timeline and compact fleet table:
  - Replaced flat blue bars with alternating dashboard-colored cadence slices (hover any slice to see its exact time range, dashboard name, and dwell; click to edit).
  - Replaced repeated per-row red dots with a single continuous vertical **Now** line and one floating time badge on the axis.
  - Added a right-aligned **Next Change** column showing the exact upcoming push time, countdown, and next dashboard name.
  - Click any display row to expand its full step sequence (highlighting what's showing right now), refreshes/day, quiet hours, and quick **Push Now / Edit / Open Panel** buttons.

## 2026-12-27 22:30 · 1.0.3
- Fixed the macOS 26 toolbar title clipping bug by switching to native `.navigationTitle` and `.navigationSubtitle` (moving the last-synced timestamp out of the action pill so toolbar buttons breathe cleanly).

## 2026-12-27 22:25 · 1.0.2
- Warn in **New Lineup**, the **Lineup Editor**, and the **Deploy** review sheet whenever a schedule overlaps a display's quiet hours, showing the exact overlapping times.
- Added explicit **Start / End / Every** labels, a live midnight-wrap summary (active duration and sleep gap), and a 24-hour preview bar with hatched quiet hours directly inside **New Lineup**.
- Slightly enlarged the **New Lineup** sheet so the Name field and preview fit comfortably without clipping.

## 2026-12-27 22:20 · 1.0.1
- Fixed refreshing live data from Tesserae's `view.json` schedule endpoint (aligned field names for clock, link status, quiet hours, next update, and window details).
- Show exact field paths if a server response ever fails to decode.
- Moved the built app to `build/Tesserae Desk.app`, added Atelier project integration (`build.sh`, `README.md`, `WHATSNEW.md`), and enabled Developer ID signing with Hardened Runtime.

## 2026-12-27 22:17 · 1.0.0
- Initial release of Tesserae Desk with Fleet Overview, 24-hour visual timeline, Display Detail with battery charts, staged lineup editing with conflict checks and Deploy review, Rules & Conditions builder with live testing, Dashboards gallery, live SSE Activity Log, and local Presets.
