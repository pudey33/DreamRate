-- Review author names + "last edited" tracking for Dream Rating App
-- Run this script in your Supabase SQL Editor BEFORE deploying the matching UI.
-- Requires profiles.sql to have been run first. Safe to re-run.

-- =====================================================
-- 1. LAST-EDITED COLUMNS (NULL = never edited)
-- =====================================================

ALTER TABLE public.dreams  ADD COLUMN IF NOT EXISTS edited_at TIMESTAMPTZ;
ALTER TABLE public.reviews ADD COLUMN IF NOT EXISTS edited_at TIMESTAMPTZ;

-- =====================================================
-- 2. SET edited_at AUTOMATICALLY ON UPDATE
-- =====================================================

-- edited_at is only bumped when something other than edited_at actually changed, so
-- saving without changes does not add a "*". Clients cannot set it themselves:
-- whatever value they send is overwritten.
CREATE OR REPLACE FUNCTION public.set_edited_at()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = ''
AS $$
BEGIN
  IF (to_jsonb(NEW) - 'edited_at') IS DISTINCT FROM (to_jsonb(OLD) - 'edited_at') THEN
    NEW.edited_at := NOW();
  ELSE
    NEW.edited_at := OLD.edited_at;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS dreams_set_edited_at ON public.dreams;
CREATE TRIGGER dreams_set_edited_at
  BEFORE UPDATE ON public.dreams
  FOR EACH ROW EXECUTE FUNCTION public.set_edited_at();

DROP TRIGGER IF EXISTS reviews_set_edited_at ON public.reviews;
CREATE TRIGGER reviews_set_edited_at
  BEFORE UPDATE ON public.reviews
  FOR EACH ROW EXECUTE FUNCTION public.set_edited_at();

-- =====================================================
-- 3. LINK REVIEWS TO PROFILES (for reviewer display names)
-- =====================================================

-- PostgREST needs a foreign key to embed profiles in review queries:
--   reviews (*, profiles (display_name))
-- NOT VALID: reviews by users that no longer exist (e.g. seed data) are not checked.
-- New and changed rows are still enforced. If this fails with a type mismatch,
-- reviews.created_by is TEXT; convert it first:
--   ALTER TABLE public.reviews ALTER COLUMN created_by TYPE UUID USING created_by::uuid;
ALTER TABLE public.reviews
  DROP CONSTRAINT IF EXISTS reviews_created_by_profiles_fkey;
ALTER TABLE public.reviews
  ADD CONSTRAINT reviews_created_by_profiles_fkey
  FOREIGN KEY (created_by) REFERENCES public.profiles(id)
  NOT VALID;

NOTIFY pgrst, 'reload schema';

-- =====================================================
-- VERIFICATION QUERIES
-- =====================================================

-- 1. Nothing should be marked as edited yet (expect 0 and 0)
-- SELECT (SELECT COUNT(*) FROM public.dreams WHERE edited_at IS NOT NULL) AS dreams_edited,
--        (SELECT COUNT(*) FROM public.reviews WHERE edited_at IS NOT NULL) AS reviews_edited;

-- 2. Reviews with reviewer names (seed reviews show NULL)
-- SELECT r.id, r.dream_id, p.display_name
-- FROM public.reviews r LEFT JOIN public.profiles p ON p.id = r.created_by
-- ORDER BY r.id;
