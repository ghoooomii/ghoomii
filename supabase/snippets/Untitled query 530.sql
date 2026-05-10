  DELETE FROM hub_spokes
  WHERE spoke_place_id = (
    SELECT id FROM places
    WHERE name = 'Hadimba Temple'
      AND latitude = 32.24
      AND longitude = 77.18
  );