<script lang="ts">
    // Shows a "*" with a "Last edited <full date and time>" popup on hover/focus.
    // Renders nothing when the item has never been edited.
    export let editedAt: string | null | undefined = null;
    // Set false when nested inside another interactive element (e.g. a button)
    export let focusable = true;
    // 'start' grows the popup to the right of the "*", 'end' grows it to the left
    export let align: 'start' | 'end' = 'start';
    
    function formatEdited(value: string): string {
        return new Date(value).toLocaleString('en-US', {
            year: 'numeric',
            month: 'long',
            day: 'numeric',
            hour: 'numeric',
            minute: '2-digit',
            second: '2-digit',
            timeZoneName: 'short'
        });
    }
    
    $: label = editedAt ? `Last edited ${formatEdited(editedAt)}` : '';
</script>

{#if editedAt}
    <!-- svelte-ignore a11y_no_noninteractive_tabindex -->
    <span
        class="edited-mark"
        class:align-end={align === 'end'}
        role="note"
        aria-label={label}
        tabindex={focusable ? 0 : undefined}
    >*<span class="edited-popup" aria-hidden="true">{label}</span></span>
{/if}

<style>
    .edited-mark {
        position: relative;
        display: inline-block;
        margin-left: 1px;
        font-weight: 700;
        color: var(--text-secondary);
        cursor: help;
        outline: none;
    }
    
    .edited-mark:focus-visible {
        color: var(--text-primary);
    }
    
    .edited-popup {
        display: none;
        position: absolute;
        bottom: calc(100% + 6px);
        left: 0;
        width: max-content;
        max-width: min(260px, 70vw);
        padding: calc(var(--spacing) * 0.5) var(--spacing);
        background: var(--bg-primary);
        color: var(--text-primary);
        border: 1px solid var(--border-color);
        border-radius: var(--rad);
        box-shadow: 0 4px 12px rgba(0, 0, 0, 0.25);
        font-size: var(--small);
        font-weight: 400;
        line-height: 1.4;
        text-align: left;
        white-space: normal;
        pointer-events: none;
        z-index: 30;
    }
    
    .align-end .edited-popup {
        left: auto;
        right: 0;
    }
    
    .edited-mark:hover .edited-popup,
    .edited-mark:focus .edited-popup {
        display: block;
    }
</style>
