import { supabase } from "../_shared/supabase_client.ts";
import type { HubPlace } from "./scope_walker.ts";

export type SequencerResult = {
  ordered: HubPlace[];
  interHubMinutes: Map<string, number>;
};

export async function sequenceHubs(hubs: HubPlace[], startId: string): Promise<SequencerResult> {
  if (hubs.length === 0) return { ordered: [], interHubMinutes: new Map() };
  if (hubs.length === 1) return { ordered: [...hubs], interHubMinutes: new Map() };

  const hubIds = hubs.map((h) => h.id);

  const { data, error } = await supabase
    .from("hub_connections")
    .select("origin_hub_id, destination_hub_id, travel_time_minutes")
    .in("origin_hub_id", hubIds)
    .in("destination_hub_id", hubIds);

  if (error) throw new Error(`Database read failed: ${error.message}`);

  const travelMap = new Map<string, Map<string, number>>();
  for (const row of (data ?? [])) {
    if (!travelMap.has(row.origin_hub_id)) travelMap.set(row.origin_hub_id, new Map());
    travelMap.get(row.origin_hub_id)!.set(row.destination_hub_id, row.travel_time_minutes);
  }

  const hubById = new Map(hubs.map((h) => [h.id, h]));
  const ordered: HubPlace[] = [];
  const interHubMinutes = new Map<string, number>();
  const unvisited = new Set(hubIds);

  let current = unvisited.has(startId) ? startId : hubIds[0];
  unvisited.delete(current);
  ordered.push(hubById.get(current)!);

  while (unvisited.size > 0) {
    const connections = travelMap.get(current);
    let bestId: string | null = null;
    let bestTime = Infinity;

    for (const candidateId of unvisited) {
      const t = connections?.get(candidateId) ?? Infinity;
      if (t < bestTime) {
        bestTime = t;
        bestId = candidateId;
      }
    }

    if (!bestId) bestId = [...unvisited][0];

    unvisited.delete(bestId);
    ordered.push(hubById.get(bestId)!);
    if (bestTime !== Infinity) interHubMinutes.set(bestId, bestTime);
    current = bestId;
  }

  return { ordered, interHubMinutes };
}
