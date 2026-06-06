---
name: apple-maps-guides
description: 'Add places to Apple Maps Guides on macOS, organized one Guide per city. Use when the user wants to save, file, organize, or add a list of locations / POIs / restaurants / landmarks into Apple Maps Guides; bookmark places per city; build city travel guides; or "add these to my guides". Drives the macOS Maps app via the apple-maps-guides MCP server. Requires Maps app running and Accessibility permission.'
argument-hint: 'Comma- or newline-separated location names'
---

# Apple Maps Guides - Add places, one Guide per city

## When to Use

Trigger this skill whenever the user wants to:

- "Add these places to my Apple Maps Guides"
- "Save these locations in Maps, grouped by city"
- "Build a city guide for X, Y, Z"
- Bookmark a batch of restaurants / sights / shops into per-city guides

Do **not** use this skill for: navigation / directions, single-pin drops, sharing guides, or any non-macOS target.

## Requirements

- macOS, with the **Maps** app **running and frontmost-able**
- **Accessibility permission** granted to the terminal / host process that runs the MCP server (System Settings -> Privacy & Security -> Accessibility)
- The `apple-maps-guides` MCP server registered (see project README)

## Available Tools (MCP `apple-maps-guides`)

| Tool | Purpose |
|---|---|
| `list_guides()` | Read existing Guide names from the Maps Library popover |
| `create_guide(name)` | Create a new Guide. Do not call `create_guide` directly without first checking `list_guides`. |
| `add_place_to_guide({ placeName, guideName })` | Add a place to an existing Guide via the in-app search modal |
| `process_prompt({ places })` | One-shot: restart Maps -> ensure a guide per city -> add each place; returns a structured summary |

Every UI-driving tool dismisses any open popover / sheet / place card and hides the sidebar before returning, so the Maps app is always left clean.

## Procedure

**You (the agent) are the geocoder.** The MCP does no name resolution. For every user-supplied label you must decide:

- the **canonical name** Apple Maps will recognise in its search field, and
- the **city** that name belongs to (also used as the Guide name).

Translate aliases / events / sports teams / transit routes to the underlying venue or landmark. **Stay current on renames** (e.g. Mercedes-Benz Arena Berlin was renamed Uber Arena in 2024). Examples:

| User says | You send |
|---|---|
| "Eisbären Berlin" | `{ name: "Uber Arena", city: "Berlin" }` |
| "Alte Försterei" | `{ name: "Stadion An der Alten Försterei", city: "Berlin" }` |
| "Tour Eiffel" | `{ name: "Tour Eiffel", city: "Paris" }` |
| "BVG F10" | `{ name: "Fähre F10 Wannsee - Kladow", city: "Berlin" }` |
| "Park Güell" | `{ name: "Park Güell", city: "Barcelona" }` |

### Ask before adding when the place is ambiguous

**Always pause and ask the user for clarification** before sending a query when:

- The user-supplied label is an alias, abbreviation, brand, team, event, transit route, or boat/ferry line that could resolve to multiple venues (e.g. "Mercedes-Benz Arena" - Berlin vs Shanghai vs Stuttgart; "the stadium" with no context; "F10" with no agency).
- You're not sure which city the place belongs to.
- The venue may have been renamed and you're unsure of the current name.
- A short generic name ("Ferry", "Arena", "Park") could collide with unrelated businesses in Maps search (e.g. "Ferry" → "Jean-Ferry Photography").
- The user gave one bundled phrase that mixes a team and a venue ("Eisbären Berlin" - is the user asking for the team's home arena, the club office, or a fan store?).

Propose the specific canonical name + city you intend to use and wait for confirmation. Do **not** silently guess; a wrong guess pins the wrong location into the user's guide and is annoying to clean up.

### Steps

1. **Extract & disambiguate.** Parse the prompt into a deduplicated array of `{ name, city, country? }` objects. Add `country` only when the city name is ambiguous worldwide (e.g. `"Cambridge"`).
2. **Call `process_prompt({ places })`.** It restarts Maps, groups by city, checks existing guides via `list_guides`, creates missing ones, and adds each place via the in-app search modal.
3. **Granular fallback.** Only if the user asks for a preview, dry-run, or partial action:
   1. `list_guides()` to show existing buckets.
   2. `create_guide(city)` per missing city.
   3. `add_place_to_guide({ placeName, guideName })` per place.
4. **Dedup rule.** A guide is reused when its name equals the supplied city, case-insensitive, after trimming. `process_prompt` enforces this.
5. **Failures.** A place lands in `failed` when the in-app search returns no result for `name` (sometimes `name, country`). On failure, propose a better name (more specific, English vs local, full address) and ask the user whether to retry.
6. **Result selection.** `add_place_to_guide` types your `name` into Maps search and picks the result whose row text (visible name + address) best matches the query by token overlap, not just the first hit. Therefore: include enough distinctive tokens in `name` to outscore unrelated hits (e.g. `"Uber Arena Berlin"`, not just `"Arena"`).
7. **Final report.** Concise summary:
   - Guides created (new) vs reused
   - Places added per guide
   - Places that failed, with the error string

## Constraints

- Never invent a city. If you cannot confidently assign one, ask the user.
- Never split a city across multiple guides in a single run.
- Do not call `create_guide` directly without first checking `list_guides` (or simply use `process_prompt`, which handles it).
- Do not delete, rename, or modify existing guides - this skill is additive only.
- Do not pass the raw user label when you know a better canonical name; the MCP types your `name` verbatim into Maps search.

## Example

User prompt:
> Add Tour Eiffel, Louvre, Sagrada Familia, Park Güell to my Apple Maps guides.

Agent:
1. Build:
   ```json
   [
     { "name": "Tour Eiffel",     "city": "Paris" },
     { "name": "Louvre",          "city": "Paris" },
     { "name": "Sagrada Familia", "city": "Barcelona" },
     { "name": "Park Güell",      "city": "Barcelona" }
   ]
   ```
2. Call `process_prompt({ places })`.
3. Report:
   - Guide **Paris** (created): added Tour Eiffel, Louvre
   - Guide **Barcelona** (created): added Sagrada Familia, Park Güell
   - 0 failures
