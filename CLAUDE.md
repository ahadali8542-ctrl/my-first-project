# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

This is a single-file, zero-dependency daily habit tracker web app (`habit-tracker.html`). No build step, no package manager, no compilation — open the file directly in any modern browser.

## Running the App

```bash
# Open directly in a browser (Linux)
xdg-open habit-tracker.html

# Or serve locally to avoid any file:// restrictions
python3 -m http.server 8080
# then visit http://localhost:8080/habit-tracker.html
```

There are no build, lint, or test commands — none are configured.

## Architecture

Everything lives in `habit-tracker.html` (~830 lines), structured in three inline sections:

1. **CSS (lines 7–419)** — dark-theme design system using CSS custom properties (`--bg-primary`, `--accent-purple`, etc.), Flexbox/Grid layouts, and named animations (`pop`, `slideUp`).

2. **HTML (lines 420–514)** — shell markup with three tab panels (`#today-page`, `#calendar-page`, `#stats-page`) and a modal (`#day-modal`). Tab switching is handled entirely in JS; the HTML is mostly empty containers populated at runtime.

3. **JavaScript (lines 515–830)** — no framework, no modules. Key globals:
   - `HABITS` array — the five tracked habits, each with `id`, `name`, `icon`, `description`. Adding or removing habits means editing this array.
   - `habitData` object — persisted to `localStorage` as `habitTrackerData`. Shape: `{ "YYYY-MM-DD": { habitId: boolean, … } }`.
   - `showTab(tabName)` — switches the active view and re-renders it.
   - `renderToday()`, `renderCalendar()`, `renderStats()` — full re-renders called on every tab switch; no incremental DOM updates.
   - `calculateStreak(habitId)` — walks backward up to 365 days; treats "today" specially (not yet counted as missed).
   - `showDayModal(dateStr)` — populates and opens the detail modal.

## Key Conventions

- **All habits are hardcoded** in the `HABITS` array near line 520. There is no settings UI or dynamic habit management.
- **Date keys** use `YYYY-MM-DD` format, derived from `new Date().toISOString().split('T')[0]` or the local date helper `getLocalDateStr()`.
- **No external requests** — the app is fully offline-capable; don't introduce CDN or fetch calls.
- **State is always re-derived from `habitData`** on render; there is no separate in-memory state layer to keep in sync.
