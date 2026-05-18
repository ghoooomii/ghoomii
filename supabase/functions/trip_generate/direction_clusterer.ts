import { bearingDeg } from "../_shared/geo.ts";
import type { HubPlace } from "./scope_walker.ts";

export type Quadrant = "N" | "E" | "S" | "W";

export type SpokeEntry = {
  id: string;
  name: string;
  tier: number;
  travel_time_seconds: number;
  distance_km: number | null;
  latitude: number | null;
  longitude: number | null;
  best_months: number[];
  closed_months: number[];
  is_manually_closed: boolean;
  photo_reference?: string | null;
};

export type ClusterResult = {
  clusters: Map<Quadrant, SpokeEntry[]>;
  unreachable: SpokeEntry[];
};

export function clusterByDirection(hub: HubPlace, spokes: SpokeEntry[]): ClusterResult {
  const clusters = new Map<Quadrant, SpokeEntry[]>();
  const unreachable: SpokeEntry[] = [];

  for (const spoke of spokes) {
    if (spoke.latitude == null || spoke.longitude == null || hub.latitude == null || hub.longitude == null) {
      unreachable.push(spoke);
      continue;
    }

    const bearing = bearingDeg(hub.latitude, hub.longitude, spoke.latitude, spoke.longitude);
    let q: Quadrant;

    if (bearing >= 315 || bearing < 45) q = "N";
    else if (bearing < 135) q = "E";
    else if (bearing < 225) q = "S";
    else q = "W";

    if (!clusters.has(q)) clusters.set(q, []);
    clusters.get(q)!.push(spoke);
  }

  return { clusters, unreachable };
}
