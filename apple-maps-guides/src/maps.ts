import { runAppleScript } from "./runtime.js";

/** German-specific replacements applied before generic diacritic stripping. */
const GERMAN_MAP: Record<string, string> = {
  ä: "ae", ö: "oe", ü: "ue", ß: "ss",
  Ä: "Ae", Ö: "Oe", Ü: "Ue",
};

/** Replace diacritics and special characters with ASCII equivalents. */
function toAscii(s: string): string {
  // German-specific transliterations first
  let out = s.replace(/[äöüßÄÖÜ]/g, (ch) => GERMAN_MAP[ch] ?? ch);
  // Strip remaining combining marks (é→e, ñ→n, etc.)
  out = out.normalize("NFD").replace(/[\u0300-\u036f]/g, "");
  return out;
}

/**
 * Quit and relaunch the macOS Maps app, then wait for its window. Called at
 * the entry point of every skill invocation to start from a clean UI state.
 */
export async function restartMaps(): Promise<void> {
  const result = await runAppleScript("restart_maps.applescript", [], 60_000);
  if (!result.ok) {
    throw new Error(
      `restart_maps failed (code ${result.code}): ${result.stderr.trim() || result.stdout.trim()}`,
    );
  }
}

/**
 * Read existing Guide names from the macOS Maps sidebar via UI scripting.
 * Closes the sidebar / popovers / place cards before returning.
 */
export async function listGuides(): Promise<string[]> {
  const result = await runAppleScript("list_guides.applescript", [], 90_000);
  if (!result.ok) {
    throw new Error(
      `list_guides failed (code ${result.code}): ${result.stderr.trim() || result.stdout.trim()}`,
    );
  }
  return result.stdout
    .split(/\r?\n/)
    .map((s) => s.trim())
    .filter((s) => s.length > 0);
}

/**
 * Create a new Guide in macOS Maps with the given name. The caller is
 * responsible for deduplication (see `findMatchingGuide`). Closes the
 * sidebar / popovers / place cards before returning.
 * @param name Guide name to create.
 */
export async function createGuide(name: string): Promise<void> {
  const result = await runAppleScript(
    "create_guide.applescript",
    [name],
    180_000,
  );
  if (!result.ok) {
    throw new Error(
      `create_guide('${name}') failed (code ${result.code}): ${result.stderr.trim() || result.stdout.trim()}`,
    );
  }
}

/**
 * Add a place to an existing Guide via the Maps in-app search modal. The
 * place is selected by name (no coordinates required). Closes the sidebar /
 * popovers / place cards before returning.
 * @param args Object with the place name and the target guide name.
 */
export async function addPlaceToGuide(args: {
  placeName: string;
  guideName: string;
}): Promise<void> {
  const trimmedPlace = args.placeName.trim();
  const trimmedGuide = args.guideName.trim();
  const placeQuery =
    trimmedPlace.toLowerCase().includes(trimmedGuide.toLowerCase())
      ? trimmedPlace
      : `${trimmedPlace}, ${trimmedGuide}`;

  const result = await runAppleScript(
    "add_to_guide.applescript",
    [toAscii(placeQuery), trimmedGuide],
    180_000,
  );
  if (!result.ok) {
    throw new Error(
      `add_to_guide('${trimmedPlace}' -> '${trimmedGuide}') failed (code ${result.code}): ${result.stderr.trim() || result.stdout.trim()}`,
    );
  }
}
