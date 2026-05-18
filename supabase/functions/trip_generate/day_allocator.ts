import type { HubPlace } from "./scope_walker.ts";
import type { SpokeEntry } from "./direction_clusterer.ts";
import { clusterByDirection } from "./direction_clusterer.ts";
import { orderByNearestNeighbor } from "./nearest_neighbor.ts";

const DAY_BUDGET_SECONDS = 28800;
const TRANSIT_THRESHOLD_SECONDS = 14400;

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
    photo_reference?: string | null;
    latitude: number | null;
    longitude: number | null;
    is_off_season?: boolean;
  }>;
};

export type UnscheduledEntry = {
  id: string;
  name: string;
  reason: "no_capacity" | "excluded" | "unreachable" | "closed";
  photo_reference: string | null;
};

export type AllocatorResult = {
  days: DayEntry[];
  unscheduled: UnscheduledEntry[];
};

function spokeToPlace(s: SpokeEntry, offSeasonIds: Set<string>) {
  const entry: DayEntry["places"][number] = {
    id: s.id,
    name: s.name,
    tier: s.tier,
    travel_time_seconds: s.travel_time_seconds,
    distance_km: s.distance_km,
    photo_reference: s.photo_reference ?? null,
    latitude: s.latitude,
    longitude: s.longitude,
  };
  if (offSeasonIds.has(s.id)) entry.is_off_season = true;
  return entry;
}

export function allocateDays(params: {
  orderedHubs: HubPlace[];
  hubSpokes: Map<string, SpokeEntry[]>;
  interHubSeconds: Map<string, number>;
  days: number;
  travelMonth: number | null;
  includeIds: Set<string>;
  excludeIds: Set<string>;
  startLocation: { latitude: number; longitude: number } | null;
  day1EntryFeeSeconds: number;
}): AllocatorResult {
  const { orderedHubs, hubSpokes, interHubSeconds, days, travelMonth, includeIds, excludeIds, startLocation, day1EntryFeeSeconds } = params;
  const result: DayEntry[] = [];
  const unscheduled: UnscheduledEntry[] = [];
  const scheduledIds = new Set<string>();
  let dayIndex = 1;
  let done = false;
  let day1EntryFeeApplied = false;

  for (let i = 0; i < orderedHubs.length; i++) {
    const hub = orderedHubs[i];
    const hubShape = { id: hub.id, name: hub.name, latitude: hub.latitude, longitude: hub.longitude };

    const allSpokes: SpokeEntry[] = [];
    const offSeasonIds = new Set<string>();

    for (const s of (hubSpokes.get(hub.id) ?? [])) {
      if (excludeIds.has(s.id)) continue;

      // Hard close: manually disabled or LLM says physically inaccessible this month.
      // Bypasses includeIds — a closed road cannot be forced open.
      const isClosed = s.is_manually_closed || (
        travelMonth !== null &&
        s.closed_months.length > 0 &&
        s.closed_months.includes(travelMonth)
      );
      if (isClosed) {
        unscheduled.push({ id: s.id, name: s.name, reason: "closed", photo_reference: s.photo_reference ?? null });
        continue;
      }

      // Soft warn: not in best months but still accessible. Include with flag.
      if (
        travelMonth !== null &&
        s.best_months.length > 0 &&
        !s.best_months.includes(travelMonth)
      ) {
        offSeasonIds.add(s.id);
      }

      allSpokes.push(s);
    }

    if (done) {
      for (const s of allSpokes) {
        if (!scheduledIds.has(s.id)) {
          unscheduled.push({ id: s.id, name: s.name, reason: "no_capacity", photo_reference: s.photo_reference ?? null });
        }
      }
      continue;
    }

    if (i > 0) {
      const transitSeconds = interHubSeconds.get(hub.id);
      if (transitSeconds != null && transitSeconds > TRANSIT_THRESHOLD_SECONDS) {
        result.push({ day: dayIndex, is_transit: true, hub: hubShape, places: [] });
        dayIndex++;
        if (dayIndex > days) {
          done = true;
          for (const s of allSpokes) {
            unscheduled.push({ id: s.id, name: s.name, reason: "no_capacity", photo_reference: s.photo_reference ?? null });
          }
          continue;
        }
      }
    }

    // Pass all spokes (including forced) through direction clusterer so forced
    // places land on their correct compass-day rather than always day 1.
    const { clusters, unreachable } = clusterByDirection(hub, allSpokes);

    for (const s of unreachable) {
      if (!includeIds.has(s.id)) {
        unscheduled.push({ id: s.id, name: s.name, reason: "unreachable", photo_reference: s.photo_reference ?? null });
      }
      // forced-unreachable (no coords): silently drop — can't place without location
    }

    const quadrantOrder: Array<"N" | "E" | "S" | "W"> = ["N", "E", "S", "W"];

    for (const q of quadrantOrder) {
      const cluster = clusters.get(q);
      if (!cluster || cluster.length === 0) continue;

      const nnOrigin = (i === 0 && startLocation) ? startLocation : hub;
      const t2 = orderByNearestNeighbor(nnOrigin, cluster.filter((s) => s.tier === 2));
      // Chain T3 from where T2 ended to avoid backtracking to hub/hotel between tiers.
      const t3Origin = t2.at(-1) ?? nnOrigin;
      const t3 = orderByNearestNeighbor(t3Origin, cluster.filter((s) => s.tier === 3));
      const sortedCluster = [...t2, ...t3];

      if (done) {
        for (const s of sortedCluster) {
          if (!scheduledIds.has(s.id)) {
            unscheduled.push({ id: s.id, name: s.name, reason: "no_capacity", photo_reference: s.photo_reference ?? null });
          }
        }
        continue;
      }

      // Spill overflow into additional days for the same hub/quadrant rather than
      // dropping to unscheduled — this allows e.g. 4-day Manali trips when only
      // 3 quadrants have spokes but enough places to fill a 4th day.
      let remaining = sortedCluster.filter((s) => !scheduledIds.has(s.id));
      while (remaining.length > 0 && !done) {
        // Deduct entry fee from the first quadrant of Day 1 only.
        let budget = DAY_BUDGET_SECONDS;
        if (i === 0 && !day1EntryFeeApplied) {
          budget = Math.max(0, budget - day1EntryFeeSeconds);
          day1EntryFeeApplied = true;
        }
        const dayPlaces: SpokeEntry[] = [];
        const leftover: SpokeEntry[] = [];

        for (const spoke of remaining) {
          if (scheduledIds.has(spoke.id)) continue; // dedup: place already scheduled from another hub
          const isForced = includeIds.has(spoke.id);
          if (isForced || budget - spoke.travel_time_seconds >= 0) {
            dayPlaces.push(spoke);
            scheduledIds.add(spoke.id);
            if (!isForced) budget -= spoke.travel_time_seconds;
          } else {
            leftover.push(spoke);
          }
        }

        result.push({ day: dayIndex, is_transit: false, hub: hubShape, places: dayPlaces.map((s) => spokeToPlace(s, offSeasonIds)) });
        dayIndex++;
        if (dayIndex > days) done = true;
        remaining = leftover;
      }

      // Anything still unscheduled after days are exhausted
      for (const s of remaining) {
        if (!scheduledIds.has(s.id)) {
          unscheduled.push({ id: s.id, name: s.name, reason: "no_capacity", photo_reference: s.photo_reference ?? null });
        }
      }
    }
  }

  return { days: result, unscheduled };
}
