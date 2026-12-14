import { supabase } from './client.js'
import type { Dream, Review } from './types.js'

// Unbiased Fisher-Yates shuffle (returns a new array).
// Don't use sort(() => Math.random() - 0.5): it is a biased shuffle that favors the original order.
function shuffle<T>(items: T[]): T[] {
  const result = [...items]
  for (let i = result.length - 1; i > 0; i--) {
    const j = Math.floor(Math.random() * (i + 1))
    ;[result[i], result[j]] = [result[j], result[i]]
  }
  return result
}

// Dream
export async function getUserDreams(userId: string): Promise<Dream[]> {
  const { data, error } = await supabase
    .from('dreams')
    .select('*')
    .eq('created_by', userId)
    .order('created_at', { ascending: false })
  
  if (error) throw error
  return data as Dream[]
}

//This is a full sort on the dreams table. If we get a massive dataset eventually, then this should probably be a lambda function instead.
export async function getRandomDreams(userId: string | null | undefined, count: number): Promise<Dream[] | null> {
  // Use a workaround for random ordering since RANDOM() isn't supported in .order()
  // We'll fetch more records and randomize client-side for now
  let query = supabase
    .from('dreams')
    .select('*')

  if (userId) {
    query = query.neq('created_by', userId)
  }

  const { data, error } = await query.limit(count * 3) // Fetch more records to randomize from
  
  if (error) throw error
  
  // Randomize the results client-side and return the requested count
  if (data && data.length > 0) {
    return shuffle(data).slice(0, count) as Dream[]
  }
  
  return data as Dream[]
}

// Get dreams with their reviews for feed display
export async function getDreamsWithReviews(userId: string | null | undefined, count: number) {
  let query = supabase
    .from('dreams')
    .select(`
      *,
      profiles (display_name),
      reviews (*, profiles (display_name))
    `)

  if (userId) {
    query = query.neq('created_by', userId)
  }

  const { data, error } = await query.limit(count * 3)
  
  if (error) throw error
  
  // Randomize and return
  if (data && data.length > 0) {
    return shuffle(data).slice(0, count)
  }
  
  return data
}

// Get a single dream with all its reviews
export async function getDreamById(dreamId: number) {
  const { data, error } = await supabase
    .from('dreams')
    .select(`
      *,
      profiles (display_name),
      reviews (*, profiles (display_name))
    `)
    .eq('id', dreamId)
    .single()
  
  if (error) throw error
  return data
}

// this select uses the foreign key relationship b/w dreams and reviews to get reviews in the same query
export async function getDreamWithReviews(dreamId: number) {
  const { data, error } = await supabase
    .from('dreams')
    .select(`
      *,
      profiles (display_name),
      reviews (*, profiles (display_name))
    `)
    .eq('id', dreamId)
    .single()
  
  if (error) throw error
  return data
}

// Reviews
export async function getReviewsForDream(dreamId: number): Promise<Review[]> {
  const { data, error } = await supabase
    .from('reviews')
    .select('*, profiles (display_name)')
    .eq('dream_id', dreamId)
    .order('created_at', { ascending: false })
  
  if (error) throw error
  return data as Review[]
}

export async function getUserReviews(userId: string) {
  const { data, error } = await supabase
    .from('reviews')
    .select(`
      *,
      dreams (*)
    `)
    .eq('created_by', userId)
    .order('created_at', { ascending: false })
  
  if (error) throw error
  return data
}

// Search dreams by title, content, or tags
export async function searchDreams(userId: string | null | undefined, searchQuery: string) {
  if (!searchQuery.trim()) {
    return []
  }

  const searchTerm = searchQuery.toLowerCase().trim()

  let query = supabase
    .from('dreams')
    .select(`
      *,
      profiles (display_name),
      reviews (*, profiles (display_name))
    `)

  if (userId) {
    query = query.neq('created_by', userId)
  }

  const { data, error } = await query
    .or(`title.ilike.%${searchTerm}%,content.ilike.%${searchTerm}%`)
    .order('created_at', { ascending: false })
    .limit(20)
  
  if (error) throw error
  return data
}
