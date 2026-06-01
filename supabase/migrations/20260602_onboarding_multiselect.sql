-- Change travel_style and travel_persona to text[] for multi-select onboarding
ALTER TABLE user_profiles
  DROP CONSTRAINT IF EXISTS user_profiles_travel_style_check,
  DROP CONSTRAINT IF EXISTS user_profiles_travel_persona_check;

ALTER TABLE user_profiles
  ALTER COLUMN travel_style TYPE text[]
    USING CASE WHEN travel_style IS NULL THEN NULL ELSE ARRAY[travel_style] END,
  ALTER COLUMN travel_persona TYPE text[]
    USING CASE WHEN travel_persona IS NULL THEN NULL ELSE ARRAY[travel_persona] END;
