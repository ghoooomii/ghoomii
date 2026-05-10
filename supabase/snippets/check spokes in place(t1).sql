 SELECT
    p.name AS spoke_name,
    p.latitude,
    p.longitude,
    hs.tier,
    hs.travel_time_seconds,
    hs.transport_mode
  FROM hub_spokes hs
  JOIN places p ON p.id = hs.spoke_place_id
  JOIN places hub ON hub.id = hs.hub_place_id
  WHERE hub.name ILIKE 'manali'
  ORDER BY hs.tier, hs.travel_time_seconds;