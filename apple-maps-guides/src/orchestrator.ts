import { geocodeMany, type Place } from "./geocode.js";
import { groupByCity, findMatchingGuide } from "./grouping.js";
import {
  listGuides,
  createGuide,
  addPlaceToGuide,
  restartMaps,
} from "./maps.js";

/** Summary returned by `processNames`. */
export interface ProcessSummary {
  resolved: Place[];
  unresolved: Place[];
  cities: {
    city: string;
    guide: string;
    guideCreated: boolean;
    added: { name: string }[];
    failed: { name: string; error: string }[];
  }[];
}

/**
 * End-to-end orchestrator: restart Maps, resolve names, group by city, ensure
 * a Guide exists for each city, add each place to its Guide, then return a
 * structured summary.
 * @param names Free-form location names extracted from the user prompt.
 */
export async function processNames(names: string[]): Promise<ProcessSummary> {
  await restartMaps();

  const places = await geocodeMany(names);
  const resolved = places.filter(
    (p) => p.ok && p.city && p.lat != null && p.lon != null,
  );
  const unresolved = places.filter(
    (p) => !(p.ok && p.city && p.lat != null && p.lon != null),
  );

  const groups = groupByCity(resolved);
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
      try {
        await addPlaceToGuide({
          placeName: place.name ?? place.query,
          guideName,
        });
        added.push({ name: place.name ?? place.query });
      } catch (err) {
        failed.push({
          name: place.name ?? place.query,
          error: (err as Error).message,
        });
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

  return { resolved, unresolved, cities };
}
