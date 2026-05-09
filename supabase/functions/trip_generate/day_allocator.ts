import type { HubPlace } from "./scope_walker.ts";
import type { SpokeEntry } from "./direction_clusterer.ts";
import { clusterByDirection } from "./direction_clusterer.ts";
import { orderByNearestNeighbor } from "./nearest_neighbor.ts";

const DAY_BUDGET_SECONDS = 28800;
const TRANSIT_THRESHOLD_MINUTES = 240;

export type DayEntry = {
  day: number;
  is_transit: boolean;
  hub: { id: string; name: string; latitude: number | null; longitude: number | null };
  places: Array<{
    id: string;
    name: string;
    tier: number;
    travel_time_seconds: number;
    distance_km: number | null;
  }>;
};

export type UnscheduledEntry = {
  id: string;
  name: string;
  reason: "no_capacity" | "excluded" | "unreachable";
};

export type AllocatorResult = {
  days: DayEntry[];
  unscheduled: UnscheduledEntry[];
};

function spokeToPlace(s: SpokeEntry) {
  return { id: s.id, name: s.name, tier: s.tier, travel_time_seconds: s.travel_time_seconds, distance_km: s.distance_km };
}

export function allocateDays(params: {
  orderedHubs: HubPlace[];
  hubSpokes: Map<string, SpokeEntry[]>;
  interHubMinutes: Map<string, number>;
  days: number;
  includeIds: Set<string>;
  excludeIds: Set<string>;
}): AllocatorResult {
  const { orderedHubs, hubSpokes, interHubMinutes, days, includeIds, excludeIds } = params;
  const result: DayEntry[] = [];
  const unscheduled: UnscheduledEntry[] = [];
  const scheduledIds = new Set<string>();
  let dayIndex = 1;
  let done = false;

  for (let i = 0; i < orderedHubs.length; i++) {
    const hub = orderedHubs[i];
    const hubShape = { id: hub.id, name: hub.name, latitude: hub.latitude, longitude: hub.longitude };

    const allSpokes = (hubSpokes.get(hub.id) ?? []).filter((s) => !excludeIds.has(s.id));
    const forceSpokes = allSpokes.filter((s) => includeIds.has(s.id));
    const normalSpokes = allSpokes.filter((s) => !includeIds.has(s.id));

    if (done) {
      // Days exhausted — remaining spokes overflow to unscheduled
      for (const s of allSpokes) {
        if (!scheduledIds.has(s.id)) {
          unscheduled.push({ id: s.id, name: s.name, reason: "no_capacity" });
        }
      }
      continue;
    }

    if (i > 0) {
      const transitMinutes = interHubMinutes.get(hub.id);
      if (transitMinutes != null && transitMinutes > TRANSIT_THRESHOLD_MINUTES) {
        result.push({ day: dayIndex, is_transit: true, hub: hubShape, places: [] });
        dayIndex++;
        if (dayIndex > days) {
          done = true;
          for (const s of allSpokes) {
            unscheduled.push({ id: s.id, name: s.name, reason: "no_capacity" });
          }
          continue;
        }
      }
    }

    const { clusters, unreachable } = clusterByDirection(hub, normalSpokes);

    for (const s of unreachable) {
      unscheduled.push({ id: s.id, name: s.name, reason: "unreachable" });
    }

    const quadrantOrder: Array<"N" | "E" | "S" | "W"> = ["N", "E", "S", "W"];
    let firstClusterDay = true;

    for (const q of quadrantOrder) {
      const cluster = clusters.get(q);
      if (!cluster || cluster.length === 0) continue;

      const t2 = orderByNearestNeighbor(hub, cluster.filter((s) => s.tier === 2));
      const t3 = orderByNearestNeighbor(hub, cluster.filter((s) => s.tier === 3));
      const sortedCluster = [...t2, ...t3];

      if (done) {
        for (const s of sortedCluster) {
          unscheduled.push({ id: s.id, name: s.name, reason: "no_capacity" });
        }
        continue;
      }

      let budget = DAY_BUDGET_SECONDS;
      const dayPlaces: SpokeEntry[] = [];

      for (const spoke of sortedCluster) {
        if (budget - spoke.travel_time_seconds >= 0) {
          dayPlaces.push(spoke);
          scheduledIds.add(spoke.id);
          budget -= spoke.travel_time_seconds;
        } else {
          unscheduled.push({ id: spoke.id, name: spoke.name, reason: "no_capacity" });
        }
      }

      if (firstClusterDay) {
        for (const spoke of forceSpokes) {
          dayPlaces.push(spoke);
          scheduledIds.add(spoke.id);
        }
        firstClusterDay = false;
      }

      result.push({ day: dayIndex, is_transit: false, hub: hubShape, places: dayPlaces.map(spokeToPlace) });
      dayIndex++;
      if (dayIndex > days) done = true;
    }

    // No normal clusters but force spokes exist — push a dedicated day
    if (firstClusterDay && forceSpokes.length > 0) {
      if (!done) {
        const dayPlaces = forceSpokes.map((s) => { scheduledIds.add(s.id); return s; });
        result.push({
          day: dayIndex,
          is_transit: false,
          hub: hubShape,
          places: dayPlaces.map(spokeToPlace),
        });
        dayIndex++;
        if (dayIndex > days) done = true;
      } else {
        for (const s of forceSpokes) {
          unscheduled.push({ id: s.id, name: s.name, reason: "no_capacity" });
        }
      }
    }
  }

  return { days: result, unscheduled };
}
