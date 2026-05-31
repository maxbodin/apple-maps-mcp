# apple-maps-guides

**MCP server** and **skill** that adds places to the macOS **Maps** app's Guides, one Guide per city. The calling agent disambiguates each user-supplied label into `{ name, city }`, and the MCP drives Apple Maps via AppleScript UI scripting to create/reuse a Guide per city and add each place via the in-app search modal.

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

The agent invokes the `apple-maps-guides` skill, decides the canonical name
and city for each label, and calls `process_prompt({ places })`. Expected
outcome: two Guides ("Paris", "Barcelona") created (or reused if present),
each populated.

## How geocoding works

There is no geocoder in the MCP. The **calling agent** maps each user label
to `{ name, city, country? }` using world knowledge, then sends the
structured array to `process_prompt`. This eliminates the wrong-hamlet
matches that a public Nominatim lookup produced (e.g. `"Alte Försterei"`
matching a Mecklenburg hamlet instead of the FC Union Berlin stadium) and
removes the network dependency.

## MCP Tools

| Tool | Purpose |
|---|---|
| `list_guides()` | Read Guide names from the Maps Library popover |
| `create_guide(name)` | Create a new Guide |
| `add_place_to_guide({ placeName, guideName })` | Add a place to an existing Guide (in-app search modal) |
| `process_prompt({ places })` | End-to-end: restart Maps -> ensure guide per city -> add each place. `places: [{ name, city, country? }]` |

After every tool call that drives the Maps UI, the AppleScripts dismiss any open popover / sheet / place card and hide the sidebar, leaving Maps in a clean state.

## Notes

- **No persistence.** Dedup is performed by reading the live state of the
  Maps app (`list_guides`) on every run.
- **Locale coverage.** AppleScripts include English / French / Spanish /
  German menu labels. Extend the `viewMenus` / `showItems` / `hideItems`
  arrays in `src/applescript/*.applescript` to add more.
- **Maps app version.** Verified against macOS Tahoe (mid-2025+). Earlier
  Big Sur / Monterey / Sonoma releases used a different sidebar layout and
  are not supported.

## Verification

```sh
# 1. tools/list smoke test
echo '{"jsonrpc":"2.0","id":1,"method":"tools/list"}' \
  | bun run apple-maps-guides/src/index.ts

# 2. Read current guides (Maps must be running)
osascript apple-maps-guides/src/applescript/list_guides.applescript
```
