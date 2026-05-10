import { haversineDistance } from "../_shared/geo.ts";
import type { SpokeEntry } from "./direction_clusterer.ts";

export function orderByNearestNeighbor(
  origin: { latitude: number | null; longitude: number | null },
  spokes: SpokeEntry[],
): SpokeEntry[] {
  if (spokes.length === 0) return [];

  const result: SpokeEntry[] = [];
  const remaining = [...spokes];
  let curLat = origin.latitude;
  let curLon = origin.longitude;

  while (remaining.length > 0) {
    let bestIdx = 0;
    let bestDist = Infinity;

    for (let i = 0; i < remaining.length; i++) {
      const spoke = remaining[i];
      let dist: number;

      if (curLat == null || curLon == null || spoke.latitude == null || spoke.longitude == null) {
        dist = spoke.travel_time_seconds;
      } else {
        dist = haversineDistance(curLat, curLon, spoke.latitude, spoke.longitude);
      }

      if (dist < bestDist) {
        bestDist = dist;
        bestIdx = i;
      }
    }

    const best = remaining.splice(bestIdx, 1)[0];
    result.push(best);
    curLat = best.latitude;
    curLon = best.longitude;
  }

  return result;
}
