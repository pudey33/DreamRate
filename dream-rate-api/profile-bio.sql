-- Profile bio ("About me") for Dream Rating App
-- Run this script in your Supabase SQL Editor BEFORE deploying the matching UI.
-- Requires profiles.sql to have been run first. Safe to re-run.

-- Plain-text "About me". NULL = none. Blank strings are not allowed (store NULL instead).
ALTER TABLE public.profiles ADD COLUMN IF NOT EXISTS bio TEXT;

ALTER TABLE public.profiles
  DROP CONSTRAINT IF EXISTS profiles_bio_length;
ALTER TABLE public.profiles
  ADD CONSTRAINT profiles_bio_length
  CHECK (bio IS NULL OR char_length(btrim(bio)) BETWEEN 1 AND 500);

-- Keep updated_at current whenever a profile changes
CREATE OR REPLACE FUNCTION public.set_profile_updated_at()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = ''
AS $$
BEGIN
  NEW.updated_at := NOW();
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS profiles_set_updated_at ON public.profiles;
CREATE TRIGGER profiles_set_updated_at
  BEFORE UPDATE ON public.profiles
  FOR EACH ROW EXECUTE FUNCTION public.set_profile_updated_at();

-- No RLS changes needed: "Users can update own profile" (profiles.sql) already covers
-- every column, and "Profiles are viewable by everyone" covers reads.

NOTIFY pgrst, 'reload schema';

-- Verification:
-- SELECT id, display_name, bio, updated_at FROM public.profiles ORDER BY created_at;
