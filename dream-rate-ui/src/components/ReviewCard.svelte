<script lang="ts">
    import { getAuthorName } from '../lib/supabase/types';
    import type { Review } from '../lib/supabase/types';
    import EditedMark from './EditedMark.svelte';
    import AuthorLink from './AuthorLink.svelte';
    
    export let review: Review;
    export let compact: boolean = false;
    
    // Function to generate star rating display
    function getStarRating(rating: number): string {
        const stars: string[] = [];
        const fullStars = Math.floor(rating);
        
        for (let i = 0; i < fullStars; i++) {
            stars.push('★');
        }
        
        while (stars.length < 5) {
            stars.push('☆');
        }
        
        return stars.join('');
    }
    
    // Format date
    function formatDate(dateString: string): string {
        const date = new Date(dateString);
        return date.toLocaleDateString('en-US', { 
            year: 'numeric', 
            month: 'short', 
            day: 'numeric' 
        });
    }
</script>

<div class="review-card" class:compact>
    <div class="review-header">
        <div class="ratings">
            <div class="overall-rating">
                <span class="stars">{getStarRating(review.overall_rating)}</span>
                <span class="rating-value">{review.overall_rating}/5</span>
            </div>
            <div class="additional-ratings">
                {#if review.ethics_rating}
                    <span class="sub-rating">Ethics: {review.ethics_rating}/5</span>
                {/if}
                {#if review.creativity_rating}
                    <span class="sub-rating">Creativity: {review.creativity_rating}/5</span>
                {/if}
                {#if review.writing_rating}
                    <span class="sub-rating">Writing: {review.writing_rating}/5</span>
                {/if}
            </div>
        </div>
        <div class="review-date">
            <span class="review-author"><AuthorLink userId={review.created_by} name={getAuthorName(review)} linkable={Boolean(review.profiles)} /></span>
            <span aria-hidden="true">·</span>
            <span class="review-when">{formatDate(review.created_at)}<EditedMark editedAt={review.edited_at} align="end" /></span>
        </div>
    </div>
    
    <div class="review-content" class:truncated={compact}>
        <p>{review.content}</p>
    </div>
    
    {#if review.interpretation}
        <div class="interpretation">
            <div class="interpretation-label">Interpretation</div>
            <div class="review-content" class:truncated={compact}>
                <p>{review.interpretation}</p>
            </div>
        </div>
    {/if}
</div>

<style>
    .review-card {
        background: var(--bg-secondary);
        border: 1px solid var(--border-color);
        border-radius: var(--rad);
        padding: var(--spacing);
        transition: all 0.2s ease;
    }
    
    .review-card:hover {
        border-color: var(--text-secondary);
        box-shadow: 0 2px 8px rgba(0, 0, 0, 0.1);
    }
    
    .review-card.compact {
        padding: calc(var(--spacing) * 0.75);
    }
    
    .review-header {
        display: flex;
        justify-content: space-between;
        align-items: flex-start;
        margin-bottom: var(--spacing);
        gap: var(--spacing);
    }
    
    .ratings {
        display: flex;
        flex-direction: column;
        gap: calc(var(--spacing) / 2);
    }
    
    .overall-rating {
        display: flex;
        align-items: center;
        gap: calc(var(--spacing) / 2);
    }
    
    .stars {
        font-size: var(--larger);
        color: #ffd700;
        letter-spacing: 1px;
    }
    
    .rating-value {
        font-size: var(--normal);
        font-weight: 600;
        color: var(--text-primary);
    }
    
    .additional-ratings {
        display: flex;
        gap: var(--spacing);
        flex-wrap: wrap;
    }
    
    .sub-rating {
        font-size: var(--smaller);
        color: var(--text-secondary);
        background: var(--bg-tertiary);
        padding: calc(var(--spacing) / 4) calc(var(--spacing) / 2);
        border-radius: var(--rad);
    }
    
    .review-date {
        display: flex;
        align-items: baseline;
        gap: calc(var(--spacing) / 2);
        min-width: 0;
        font-size: var(--smaller);
        color: var(--text-muted);
        white-space: nowrap;
    }
    
    .review-author {
        font-weight: 600;
        max-width: 160px;
        overflow: hidden;
        text-overflow: ellipsis;
    }
    
    .review-content {
        color: var(--text-secondary);
        line-height: 1.6;
    }
    
    .review-content p {
        margin: 0;
    }
    
    .interpretation .review-content p {
        white-space: pre-wrap;
    }
    
    .interpretation {
        margin-top: var(--spacing);
        padding-top: var(--spacing);
        border-top: 1px dashed var(--border-color);
    }
    
    .interpretation-label {
        font-size: var(--smaller);
        font-weight: 600;
        color: var(--text-primary);
        margin-bottom: calc(var(--spacing) / 4);
    }
    
    .review-content.truncated p {
        display: -webkit-box;
        -webkit-line-clamp: 2;
        line-clamp: 2;
        -webkit-box-orient: vertical;
        overflow: hidden;
    }
    
    @media (max-width: 768px) {
        .review-header {
            flex-direction: column;
        }
        
        /* The date sits at the left edge when the header stacks, so grow the popup rightwards */
        .review-date :global(.edited-mark.align-end .edited-popup) {
            left: 0;
            right: auto;
        }
        
        .additional-ratings {
            flex-direction: row;
            flex-wrap: wrap;
            gap: calc(var(--spacing) / 2);
        }
        
        .review-content p {
            overflow-wrap: anywhere;
        }
    }
</style>
