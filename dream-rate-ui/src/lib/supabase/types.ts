// Types for our database tables
export interface Dream {
  id: number
  created_at: string
  created_by: string
  title: string
  content: string // Changed from 'story' to 'content' to match database schema
  tags?: string[] | null // JSONB tags column
  edited_at?: string | null // Set by a database trigger when the dream is edited; null if never edited
  profiles?: { display_name: string | null } | null // Embedded author profile (when queried with profiles(display_name))
}

export interface Profile {
  id: string
  created_at: string
  updated_at: string
  display_name: string | null
  bio: string | null // Plain-text "About me" (max PROFILE_BIO_MAX chars); null if none
}

// Profile field limits (the display name limit matches the sign-up form; the max values match database constraints)
export const DISPLAY_NAME_MIN = 2
export const DISPLAY_NAME_MAX = 50
export const PROFILE_BIO_MAX = 500

export const ANONYMOUS_AUTHOR = 'Anonymous Dreamer'

// Display name for a dream's author, falling back when the profile or name is missing
export function getAuthorName(dream: { profiles?: { display_name: string | null } | null } | null | undefined): string {
  return dream?.profiles?.display_name?.trim() || ANONYMOUS_AUTHOR
}

export interface Review {
  id: number
  created_at: string
  created_by: string
  dream_id: number
  content: string
  overall_rating: number
  ethics_rating: number | null
  creativity_rating: number | null
  writing_rating: number | null
  interpretation?: string | null // Optional reviewer interpretation of the dream (max 2000 chars); null if none
  edited_at?: string | null // Set by a database trigger when the review is edited; null if never edited
  profiles?: { display_name: string | null } | null // Embedded reviewer profile (when queried with profiles(display_name))
}
