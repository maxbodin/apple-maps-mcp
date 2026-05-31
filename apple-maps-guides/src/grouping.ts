import type { Place } from "./geocode.js";

/** A bucket of places sharing the same resolved city. */
export interface CityGroup {
  city: string;
  places: Place[];
}

/**
 * Group resolved places by city using a case-insensitive key. Places without
 * a resolved `city` are bucketed under the placeholder `Unknown`.
 * @param places Array of geocoded places.
 */
export function groupByCity(places: Place[]): CityGroup[] {
  const map = new Map<string, CityGroup>();
  for (const p of places) {
    const key = (p.city ?? "__unknown__").trim().toLowerCase();
    const display = p.city?.trim() || "Unknown";
    let group = map.get(key);
    if (!group) {
      group = { city: display, places: [] };
      map.set(key, group);
    }
    group.places.push(p);
  }
  return [...map.values()];
}

/**
 * Normalise a guide name for case-insensitive equality.
 * @param name Raw guide name.
 */
export function normalizeGuideName(name: string): string {
  return name.trim().toLowerCase();
}

/**
 * Return the existing guide name that matches `city` (case-insensitive), or
 * undefined when no guide matches.
 * @param city Target city display name.
 * @param existing Existing guide names read from Maps.
 */
export function findMatchingGuide(
  city: string,
  existing: string[],
): string | undefined {
  const target = normalizeGuideName(city);
  return existing.find((g) => normalizeGuideName(g) === target);
}
