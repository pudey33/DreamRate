<script lang="ts">
    import { onDestroy } from 'svelte';
    import DreamFeedCard from '../components/DreamFeedCard.svelte';
    import DreamSearch from '../components/DreamSearch.svelte';
    import LoginModal from '../components/LoginModal.svelte';
    import DreamEntryModal from '../components/DreamEntryModal.svelte';
    import ProfileModal from '../components/ProfileModal.svelte';
    import Sidebar from '../components/Sidebar.svelte';
    import Toast from '../components/Toast.svelte';
    import { user, auth, loading as authLoading, permissions } from '../lib/auth';
    import { getShuffledDreamIds, getDreamsByIds } from '../lib/supabase/queries';
    import { toFeedItem } from '../lib/feed';
    import type { Dream } from '../lib/supabase/types';
    
    const taglines = [
        'The dankest dreams. The dankest community.',
        'Dream Big, Write Bigger',
        'Sleepy Sweeping Swaggy Salience',
        "Dive into somebody else's mind",
        'Dreams, the original psychedelic!',
        'Written while groggy!',
        "Do Electric Sheep dream? Then don't Use AI for your dreams!"
    ];
    const tagline = taglines[Math.floor(Math.random() * taglines.length)];
    
    let showLoginModal = false;
    let showDreamEntryModal = false;
    let showProfileModal = false;
    let pendingDreamEntry = false;
    let selectedDream: any = null;
    let sidebarRef: any; // Reference to sidebar component
    let drawerOpen = false; // Mobile slide-out drawer state
    
    // Toast state
    let showToast = false;
    let toastMessage = '';
    let toastType: 'success' | 'error' | 'info' = 'success';
    
    // Supabase dreams data
    let supabaseDreams: Dream[] = [];
    let transformedDreams: any[] = [];
    let loading = true;
    let error: string | null = null;
    let lastFetchedForUser: string | null | undefined = undefined;
    
    // Infinite scroll: a shuffled list of every dream ID, loaded PAGE_SIZE at a time
    const PAGE_SIZE = 10;
    let shuffledIds: number[] = [];
    let nextIndex = 0;
    let loadingMore = false;
    let loadMoreError = false;
    let feedGeneration = 0; // bumped on every reset so late responses from an old feed are ignored
    let feedEl: HTMLElement | undefined;
    let sentinelEl: HTMLElement | undefined;
    let observer: IntersectionObserver | undefined;
    
    $: hasMore = nextIndex < shuffledIds.length;
    
    // Sidebar event handlers
    function handleSidebarLogout() {
        auth.signOut();
    }
    
    function requestLogDream() {
        drawerOpen = false;
        if (!$permissions.canCreateDreams) {
            pendingDreamEntry = true;
            showLoginModal = true;
            return;
        }
        showDreamEntryModal = true;
    }
    
    function handleSidebarShowDreamEntry() {
        requestLogDream();
    }
    
    function handleSidebarDreamSelect(event: any) {
        selectedDream = event.detail;
        console.log('Dream selected for editing:', selectedDream);
        // TODO: Implement dream editing functionality
    }
    
    function handleLoginClose() {
        showLoginModal = false;
        pendingDreamEntry = false;
    }
    
    function handleLoginSuccess(event: any) {
        console.log('Login successful:', event.detail);
        showLoginModal = false;
        if (pendingDreamEntry) {
            pendingDreamEntry = false;
            showDreamEntryModal = true;
        }
    }
    
    function handleDreamEntrySuccess() {
        console.log('Dream submitted successfully');
        // Refresh the dreams feed to potentially show the new dream
        fetchRandomDreams();
        // Refresh the sidebar's user dreams
        if (sidebarRef) {
            sidebarRef.refreshUserDreams();
        }
        // Show success toast
        showSuccessToast('Dream shared successfully! 🌟');
    }
    
    function handleSidebarEditProfile() {
        drawerOpen = false;
        showProfileModal = true;
    }
    
    function handleProfileSuccess() {
        // Dreams and reviews show the author's name from the profile, so reload the feed to pick up a new name
        fetchRandomDreams();
        showSuccessToast('Profile updated! ✨');
    }
    
    // Toast helper functions
    function showSuccessToast(message: string) {
        toastMessage = message;
        toastType = 'success';
        showToast = true;
    }
    
    function showErrorToast(message: string) {
        toastMessage = message;
        toastType = 'error';
        showToast = true;
    }
    
    function handleToastDismiss() {
        showToast = false;
    }
    
    // Transform Supabase Dream to DreamView format
    function transformDream(dream: Dream): any {
        // Generate default colors for tags
        const tagColors = ['#ff6b6b', '#45b7d1', '#96ceb4', '#feca57', '#ff9ff3', '#a8e6cf', '#dda0dd', '#98d8c8'];
        
        // Parse tags from JSONB or use empty array
        let tags: Array<{ color: string; text: string }> = [];
        if (dream.tags && Array.isArray(dream.tags)) {
            tags = dream.tags.map((tag: string, index: number) => ({
                color: tagColors[index % tagColors.length],
                text: tag
            }));
        }
        
        // Format date
        const formattedDate = new Date(dream.created_at).toLocaleDateString('en-US', {
            year: 'numeric',
            month: 'long',
            day: 'numeric'
        });
        
        return {
            id: dream.id,
            title: dream.title,
            date: formattedDate,
            rating: 0, // Placeholder since dreams are unreviewed
            tags: tags,
            text: dream.content || 'No content available', // Use 'content' field from database
            created_by: dream.created_by
        };
    }
    

    
    // Load the next page of the shuffled feed. Safe to call repeatedly (e.g. from the scroll observer).
    async function loadMoreDreams() {
        if (loading || loadingMore || !hasMore) return;
        
        const generation = feedGeneration;
        const batch = shuffledIds.slice(nextIndex, nextIndex + PAGE_SIZE);
        loadingMore = true;
        loadMoreError = false;
        
        try {
            const dreams = await getDreamsByIds(batch);
            if (generation !== feedGeneration) return; // the feed was reset while this was loading
            transformedDreams = [...transformedDreams, ...dreams.map(toFeedItem)];
            nextIndex += batch.length;
        } catch (err) {
            if (generation !== feedGeneration) return;
            console.error('Error loading more dreams:', err);
            loadMoreError = true;
        } finally {
            if (generation === feedGeneration) loadingMore = false;
        }
    }
    
    // (Re)start the feed: shuffle all dream IDs, then load the first page
    async function fetchRandomDreams() {
        if (!$permissions.canViewDreams) return;
        
        const generation = ++feedGeneration;
        loading = true;
        loadingMore = false;
        loadMoreError = false;
        error = null;
        
        try {
            const ids = await getShuffledDreamIds($user?.id ?? null);
            if (generation !== feedGeneration) return;
            
            const firstBatch = ids.slice(0, PAGE_SIZE);
            const dreams = await getDreamsByIds(firstBatch);
            if (generation !== feedGeneration) return;
            
            shuffledIds = ids;
            nextIndex = firstBatch.length;
            transformedDreams = dreams.map(toFeedItem);
        } catch (err) {
            if (generation !== feedGeneration) return;
            console.error('Error fetching dreams:', err);
            error = 'Failed to load dreams. Please try again.';
        } finally {
            if (generation === feedGeneration) loading = false;
        }
    }
    
    // Watch the sentinel at the bottom of the feed; when it scrolls into view, load the next page.
    // The root is the scrolling feed container, and rootMargin starts loading a bit early.
    function connectObserver(feed: HTMLElement | undefined, sentinel: HTMLElement | undefined) {
        observer?.disconnect();
        observer = undefined;
        if (!feed || !sentinel || typeof IntersectionObserver === 'undefined') return;
        
        observer = new IntersectionObserver(
            (entries) => {
                if (entries.some((entry) => entry.isIntersecting)) loadMoreDreams();
            },
            { root: feed, rootMargin: '0px 0px 400px 0px' }
        );
        observer.observe(sentinel);
    }
    
    $: connectObserver(feedEl, sentinelEl);
    
    // A short first page may not fill the screen, which would leave the sentinel visible and never
    // re-fire. After each page lands, load another if the sentinel is still in view.
    $: if (observer && sentinelEl && !loading && !loadingMore && !loadMoreError && hasMore) {
        observer.unobserve(sentinelEl);
        observer.observe(sentinelEl);
    }
    
    onDestroy(() => observer?.disconnect());
    
    // Load dreams once auth state resolves and re-fetch if user logs in or out
    $: if (!$authLoading) {
        const currentUserId = $user?.id ?? null;
        if (currentUserId !== lastFetchedForUser) {
            lastFetchedForUser = currentUserId;
            fetchRandomDreams();
        }
    }
    
    // Sidebar dream selection (removed functionality as requested)
    function handleDreamSelect(event: any) {
        // Functionality removed as requested
        console.log('Sidebar dream selection disabled');
    }
    
    function goToNextDream() {
        // This will be handled by individual DreamView components
    }
    
    function goToPreviousDream() {
        // This will be handled by individual DreamView components
    }
    
    function updateDreamRating(newRating: number) {
        // This will be handled by individual DreamView components
    }
</script>

<div class="page-container">
    <Sidebar 
        bind:this={sidebarRef}
        user={$user}
        mobileOpen={drawerOpen}
        on:close={() => drawerOpen = false}
        on:login={() => { drawerOpen = false; showLoginModal = true; }}
        on:logout={() => { drawerOpen = false; handleSidebarLogout(); }}
        on:showDreamEntry={handleSidebarShowDreamEntry}
        on:editProfile={handleSidebarEditProfile}
        on:dreamSelect={handleSidebarDreamSelect}
    />
    <div class="content">
        <div class="content-header">
            <button class="menu-btn mobile-only" aria-label="Open menu" on:click={() => drawerOpen = true}>
                ☰
            </button>
            <span class="mobile-title mobile-only">Dream Rater</span>
            {#if !$user}
                <button class="login-icon-btn mobile-only" aria-label="Log in" title="Log in" on:click={() => showLoginModal = true}>
                    <svg viewBox="0 0 24 24" width="22" height="22" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">
                        <path d="M15 3h4a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2h-4" />
                        <polyline points="10 17 15 12 10 7" />
                        <line x1="15" y1="12" x2="3" y2="12" />
                    </svg>
                </button>
            {/if}
        </div>
        <div class="content-main">
            {#if $authLoading || loading}
                <div class="loading-state">
                    <div class="loading-spinner"></div>
                    <p>Loading dreams...</p>
                </div>
            {:else if error}
                <div class="error-state">
                    <div class="error-icon">⚠️</div>
                    <h3>Oops! Something went wrong</h3>
                    <p>{error}</p>
                    <button class="retry-btn" on:click={fetchRandomDreams}>
                        Try Again
                    </button>
                </div>
            {:else if transformedDreams.length === 0}
                <div class="empty-state">
                    <div class="empty-icon">💭</div>
                    <h3>No dreams found</h3>
                    <p>Be the first to share a dream with the community!</p>
                </div>
            {:else}
                <div class="dreams-feed" bind:this={feedEl}>
                    <div class="feed-header">
                        <h2>Dream Rater</h2>
                        <p>{tagline}</p>
                    </div>
                    <div class="log-dream-row mobile-only">
                        <button class="log-dream-btn" on:click={requestLogDream}>
                            <span aria-hidden="true">✨</span> Log Dream
                        </button>
                    </div>
                    <div class="desktop-only">
                        <DreamSearch />
                    </div>
                    <div class="dreams-list">
                        {#each transformedDreams as item, index}
                            <DreamFeedCard 
                                dream={item.dream}
                                reviews={item.reviews}
                                reviewCount={item.reviewCount}
                                averageRating={item.averageRating}
                            />
                        {/each}
                    </div>
                    
                    <div class="feed-footer" bind:this={sentinelEl}>
                        {#if loadingMore}
                            <div class="loading-spinner small" role="status" aria-label="Loading more dreams"></div>
                        {:else if loadMoreError}
                            <p>Couldn't load more dreams.</p>
                            <button class="retry-btn" on:click={loadMoreDreams}>Try Again</button>
                        {:else if !hasMore}
                            <p>You've reached the end of the dreams. 💤</p>
                        {/if}
                    </div>
                </div>
            {/if}
        </div>
    </div>
</div>

<LoginModal 
    show={showLoginModal} 
    on:close={handleLoginClose}
    on:submit={handleLoginSuccess}
/>

<DreamEntryModal 
    show={showDreamEntryModal} 
    on:close={() => showDreamEntryModal = false}
    on:success={handleDreamEntrySuccess}
/>

<ProfileModal
    bind:show={showProfileModal}
    on:close={() => showProfileModal = false}
    on:success={handleProfileSuccess}
/>

<Toast 
    bind:show={showToast}
    message={toastMessage}
    type={toastType}
    on:dismiss={handleToastDismiss}
/>

<style>
    .page-container {
        display: flex;
        height: 100vh;
        background: var(--bg-primary);
    }
    
    .content {
        flex: 1;
        display: flex;
        flex-direction: column;
        overflow: hidden;
    }
    
    /* Only holds the mobile menu button and title, so it is hidden on desktop (see the mobile media query) */
    .content-header {
        padding: var(--spacing);
        border-bottom: 1px solid var(--border-color);
        display: none;
        justify-content: flex-end;
        align-items: center;
        min-height: 60px;
    }
    
    .content-main {
        flex: 1;
        overflow: hidden;
    }

    /* Loading state styles */
    .loading-state {
        display: flex;
        flex-direction: column;
        align-items: center;
        justify-content: center;
        height: 100%;
        padding: calc(var(--spacing) * 3);
    }
    
    .loading-spinner {
        width: 40px;
        height: 40px;
        border: 4px solid var(--border-color);
        border-top: 4px solid #667eea;
        border-radius: 50%;
        animation: spin 1s linear infinite;
        margin-bottom: var(--spacing);
    }
    
    @keyframes spin {
        0% { transform: rotate(0deg); }
        100% { transform: rotate(360deg); }
    }
    
    .loading-state p {
        font-size: var(--larger);
        color: var(--text-secondary);
        margin: 0;
    }
    
    /* Error state styles */
    .error-state {
        display: flex;
        flex-direction: column;
        align-items: center;
        justify-content: center;
        height: 100%;
        padding: calc(var(--spacing) * 3);
        text-align: center;
    }
    
    .error-icon {
        font-size: 3rem;
        margin-bottom: var(--spacing);
        opacity: 0.8;
    }
    
    .error-state h3 {
        font-size: var(--x-larger);
        color: var(--text-primary);
        margin: 0 0 var(--spacing) 0;
        font-weight: 600;
    }
    
    .error-state p {
        font-size: var(--larger);
        color: var(--text-secondary);
        margin: 0 0 calc(var(--spacing) * 2) 0;
        line-height: 1.5;
    }
    
    .retry-btn {
        background: #dc3545;
        color: white;
        border: none;
        padding: calc(var(--spacing) * 1.5) calc(var(--spacing) * 2);
        border-radius: var(--rad);
        font-size: var(--normal);
        font-weight: 500;
        cursor: pointer;
        transition: all 0.2s ease;
    }
    
    .retry-btn:hover {
        background: #c82333;
        transform: translateY(-1px);
    }
    
    /* Empty state styles */
    .empty-state {
        display: flex;
        flex-direction: column;
        align-items: center;
        justify-content: center;
        height: 100%;
        padding: calc(var(--spacing) * 3);
        text-align: center;
    }
    
    .empty-icon {
        font-size: 4rem;
        margin-bottom: var(--spacing);
        opacity: 0.6;
    }
    
    .empty-state h3 {
        font-size: var(--x-larger);
        color: var(--text-primary);
        margin: 0 0 var(--spacing) 0;
        font-weight: 600;
    }
    
    .empty-state p {
        font-size: var(--larger);
        color: var(--text-secondary);
        margin: 0;
        line-height: 1.5;
    }
    
    /* Dreams feed styles */
    .dreams-feed {
        height: 100%;
        overflow-y: auto;
        padding: calc(var(--spacing) * 2);
    }
    
    .feed-header {
        text-align: center;
        margin-bottom: calc(var(--spacing) * 3);
        padding-bottom: calc(var(--spacing) * 2);
        border-bottom: 2px solid var(--border-color);
    }
    
    .feed-header h2 {
        font-size: var(--xx-larger);
        color: var(--text-primary);
        margin: 0 0 var(--spacing) 0;
        font-weight: 700;
        background: linear-gradient(135deg, #667eea 0%, #764ba2 100%);
        -webkit-background-clip: text;
        -webkit-text-fill-color: transparent;
        background-clip: text;
    }
    
    .feed-header p {
        font-size: var(--larger);
        color: var(--text-secondary);
        margin: 0;
        font-weight: 500;
    }
    
    .dreams-list {
        display: flex;
        flex-direction: column;
        gap: calc(var(--spacing) * 3);
    }
    
    .feed-footer {
        display: flex;
        flex-direction: column;
        align-items: center;
        justify-content: center;
        gap: var(--spacing);
        min-height: 80px;
        padding: calc(var(--spacing) * 2) 0;
        color: var(--text-muted);
        text-align: center;
    }
    
    .feed-footer p {
        margin: 0;
        font-size: var(--normal);
    }
    
    .loading-spinner.small {
        width: 28px;
        height: 28px;
        border-width: 3px;
        margin-bottom: 0;
    }
    
    /* Mobile-only controls are hidden on desktop */
    .mobile-only {
        display: none;
    }
    
    /* Responsive design */
    @media (max-width: 768px) {
        .page-container {
            flex-direction: column;
        }
        
        .content {
            width: 100%;
        }
        
        .content-header {
            display: flex;
            position: sticky;
            top: 0;
            width: 100%;
            gap: var(--spacing);
            justify-content: space-between;
            background: var(--bg-secondary);
            padding-top: max(var(--spacing), env(safe-area-inset-top));
            flex-shrink: 0;
        }
        
        .mobile-only.mobile-title {
            display: block;
            flex: 1;
            font-size: var(--larger);
            font-weight: 700;
            color: var(--text-primary);
        }
        
        .desktop-only {
            display: none;
        }
        
        .log-dream-row.mobile-only {
            display: flex;
            justify-content: center;
            margin-bottom: calc(var(--spacing) * 2);
        }
        
        .log-dream-btn {
            display: inline-flex;
            align-items: center;
            justify-content: center;
            gap: calc(var(--spacing) / 2);
            min-height: 50px;
            padding: 0 calc(var(--spacing) * 4);
            background: linear-gradient(135deg, #667eea 0%, #764ba2 100%);
            color: white;
            border: none;
            border-radius: var(--rad);
            font-size: var(--normal);
            font-weight: 600;
            cursor: pointer;
            box-shadow: 0 2px 8px rgba(102, 126, 234, 0.2);
        }
        
        .menu-btn.mobile-only,
        .login-icon-btn.mobile-only {
            display: flex;
            align-items: center;
            justify-content: center;
            width: 44px;
            height: 44px;
            background: var(--bg-tertiary);
            border: 1px solid var(--border-color);
            border-radius: var(--rad);
            color: var(--text-primary);
            font-size: var(--x-larger);
            line-height: 1;
            cursor: pointer;
        }
        
        .dreams-feed {
            padding: var(--spacing);
        }
        
        .feed-header {
            margin-bottom: calc(var(--spacing) * 2);
        }
        
        .dreams-list {
            gap: calc(var(--spacing) * 2);
        }
    }
</style>
