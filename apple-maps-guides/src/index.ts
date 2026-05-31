#!/usr/bin/env bun
import { Server } from "@modelcontextprotocol/sdk/server/index.js";
import { StdioServerTransport } from "@modelcontextprotocol/sdk/server/stdio.js";
import {
  CallToolRequestSchema,
  ListToolsRequestSchema,
} from "@modelcontextprotocol/sdk/types.js";
import { listGuides, createGuide, addPlaceToGuide } from "./maps.js";
import { processPlaces, type PlaceInput } from "./orchestrator.js";

const server = new Server(
  { name: "apple-maps-guides", version: "0.2.0" },
  { capabilities: { tools: {} } },
);

const TOOLS = [
  {
    name: "list_guides",
    description:
      "Read existing Guide names from the macOS Maps app via UI scripting. The Maps app must be running and have Accessibility permission granted to the host process.",
    inputSchema: { type: "object", properties: {} },
  },
  {
    name: "create_guide",
    description:
      "Create a new Guide in the macOS Maps app with the given name. Idempotency is the caller's responsibility - check list_guides first.",
    inputSchema: {
      type: "object",
      properties: { name: { type: "string", minLength: 1 } },
      required: ["name"],
    },
  },
  {
    name: "add_place_to_guide",
    description:
      "Search for a place by name inside the Maps in-app modal and add it to the named Guide. The guide must already exist.",
    inputSchema: {
      type: "object",
      properties: {
        placeName: { type: "string", minLength: 1 },
        guideName: { type: "string", minLength: 1 },
      },
      required: ["placeName", "guideName"],
    },
  },
  {
    name: "process_prompt",
    description:
      "End-to-end: restart Maps, group agent-supplied places by city, ensure a Guide per city (creating if absent), and add each place to its city's Guide. The agent is the sole authority on naming and city assignment - this tool does no geocoding.",
    inputSchema: {
      type: "object",
      properties: {
        places: {
          type: "array",
          items: {
            type: "object",
            properties: {
              name: {
                type: "string",
                minLength: 1,
                description:
                  "Canonical name to type into the Maps in-app search (e.g. 'Stadion An der Alten Försterei').",
              },
              city: {
                type: "string",
                minLength: 1,
                description: "Target city; also the Guide name.",
              },
              country: {
                type: "string",
                description:
                  "Optional country, appended to the search query for extra disambiguation.",
              },
            },
            required: ["name", "city"],
          },
        },
      },
      required: ["places"],
    },
  },
];

server.setRequestHandler(ListToolsRequestSchema, async () => ({ tools: TOOLS }));

server.setRequestHandler(CallToolRequestSchema, async (request) => {
  const { name, arguments: rawArgs } = request.params;
  const args = (rawArgs ?? {}) as Record<string, unknown>;
  try {
    switch (name) {
      case "list_guides": {
        const guides = await listGuides();
        return jsonResult({ guides });
      }
      case "create_guide": {
        const guideName = requireString(args, "name");
        await createGuide(guideName);
        return jsonResult({ created: guideName });
      }
      case "add_place_to_guide": {
        const placeName = requireString(args, "placeName");
        const guideName = requireString(args, "guideName");
        await addPlaceToGuide({ placeName, guideName });
        return jsonResult({ added: placeName, guide: guideName });
      }
      case "process_prompt": {
        const places = parsePlaces(args.places);
        const summary = await processPlaces(places);
        return jsonResult(summary);
      }
      default:
        return errorResult(`Unknown tool: ${name}`);
    }
  } catch (err) {
    return errorResult((err as Error).message);
  }
});

/**
 * Require a non-empty string field on a parsed-args object.
 * @param obj Arguments object.
 * @param field Field name to read.
 */
function requireString(obj: Record<string, unknown>, field: string): string {
  const v = obj[field];
  if (typeof v !== "string" || v.trim() === "") {
    throw new Error(`Missing or empty required string field: ${field}`);
  }
  return v;
}

/**
 * Validate and coerce the `places` argument of `process_prompt`.
 * @param raw Unknown input array from the MCP request.
 */
function parsePlaces(raw: unknown): PlaceInput[] {
  if (!Array.isArray(raw) || raw.length === 0) {
    throw new Error("`places` must be a non-empty array");
  }
  return raw.map((item, i) => {
    if (typeof item !== "object" || item === null) {
      throw new Error(`places[${i}]: expected object`);
    }
    const o = item as Record<string, unknown>;
    const name = o.name;
    const city = o.city;
    const country = o.country;
    if (typeof name !== "string" || name.trim() === "") {
      throw new Error(`places[${i}].name: required non-empty string`);
    }
    if (typeof city !== "string" || city.trim() === "") {
      throw new Error(`places[${i}].city: required non-empty string`);
    }
    if (country !== undefined && typeof country !== "string") {
      throw new Error(`places[${i}].country: must be a string if present`);
    }
    return { name, city, country };
  });
}

/**
 * Wrap a JSON-serialisable value into the MCP tool-result envelope.
 * @param data Any JSON-serialisable payload.
 */
function jsonResult(data: unknown) {
  return {
    content: [{ type: "text", text: JSON.stringify(data, null, 2) }],
  };
}

/**
 * Wrap an error message into the MCP tool-result envelope with `isError`.
 * @param message Human-readable error string.
 */
function errorResult(message: string) {
  return {
    isError: true,
    content: [{ type: "text", text: message }],
  };
}

/** Entry point: connect the MCP server to stdio transport. */
async function main() {
  const transport = new StdioServerTransport();
  await server.connect(transport);
}

main().catch((err) => {
  console.error("apple-maps-guides fatal:", err);
  process.exit(1);
});
