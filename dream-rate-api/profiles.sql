-- Public profiles (display names) for Dream Rating App
-- Run this script in your Supabase SQL Editor, BEFORE deploying the UI that reads profiles.
-- Safe to re-run.
--
-- Why: display names are stored in auth.users.raw_user_meta_data, which other users can't read.
-- This table mirrors them into a publicly readable place so we can show "by <name>" next to dreams.

-- =====================================================
-- PROFILES TABLE
-- =====================================================

CREATE TABLE IF NOT EXISTS public.profiles (
  id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  display_name TEXT
    CONSTRAINT profiles_display_name_length
    CHECK (display_name IS NULL OR char_length(display_name) BETWEEN 1 AND 50)
);

-- =====================================================
-- RLS
-- =====================================================

ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;

-- Anyone (including guests) can read profiles, since display names show on public dreams
DROP POLICY IF EXISTS "Profiles are viewable by everyone" ON public.profiles;
CREATE POLICY "Profiles are viewable by everyone" ON public.profiles
  FOR SELECT
  USING (true);

-- Users can update only their own profile (for the future edit-profile UI)
DROP POLICY IF EXISTS "Users can update own profile" ON public.profiles;
CREATE POLICY "Users can update own profile" ON public.profiles
  FOR UPDATE
  USING (auth.uid() = id)
  WITH CHECK (auth.uid() = id);

-- No INSERT/DELETE policies on purpose: rows are created by the trigger below
-- and removed automatically when the auth user is deleted (ON DELETE CASCADE).

-- =====================================================
-- CREATE A PROFILE WHEN A USER SIGNS UP
-- =====================================================

CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  INSERT INTO public.profiles (id, display_name)
  VALUES (
    NEW.id,
    -- NULL when missing/blank (e.g. phone sign-up); the UI shows "Anonymous Dreamer"
    LEFT(NULLIF(BTRIM(NEW.raw_user_meta_data ->> 'display_name'), ''), 50)
  )
  ON CONFLICT (id) DO NOTHING;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();

-- =====================================================
-- BACKFILL EXISTING USERS
-- =====================================================

INSERT INTO public.profiles (id, display_name)
SELECT
  u.id,
  LEFT(NULLIF(BTRIM(u.raw_user_meta_data ->> 'display_name'), ''), 50)
FROM auth.users u
ON CONFLICT (id) DO NOTHING;

-- =====================================================
-- LINK DREAMS TO PROFILES
-- =====================================================

-- PostgREST needs a foreign key to embed profiles in dream queries:
--   .select('*, profiles(display_name)')
-- This assumes dreams.created_by is UUID (RLS compares it to auth.uid() directly).
-- If the next statement fails with a type mismatch, created_by is TEXT. Convert it first:
--   ALTER TABLE public.dreams ALTER COLUMN created_by TYPE UUID USING created_by::uuid;
ALTER TABLE public.dreams
  DROP CONSTRAINT IF EXISTS dreams_created_by_profiles_fkey;
-- NOT VALID: the original seed dreams point at users that don't exist in auth.users,
-- so existing rows are not checked. New and changed rows are still enforced.
-- Once the seed dreams are deleted/reassigned, run:
--   ALTER TABLE public.dreams VALIDATE CONSTRAINT dreams_created_by_profiles_fkey;
ALTER TABLE public.dreams
  ADD CONSTRAINT dreams_created_by_profiles_fkey
  FOREIGN KEY (created_by) REFERENCES public.profiles(id)
  NOT VALID;

-- Tell PostgREST to pick up the new table/relationship immediately
NOTIFY pgrst, 'reload schema';

-- =====================================================
-- VERIFICATION QUERIES
-- =====================================================

-- 1. Every auth user should have a profile (expect 0)
-- SELECT COUNT(*) FROM auth.users u LEFT JOIN public.profiles p ON p.id = u.id WHERE p.id IS NULL;

-- 2. Dreams with their author names
-- SELECT d.id, d.title, p.display_name FROM public.dreams d JOIN public.profiles p ON p.id = d.created_by LIMIT 10;
