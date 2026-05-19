import { supabase } from "../_shared/supabase_client.ts";

export type HubPlace = {
  id: string;
  name: string;
  latitude: number | null;
  longitude: number | null;
};

export async function scopeWalk(rootId: string): Promise<HubPlace[]> {
  const { data: root, error: rootErr } = await supabase
    .from("places")
    .select("id, name, node_kind, latitude, longitude")
    .eq("id", rootId)
    .maybeSingle();

  if (rootErr) throw new Error(`Database read failed: ${rootErr.message}`);
  if (!root) throw new Error("root_place_id not found");

  if (root.node_kind === "city") {
    return [{ id: root.id, name: root.name, latitude: root.latitude, longitude: root.longitude }];
  }

  if (root.node_kind === "state") {
    // If the state itself has hub_spokes (e.g. Goa), treat it as a hub directly
    const { count, error: spokeErr } = await supabase
      .from("hub_spokes")
      .select("*", { count: "exact", head: true })
      .eq("hub_place_id", rootId);
    if (spokeErr) throw new Error(`Database read failed: ${spokeErr.message}`);
    if (count && count > 0) {
      return [{ id: root.id, name: root.name, latitude: root.latitude, longitude: root.longitude }];
    }

    // Otherwise walk to child cities
    const { data, error } = await supabase
      .from("places")
      .select("id, name, latitude, longitude")
      .eq("parent_place_id", rootId)
      .eq("node_kind", "city");
    if (error) throw new Error(`Database read failed: ${error.message}`);
    return (data ?? []) as HubPlace[];
  }

  if (root.node_kind === "country") {
    const { data: states, error: stateErr } = await supabase
      .from("places")
      .select("id")
      .eq("parent_place_id", rootId)
      .eq("node_kind", "state");
    if (stateErr) throw new Error(`Database read failed: ${stateErr.message}`);

    const stateIds = (states ?? []).map((s: { id: string }) => s.id);
    const cityResults = await Promise.all(
      stateIds.map(async (stateId: string) => {
        const { data, error } = await supabase
          .from("places")
          .select("id, name, latitude, longitude")
          .eq("parent_place_id", stateId)
          .eq("node_kind", "city");
        if (error) throw new Error(`Database read failed: ${error.message}`);
        return (data ?? []) as HubPlace[];
      }),
    );
    return cityResults.flat();
  }

  throw new Error("root_place_id not found");
}
