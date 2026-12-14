<script lang="ts">
    // Shows an author's name as a link to their profile page.
    // Renders plain text when there is no profile to link to (e.g. the original seed dreams).
    export let userId: string | null | undefined = null;
    export let name: string;
    export let linkable = true;
</script>

{#if userId && linkable}<a class="author-link" href="/profile/{userId}">{name}</a>{:else}{name}{/if}

<style>
    .author-link {
        color: inherit;
        text-decoration: none;
    }
    
    .author-link:hover,
    .author-link:focus-visible {
        color: var(--text-primary);
        text-decoration: underline;
    }
</style>
