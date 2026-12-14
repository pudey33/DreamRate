-- Dream interpretation on reviews for Dream Rating App
-- Run this script in your Supabase SQL Editor BEFORE deploying the matching UI.
-- Safe to re-run.

-- Optional free-text interpretation of the dream, written by the reviewer.
-- NULL = reviewer did not add one. Blank strings are not allowed (store NULL instead).
ALTER TABLE public.reviews ADD COLUMN IF NOT EXISTS interpretation TEXT;

ALTER TABLE public.reviews
  DROP CONSTRAINT IF EXISTS reviews_interpretation_length;
ALTER TABLE public.reviews
  ADD CONSTRAINT reviews_interpretation_length
  CHECK (interpretation IS NULL OR char_length(btrim(interpretation)) BETWEEN 1 AND 2000);

-- No RLS changes needed: existing review policies apply to all columns.
-- The set_edited_at trigger (review-authors-and-edited-at.sql) will mark a review as
-- edited if its interpretation changes.

NOTIFY pgrst, 'reload schema';

-- Verification:
-- SELECT id, interpretation FROM public.reviews ORDER BY id;  -- all NULL to start
