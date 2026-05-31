# apple-maps-guides

**MCP server** and **skill** that adds places to the macOS **Maps** app's Guides, one Guide per city. The agent extracts location names from the user prompt, geocodes them (Nominatim / OpenStreetMap), groups them by city, ensures a matching Guide exists, and adds each place via the Maps in-app search modal.

> ⚠️ Apple Maps has no public API for Guides. Writes are performed via
> AppleScript UI scripting. Fragile by nature: requires Accessibility
> permission and may need calibration after macOS major updates. The current
> AppleScripts target a French Maps locale (macOS Tahoe and later) but
> English / Spanish / German sidebar and menu labels are also wired in.

## Layout

```
.
├── apple-maps-guides/                   # MCP server (TypeScript / Bun)
│   ├── package.json
│   ├── tsconfig.json
│   └── src/
│       ├── index.ts                     # MCP entry, tool registration
│       ├── runtime.ts                   # process spawn helpers
│       ├── geocode.ts                   # Nominatim wrapper
│       ├── grouping.ts                  # group/dedup by city
│       ├── maps.ts                      # AppleScript wrappers
│       ├── orchestrator.ts              # process_prompt logic
│       └── applescript/
│           ├── restart_maps.applescript
│           ├── list_guides.applescript
│           ├── create_guide.applescript
│           └── add_to_guide.applescript
├── .github/skills/apple-maps-guides/SKILL.md
└── .vscode/mcp.json                     # MCP registration for VS Code
```

## Setup

1. **Install dependencies**
   ```sh
   cd apple-maps-guides
   bun install
   bun run typecheck
   ```
   No build step is required; the MCP server runs directly through Bun.

2. **Grant Accessibility permission** to the process that runs `bun`
   (VS Code, your terminal, etc.):
   System Settings -> Privacy & Security -> Accessibility -> add and enable.

3. **Open Maps** at least once so the app has a window. The skill restarts
   Maps at the start of every run to guarantee a clean UI state.

4. **Reload VS Code.** The MCP server registers via `.vscode/mcp.json` and
   the skill via `.github/skills/apple-maps-guides/SKILL.md`.

## Usage

In chat:

> Add Tour Eiffel, Louvre, Sagrada Familia, and Park Güell to my Apple Maps guides.

The agent will invoke the `apple-maps-guides` skill, which calls `process_prompt` on the MCP. Expected outcome: two Guides ("Paris", "Barcelona") created (or reused if present), each populated.

## MCP Tools

| Tool | Purpose |
|---|---|
| `resolve_places(names)` | Geocode names via Nominatim |
| `group_by_city(places)` | Bucket places by city |
| `list_guides()` | Read Guide names from the Maps Library popover |
| `create_guide(name)` | Create a new Guide |
| `add_place_to_guide({ placeName, guideName })` | Add a place to an existing Guide (in-app search modal, no coordinates needed) |
| `process_prompt(names)` | End-to-end orchestrator: restart Maps -> geocode -> group -> ensure guide per city -> add each place |

After every tool call that drives the Maps UI (`list_guides`, `create_guide`, `add_place_to_guide`, `process_prompt`), the AppleScripts dismiss any open popover / sheet / place card and hide the sidebar, leaving Maps in a clean state.

## Notes

- **No persistence.** Dedup is performed by reading the live state of the
  Maps app (`list_guides`) on every run.
- **Locale coverage.** AppleScripts include English / French / Spanish /
  German menu labels. Extend the `viewMenus` / `showItems` / `hideItems`
  arrays in `src/applescript/*.applescript` to add more.
- **Sequential geocoding.** Nominatim TOS allows 1 req/s; the server
  throttles requests automatically.
- **Maps app version.** Verified against macOS Tahoe (mid-2025+). Earlier
  Big Sur / Monterey / Sonoma releases used a different sidebar layout and
  are not supported.

## Verification

```sh
# 1. tools/list smoke test
echo '{"jsonrpc":"2.0","id":1,"method":"tools/list"}' \
  | bun run apple-maps-guides/src/index.ts

# 2. Geocoder smoke test
cd apple-maps-guides && bun -e "import('./src/geocode.ts').then(m => m.geocodeOne('Tour Eiffel').then(console.log))"

# 3. Read current guides (Maps must be running)
osascript apple-maps-guides/src/applescript/list_guides.applescript
```
