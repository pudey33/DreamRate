<script lang="ts">
    import { page } from '$app/state';
    import { goto, afterNavigate } from '$app/navigation';
    import { user } from '../../../lib/auth';
    import { getProfile, getDreamsByAuthor } from '../../../lib/supabase/queries';
    import { toFeedItem } from '../../../lib/feed';
    import { ANONYMOUS_AUTHOR } from '../../../lib/supabase/types';
    import type { Profile } from '../../../lib/supabase/types';
    import DreamFeedCard from '../../../components/DreamFeedCard.svelte';
    import ProfileModal from '../../../components/ProfileModal.svelte';
    import Toast from '../../../components/Toast.svelte';
    
    const PAGE_SIZE = 10;
    const UUID_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
    
    let profileId = '';
    let profile: Profile | null = null;
    let items: any[] = [];
    let totalDreams = 0;
    let loading = true;
    let loadingMore = false;
    let notFound = false;
    let error: string | null = null;
    let loadMoreError = false;
    let generation = 0; // bumped on every (re)load so late responses for a previous profile are ignored
    let showEditModal = false;
    
    // Toast state
    let showToast = false;
    let toastMessage = '';
    let toastType: 'success' | 'error' | 'info' = 'success';
    
    $: isOwnProfile = Boolean($user && profileId && $user.id === profileId);
    $: displayName = profile?.display_name?.trim() || ANONYMOUS_AUTHOR;
    $: initial = ([...displayName][0] ?? '?').toUpperCase();
    $: hasMore = items.length < totalDreams;
    $: memberSince = profile
        ? new Date(profile.created_at).toLocaleDateString('en-US', { month: 'long', year: 'numeric' })
        : '';
    
    // Runs on first load and again whenever we navigate to a different profile, since SvelteKit reuses this component
    afterNavigate(() => {
        loadProfilePage(page.params.id ?? '');
    });
    
    async function loadProfilePage(id: string) {
        const current = ++generation;
        profileId = id;
        profile = null;
        items = [];
        totalDreams = 0;
        notFound = false;
        error = null;
        loadMoreError = false;
        loadingMore = false;
        loading = true;
        
        // Not a valid user ID, so there's nothing to look up
        if (!UUID_PATTERN.test(id)) {
            notFound = true;
            loading = false;
            return;
        }
        
        try {
            const [loadedProfile, firstPage] = await Promise.all([
                getProfile(id),
                getDreamsByAuthor(id, 0, PAGE_SIZE)
            ]);
            if (current !== generation) return;
            
            if (!loadedProfile) {
                notFound = true;
                return;
            }
            profile = loadedProfile;
            items = firstPage.dreams.map(toFeedItem);
            totalDreams = firstPage.total;
        } catch (err) {
            if (current !== generation) return;
            console.error('Error loading profile:', err);
            error = 'Failed to load this profile. Please try again.';
        } finally {
            if (current === generation) loading = false;
        }
    }
    
    async function loadMore() {
        if (loading || loadingMore || !hasMore) return;
        
        const current = generation;
        loadingMore = true;
        loadMoreError = false;
        
        try {
            const result = await getDreamsByAuthor(profileId, items.length, PAGE_SIZE);
            if (current !== generation) return;
            items = [...items, ...result.dreams.map(toFeedItem)];
            totalDreams = result.total;
        } catch (err) {
            if (current !== generation) return;
            console.error('Error loading more dreams:', err);
            loadMoreError = true;
        } finally {
            if (current === generation) loadingMore = false;
        }
    }
    
    async function handleProfileSaved() {
        toastMessage = 'Profile updated! ✨';
        toastType = 'success';
        showToast = true;
        await loadProfilePage(profileId);
    }
    
    function goBack() {
        goto('/');
    }
</script>

<svelte:head>
    <title>{profile ? `${displayName} · Dream Rater` : 'Profile · Dream Rater'}</title>
</svelte:head>

<div class="profile-page">
    <div class="profile-header-bar">
        <button class="back-btn" on:click={goBack}>
            ← Back to Feed
        </button>
    </div>
    
    <div class="profile-content">
        {#if loading}
            <div class="state">
                <div class="loading-spinner"></div>
                <p>Loading profile...</p>
            </div>
        {:else if notFound}
            <div class="state">
                <div class="state-icon">🔍</div>
                <h3>Profile not found</h3>
                <p>This dreamer doesn't exist, or the link is wrong.</p>
            </div>
        {:else if error}
            <div class="state">
                <div class="state-icon">⚠️</div>
                <h3>Oops! Something went wrong</h3>
                <p>{error}</p>
                <button class="retry-btn" on:click={() => loadProfilePage(profileId)}>Try Again</button>
            </div>
        {:else if profile}
            <div class="profile-card">
                <div class="avatar" aria-hidden="true">{initial}</div>
                <div class="profile-info">
                    <h1 class="profile-name">{displayName}</h1>
                    <div class="profile-meta">
                        Member since {memberSince} · {totalDreams} dream{totalDreams !== 1 ? 's' : ''}
                    </div>
                    {#if profile.bio}
                        <p class="profile-bio">{profile.bio}</p>
                    {:else if isOwnProfile}
                        <p class="profile-bio empty">You haven't written an About Me yet.</p>
                    {/if}
                    {#if isOwnProfile}
                        <button class="edit-profile-btn" on:click={() => showEditModal = true}>
                            ✏️ Edit Profile
                        </button>
                    {/if}
                </div>
            </div>
            
            <h2 class="dreams-heading">
                {isOwnProfile ? 'Your Dreams' : `Dreams by ${displayName}`}
            </h2>
            
            {#if items.length === 0}
                <div class="no-dreams">
                    <div class="state-icon">💭</div>
                    <p>{isOwnProfile ? "You haven't shared any dreams yet." : 'No dreams shared yet.'}</p>
                </div>
            {:else}
                <div class="dreams-list">
                    {#each items as item (item.dream.id)}
                        <DreamFeedCard
                            dream={item.dream}
                            reviews={item.reviews}
                            reviewCount={item.reviewCount}
                            averageRating={item.averageRating}
                            showAuthor={false}
                        />
                    {/each}
                </div>
                
                <div class="list-footer">
                    {#if loadingMore}
                        <div class="loading-spinner small" role="status" aria-label="Loading more dreams"></div>
                    {:else if loadMoreError}
                        <p>Couldn't load more dreams.</p>
                        <button class="retry-btn" on:click={loadMore}>Try Again</button>
                    {:else if hasMore}
                        <button class="more-btn" on:click={loadMore}>Show more dreams</button>
                    {/if}
                </div>
            {/if}
        {/if}
    </div>
</div>

{#if isOwnProfile}
    <ProfileModal
        bind:show={showEditModal}
        on:close={() => showEditModal = false}
        on:success={handleProfileSaved}
    />
{/if}

<Toast
    bind:show={showToast}
    message={toastMessage}
    type={toastType}
    on:dismiss={() => showToast = false}
/>

<style>
    .profile-page {
        min-height: 100vh;
        background: var(--bg-primary);
        display: flex;
        flex-direction: column;
    }
    
    .profile-header-bar {
        padding: var(--spacing);
        border-bottom: 1px solid var(--border-color);
        background: var(--bg-secondary);
    }
    
    .back-btn {
        background: var(--bg-tertiary);
        color: var(--text-primary);
        border: 1px solid var(--border-color);
        padding: calc(var(--spacing) * 1.5) calc(var(--spacing) * 2);
        border-radius: var(--rad);
        font-size: var(--normal);
        font-weight: 500;
        cursor: pointer;
        transition: all 0.2s ease;
    }
    
    .back-btn:hover {
        background: var(--bg-primary);
        transform: translateY(-1px);
    }
    
    .profile-content {
        flex: 1;
        max-width: 900px;
        width: 100%;
        margin: 0 auto;
        padding: calc(var(--spacing) * 3);
    }
    
    .state,
    .no-dreams {
        display: flex;
        flex-direction: column;
        align-items: center;
        justify-content: center;
        text-align: center;
        color: var(--text-secondary);
    }
    
    .state {
        min-height: 400px;
    }
    
    .no-dreams {
        padding: calc(var(--spacing) * 4) 0;
    }
    
    .state h3 {
        margin: 0 0 var(--spacing) 0;
        font-size: var(--x-larger);
        color: var(--text-primary);
    }
    
    .state p,
    .no-dreams p {
        margin: 0;
        font-size: var(--larger);
    }
    
    .state-icon {
        font-size: 3rem;
        margin-bottom: var(--spacing);
        opacity: 0.8;
    }
    
    .profile-card {
        display: flex;
        gap: calc(var(--spacing) * 2.5);
        align-items: flex-start;
        background: var(--bg-secondary);
        border: 1px solid var(--border-color);
        border-radius: var(--rad);
        padding: calc(var(--spacing) * 3);
        margin-bottom: calc(var(--spacing) * 3);
    }
    
    .avatar {
        flex-shrink: 0;
        width: 80px;
        height: 80px;
        border-radius: 50%;
        display: flex;
        align-items: center;
        justify-content: center;
        background: linear-gradient(135deg, #667eea 0%, #764ba2 100%);
        color: white;
        font-size: 2.2rem;
        font-weight: 700;
        box-shadow: 0 2px 8px rgba(102, 126, 234, 0.3);
    }
    
    .profile-info {
        min-width: 0;
        flex: 1;
    }
    
    .profile-name {
        margin: 0 0 calc(var(--spacing) / 2) 0;
        font-size: var(--xx-larger);
        font-weight: bold;
        color: var(--text-primary);
        overflow-wrap: anywhere;
    }
    
    .profile-meta {
        color: var(--text-muted);
        font-size: var(--normal);
        margin-bottom: var(--spacing);
    }
    
    .profile-bio {
        margin: 0 0 var(--spacing) 0;
        color: var(--text-secondary);
        font-size: var(--larger);
        line-height: 1.7;
        white-space: pre-wrap;
        overflow-wrap: anywhere;
    }
    
    .profile-bio.empty {
        color: var(--text-muted);
        font-style: italic;
    }
    
    .edit-profile-btn {
        background: var(--bg-tertiary);
        color: var(--text-primary);
        border: 1px solid var(--border-color);
        padding: var(--spacing) calc(var(--spacing) * 2);
        border-radius: var(--rad);
        font-size: var(--normal);
        font-weight: 500;
        cursor: pointer;
        transition: all 0.2s ease;
    }
    
    .edit-profile-btn:hover {
        background: var(--bg-primary);
        transform: translateY(-1px);
    }
    
    .dreams-heading {
        margin: 0 0 calc(var(--spacing) * 2) 0;
        padding-bottom: var(--spacing);
        border-bottom: 2px solid var(--border-color);
        font-size: var(--x-larger);
        color: var(--text-primary);
        overflow-wrap: anywhere;
    }
    
    .dreams-list {
        display: flex;
        flex-direction: column;
        gap: calc(var(--spacing) * 3);
    }
    
    .list-footer {
        display: flex;
        flex-direction: column;
        align-items: center;
        gap: var(--spacing);
        padding: calc(var(--spacing) * 2) 0;
        color: var(--text-muted);
    }
    
    .list-footer p {
        margin: 0;
    }
    
    .more-btn,
    .retry-btn {
        border: none;
        border-radius: var(--rad);
        padding: calc(var(--spacing) * 1.5) calc(var(--spacing) * 2);
        font-size: var(--normal);
        font-weight: 600;
        cursor: pointer;
        transition: all 0.2s ease;
    }
    
    .more-btn {
        background: linear-gradient(135deg, #667eea 0%, #764ba2 100%);
        color: white;
        box-shadow: 0 2px 8px rgba(102, 126, 234, 0.2);
    }
    
    .retry-btn {
        background: #dc3545;
        color: white;
        margin-top: var(--spacing);
    }
    
    .more-btn:hover,
    .retry-btn:hover {
        transform: translateY(-1px);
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
    
    .loading-spinner.small {
        width: 28px;
        height: 28px;
        border-width: 3px;
        margin-bottom: 0;
    }
    
    @keyframes spin {
        0% { transform: rotate(0deg); }
        100% { transform: rotate(360deg); }
    }
    
    @media (max-width: 768px) {
        .profile-header-bar {
            position: sticky;
            top: 0;
            z-index: 20;
            padding-top: max(var(--spacing), env(safe-area-inset-top));
        }
        
        .back-btn {
            min-height: 44px;
        }
        
        .profile-content {
            padding: var(--spacing);
        }
        
        .profile-card {
            flex-direction: column;
            align-items: center;
            text-align: center;
            padding: calc(var(--spacing) * 2);
        }
        
        .avatar {
            width: 72px;
            height: 72px;
            font-size: 2rem;
        }
        
        .profile-name {
            font-size: var(--x-larger);
        }
    }
</style>
