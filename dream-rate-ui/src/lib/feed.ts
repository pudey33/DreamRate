// Shape a dream (with its embedded reviews) into the props DreamFeedCard expects.
// Shared by the homepage feed and the profile page.
export function toFeedItem(item: any) {
  return {
    dream: item,
    reviews: item.reviews || [],
    reviewCount: item.reviews?.length || 0,
    averageRating: item.reviews?.length > 0
      ? item.reviews.reduce((sum: number, r: any) => sum + r.overall_rating, 0) / item.reviews.length
      : 0
  }
}
