alter table "public"."places" alter column "tier" drop not null;

CREATE UNIQUE INDEX IF NOT EXISTS idx_places_google_place_id ON public.places USING btree (google_place_id);


