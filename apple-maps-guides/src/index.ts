#!/usr/bin/env bun
import { Server } from "@modelcontextprotocol/sdk/server/index.js";
import { StdioServerTransport } from "@modelcontextprotocol/sdk/server/stdio.js";
import {
  CallToolRequestSchema,
  ListToolsRequestSchema,
} from "@modelcontextprotocol/sdk/types.js";
import { z } from "zod";
import { geocodeMany } from "./geocode.js";
import { groupByCity } from "./grouping.js";
import { listGuides, createGuide, addPlaceToGuide } from "./maps.js";
import { processNames } from "./orchestrator.js";

const server = new Server(
  { name: "apple-maps-guides", version: "0.1.0" },
  { capabilities: { tools: {} } },
);

const ResolvePlacesInput = z.object({
  names: z.array(z.string().min(1)),
});

const GroupByCityInput = z.object({
  places: z.array(z.any()),
});

const CreateGuideInput = z.object({
  name: z.string().min(1),
});

const AddPlaceInput = z.object({
  placeName: z.string().min(1),
  guideName: z.string().min(1),
});

const ProcessPromptInput = z.object({
  names: z.array(z.string().min(1)),
});

const TOOLS = [
  {
    name: "resolve_places",
    description:
      "Geocode a list of place names via Nominatim. Returns enriched place data including city, country, and coordinates.",
    inputSchema: {
      type: "object",
      properties: {
        names: {
          type: "array",
          items: { type: "string", minLength: 1 },
          description: "Free-form location names (e.g. 'Tour Eiffel').",
        },
      },
      required: ["names"],
    },
  },
  {
    name: "group_by_city",
    description:
      "Group an array of resolved Place objects by city (case-insensitive).",
    inputSchema: {
      type: "object",
      properties: {
        places: {
          type: "array",
          items: {
            type: "object",
            properties: {
              query: { type: "string" },
              ok: { type: "boolean" },
              name: { type: "string" },
              address: { type: "string" },
              city: { type: "string" },
              country: { type: "string" },
              countryCode: { type: "string" },
              administrativeArea: { type: "string" },
              lat: { type: "number" },
              lon: { type: "number" },
              error: { type: "string" },
              source: { type: "string" },
            },
          },
        },
      },
      required: ["places"],
    },
  },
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
      "End-to-end: geocode names, group by city, ensure a Guide per city (creating if absent), and add each place to its city's Guide. Returns a structured summary.",
    inputSchema: {
      type: "object",
      properties: {
        names: {
          type: "array",
          items: { type: "string", minLength: 1 },
          description: "Location names extracted from the user prompt.",
        },
      },
      required: ["names"],
    },
  },
];

server.setRequestHandler(ListToolsRequestSchema, async () => ({ tools: TOOLS }));

server.setRequestHandler(CallToolRequestSchema, async (request) => {
  const { name, arguments: rawArgs } = request.params;
  const args = rawArgs ?? {};
  try {
    switch (name) {
      case "resolve_places": {
        const { names } = ResolvePlacesInput.parse(args);
        const places = await geocodeMany(names);
        return jsonResult(places);
      }
      case "group_by_city": {
        const { places } = GroupByCityInput.parse(args);
        return jsonResult(groupByCity(places));
      }
      case "list_guides": {
        const guides = await listGuides();
        return jsonResult({ guides });
      }
      case "create_guide": {
        const { name: guideName } = CreateGuideInput.parse(args);
        await createGuide(guideName);
        return jsonResult({ created: guideName });
      }
      case "add_place_to_guide": {
        const parsed = AddPlaceInput.parse(args);
        await addPlaceToGuide(parsed);
        return jsonResult({ added: parsed.placeName, guide: parsed.guideName });
      }
      case "process_prompt": {
        const { names } = ProcessPromptInput.parse(args);
        const summary = await processNames(names);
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
