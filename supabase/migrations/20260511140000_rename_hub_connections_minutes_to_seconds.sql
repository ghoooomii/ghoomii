-- Standardize hub_connections to seconds (was minutes).
-- Multiply existing rows by 60 so existing data remains correct.
alter table hub_connections rename column travel_time_minutes to travel_time_seconds;
update hub_connections set travel_time_seconds = travel_time_seconds * 60 where travel_time_seconds is not null;
