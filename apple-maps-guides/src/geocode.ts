import { z } from "zod";

/** Zod schema for a geocoded place. */
export const PlaceSchema = z.object({
  query: z.string(),
  ok: z.boolean(),
  source: z.string().optional(),
  name: z.string().optional(),
  address: z.string().optional(),
  city: z.string().optional(),
  country: z.string().optional(),
  countryCode: z.string().optional(),
  administrativeArea: z.string().optional(),
  lat: z.number().optional(),
  lon: z.number().optional(),
  error: z.string().optional(),
});

/** A geocoded place returned by the Nominatim backend. */
export type Place = z.infer<typeof PlaceSchema>;

// Geocoding backend: Nominatim (OpenStreetMap).
//
// Rationale: Apple's CLGeocoder / MKLocalSearch do not function reliably from
// a plain command-line binary (they require an .app bundle with the right
// usage-description keys). Nominatim is keyless, returns city/country in the
// `address` field, and is sufficient for "group by city" workflows.
//
// TOS: max 1 request/sec, descriptive User-Agent required.
const NOMINATIM_URL = "https://nominatim.openstreetmap.org/search";
const USER_AGENT =
  "apple-maps-guides/0.1 (local MCP for Apple Maps Guides)";
const MIN_REQUEST_INTERVAL_MS = 1100;

let lastRequestAt = 0;

/**
 * Block until enough time has elapsed since the previous Nominatim call to
 * stay within the public-instance rate limit (1 req/s).
 */
async function throttle(): Promise<void> {
  const now = Date.now();
  const wait = lastRequestAt + MIN_REQUEST_INTERVAL_MS - now;
  if (wait > 0) await new Promise((r) => setTimeout(r, wait));
  lastRequestAt = Date.now();
}

interface NominatimAddress {
  city?: string;
  town?: string;
  village?: string;
  municipality?: string;
  county?: string;
  state?: string;
  country?: string;
  country_code?: string;
  [k: string]: string | undefined;
}

interface NominatimResult {
  display_name: string;
  lat: string;
  lon: string;
  name?: string;
  address?: NominatimAddress;
}

/**
 * Pick the best "city" candidate from a Nominatim address payload, falling
 * back through town/village/municipality/county/state.
 * @param addr Raw Nominatim address object.
 */
function extractCity(addr: NominatimAddress | undefined): string | undefined {
  if (!addr) return undefined;
  return (
    addr.city ??
    addr.town ??
    addr.village ??
    addr.municipality ??
    addr.county ??
    addr.state
  );
}

/**
 * Geocode a single free-form location string via Nominatim.
 * @param query Free-form place name (e.g. "Tour Eiffel").
 */
export async function geocodeOne(query: string): Promise<Place> {
  await throttle();
  const url = new URL(NOMINATIM_URL);
  url.searchParams.set("q", query);
  url.searchParams.set("format", "json");
  url.searchParams.set("addressdetails", "1");
  url.searchParams.set("limit", "1");

  try {
    const res = await fetch(url.toString(), {
      headers: { "User-Agent": USER_AGENT, "Accept-Language": "en" },
    });
    if (!res.ok) {
      return {
        query,
        ok: false,
        error: `nominatim http ${res.status}: ${res.statusText}`,
      };
    }
    const items = (await res.json()) as NominatimResult[];
    const item = items[0];
    if (!item) return { query, ok: false, error: "no-results" };

    const lat = Number.parseFloat(item.lat);
    const lon = Number.parseFloat(item.lon);
    const city = extractCity(item.address);
    const result: Place = {
      query,
      ok: Number.isFinite(lat) && Number.isFinite(lon) && !!city,
      source: "nominatim",
      name: item.name ?? item.display_name.split(",")[0]?.trim(),
      address: item.display_name,
      city,
      country: item.address?.country,
      countryCode: item.address?.country_code?.toUpperCase(),
      administrativeArea: item.address?.state,
      lat,
      lon,
    };
    if (!result.ok) result.error = "missing-city-or-coords";
    return result;
  } catch (err) {
    return { query, ok: false, error: `nominatim: ${(err as Error).message}` };
  }
}

/**
 * Geocode many queries sequentially (rate-limit-friendly).
 * @param queries Array of free-form place names.
 */
export async function geocodeMany(queries: string[]): Promise<Place[]> {
  const out: Place[] = [];
  for (const q of queries) {
    out.push(await geocodeOne(q));
  }
  return out;
}
