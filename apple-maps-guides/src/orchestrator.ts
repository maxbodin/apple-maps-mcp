import {
  listGuides,
  createGuide,
  addPlaceToGuide,
  restartMaps,
} from "./maps.js";

/** A place supplied by the calling agent, already disambiguated. */
export interface PlaceInput {
  /** Canonical name to type into the Maps in-app search. */
  name: string;
  /** Target city; also the Guide name (case-insensitive match against existing guides). */
  city: string;
  /** Optional country, appended to the in-app search query for extra disambiguation. */
  country?: string;
}

/** Summary returned by `processPlaces`. */
export interface ProcessSummary {
  cities: {
    city: string;
    guide: string;
    guideCreated: boolean;
    added: { name: string }[];
    failed: { name: string; error: string }[];
  }[];
}

/**
 * Case-insensitive lookup of `city` in an existing guide list.
 * @param city Target city name.
 * @param existing Existing guide names read from Maps.
 */
function findMatchingGuide(
  city: string,
  existing: string[],
): string | undefined {
  const target = city.trim().toLowerCase();
  return existing.find((g) => g.trim().toLowerCase() === target);
}

/**
 * Bucket places by city (case-insensitive key, original casing preserved
 * from the first occurrence).
 * @param places Agent-supplied places.
 */
function groupByCity(
  places: PlaceInput[],
): { city: string; places: PlaceInput[] }[] {
  const map = new Map<string, { city: string; places: PlaceInput[] }>();
  for (const p of places) {
    const key = p.city.trim().toLowerCase();
    let bucket = map.get(key);
    if (!bucket) {
      bucket = { city: p.city.trim(), places: [] };
      map.set(key, bucket);
    }
    bucket.places.push(p);
  }
  return [...map.values()];
}

/**
 * End-to-end orchestrator: restart Maps, group by city, ensure a Guide
 * exists for each city, add each place to its Guide, then return a
 * structured summary. The calling agent is responsible for disambiguating
 * names (e.g. translating "Eisbären Berlin" -> "Mercedes-Benz Arena") and
 * for assigning the correct city.
 * @param places Pre-disambiguated places from the agent.
 */
export async function processPlaces(
  places: PlaceInput[],
): Promise<ProcessSummary> {
  await restartMaps();

  const groups = groupByCity(places);
  const existing = await listGuides();
  const cities: ProcessSummary["cities"] = [];

  for (const group of groups) {
    let guideName = findMatchingGuide(group.city, existing);
    let created = false;
    if (!guideName) {
      await createGuide(group.city);
      guideName = group.city;
      existing.push(group.city);
      created = true;
    }

    const added: { name: string }[] = [];
    const failed: { name: string; error: string }[] = [];
    for (const place of group.places) {
      const searchName = place.country
        ? `${place.name}, ${place.country}`
        : place.name;
      try {
        await addPlaceToGuide({ placeName: searchName, guideName });
        added.push({ name: place.name });
      } catch (err) {
        failed.push({ name: place.name, error: (err as Error).message });
        try {
          await restartMaps();
        } catch {}
      }
    }

    cities.push({
      city: group.city,
      guide: guideName,
      guideCreated: created,
      added,
      failed,
    });
  }

  return { cities };
}
