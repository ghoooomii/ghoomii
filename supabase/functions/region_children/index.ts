import { discoverHubs } from "../_shared/discover_hubs.ts";
import { errorResponse, jsonResponse } from "../_shared/http.ts";
import { supabase } from "../_shared/supabase_client.ts";

type RegionChildrenBody = {
  parent_place_id?: string;
  node_kind?: string;
};

type ChildNode = {
  id: string;
  name: string;
  node_kind: string;
  latitude: number | null;
  longitude: number | null;
};

async function fetchChildren(parentPlaceId: string, nodeKind: string): Promise<ChildNode[]> {
  const { data, error } = await supabase
    .from("places")
    .select("id, name, node_kind, latitude, longitude")
    .eq("parent_place_id", parentPlaceId)
    .eq("node_kind", nodeKind);

  if (error) throw new Error(`Database read failed: ${error.message}`);
  return (data ?? []) as ChildNode[];
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response(null, { status: 204 });
  }

  if (req.method !== "POST") {
    return errorResponse("Method not allowed", 405);
  }

  try {
    const body = await req.json().catch(() => ({})) as RegionChildrenBody;
    const parentPlaceId = typeof body.parent_place_id === "string"
      ? body.parent_place_id.trim()
      : null;
    const nodeKind = typeof body.node_kind === "string" ? body.node_kind.trim() : null;

    if (!parentPlaceId) {
      return errorResponse("parent_place_id is required", 400);
    }

    if (nodeKind !== "state" && nodeKind !== "city") {
      return errorResponse("node_kind must be 'state' or 'city'", 400);
    }

    let children = await fetchChildren(parentPlaceId, nodeKind);

    if (children.length === 0 && nodeKind === "city") {
      const discovery = await discoverHubs(parentPlaceId, false);

      if (discovery.status === "failed") {
        return errorResponse("Hub discovery failed", 502);
      }

      children = await fetchChildren(parentPlaceId, nodeKind);
    }

    if (children.length === 0 && nodeKind === "state") {
      return jsonResponse({ status: "needs_discovery", children: [] });
    }

    return jsonResponse({ status: "populated", children });
  } catch (err) {
    console.error("region_children failed:", err);

    if (err instanceof Error) {
      if (err.message.includes("not found or not a country/state")) {
        return errorResponse(err.message, 404);
      }
      if (err.message.startsWith("No LLM API key")) {
        return errorResponse("LLM unavailable", 502);
      }
      if (err.message.startsWith("Database ")) {
        return errorResponse("Database error", 500);
      }
    }

    return errorResponse("Internal server error", 500);
  }
});
