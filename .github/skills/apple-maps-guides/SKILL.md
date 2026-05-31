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

Do **not** use this skill for: navigation / directions, single-pin drops,
sharing guides, or any non-macOS target.

## Requirements

- macOS, with the **Maps** app **running and frontmost-able**
- **Accessibility permission** granted to the terminal / host process that
  runs the MCP server (System Settings -> Privacy & Security -> Accessibility)
- The `apple-maps-guides` MCP server registered (see project README)

## Available Tools (MCP `apple-maps-guides`)

| Tool | Purpose |
|---|---|
| `resolve_places(names)` | Geocode names via Nominatim -> `{ name, address, city, country, lat, lon }` |
| `group_by_city(places)` | Bucket resolved places by city |
| `list_guides()` | Read existing Guide names from the Maps Library popover |
| `create_guide(name)` | Create a new Guide |
| `add_place_to_guide({ placeName, guideName })` | Add a place to an existing Guide via the in-app search modal (no coordinates required) |
| `process_prompt(names)` | One-shot: restart Maps -> geocode -> group -> ensure guide per city -> add each place; returns a structured summary |

Every UI-driving tool dismisses any open popover / sheet / place card and
hides the sidebar before returning, so the Maps app is always left clean.

## Procedure

1. **Extract names.** Parse the user prompt into a deduplicated array of
   location strings. Preserve the user's casing. Do not invent names.
2. **Prefer one-shot.** In the common case, call `process_prompt({ names })`.
   It restarts Maps, then geocodes -> groups -> checks existing guides ->
   creates missing ones -> adds each place. Report the returned summary
   verbatim to the user.
3. **Fallback (granular).** If the user wants a preview, dry-run, or partial
   action, chain the tools manually:
   1. `resolve_places(names)` -> present resolved + unresolved.
   2. `group_by_city(places)` -> show the planned per-city buckets.
   3. `list_guides()` -> identify which cities already have a matching guide
      (case-insensitive name equality). For each city without a match call
      `create_guide(city)`, then for each place call
      `add_place_to_guide({ placeName, guideName })`.
4. **Dedup rule.** A guide is considered existing when its name equals a
   resolved city name, case-insensitive, after trimming. Never create a guide
   that would duplicate an existing one. The MCP applies this rule already
   inside `process_prompt`.
5. **Unresolved places.** Always surface places that geocoding failed for
   (missing city or coordinates). Ask the user whether to retry with a more
   specific query (e.g. "Louvre, Paris" instead of "Louvre") or skip.
6. **Final report.** Present a concise summary:
   - Guides created (new) vs reused (existing)
   - Places added per guide
   - Places that failed, with the error string
   - Unresolved input names

## Constraints

- Never invent coordinates, addresses, or guide names - use only tool outputs.
- Never split a city across multiple guides in a single run.
- Do not call `create_guide` without first confirming via `list_guides` (or
  using `process_prompt`, which handles it).
- Do not delete, rename, or modify existing guides - this skill is additive
  only.

## Example

User prompt:
> Add Tour Eiffel, Louvre, Sagrada Familia, Park Güell to my Apple Maps guides.

Agent:
1. Names -> `["Tour Eiffel", "Louvre", "Sagrada Familia", "Park Güell"]`
2. Call `process_prompt({ names })`
3. Report:
   - Guide **Paris** (created): added Tour Eiffel, Louvre
   - Guide **Barcelona** (created): added Sagrada Familia, Park Güell
   - 0 failures, 0 unresolved
