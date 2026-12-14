<script lang="ts">
    import { createEventDispatcher } from 'svelte';
    import { getProfile } from '../lib/supabase/queries';
    import { updateProfile } from '../lib/supabase/mutations';
    import { user, auth } from '../lib/auth';
    import { DISPLAY_NAME_MIN, DISPLAY_NAME_MAX, PROFILE_BIO_MAX } from '../lib/supabase/types';
    
    export let show = false;
    
    const dispatch = createEventDispatcher();
    
    let displayName = '';
    let bio = '';
    let initialDisplayName = '';
    let initialBio = '';
    let loadingProfile = false;
    let saving = false;
    let error = '';
    let loadFailed = false;
    let openedBefore = false;
    
    $: trimmedName = displayName.trim();
    $: trimmedBio = bio.trim();
    $: nameValid = trimmedName.length >= DISPLAY_NAME_MIN && trimmedName.length <= DISPLAY_NAME_MAX;
    $: changed = trimmedName !== initialDisplayName || trimmedBio !== initialBio;
    $: canSave = !loadingProfile && !loadFailed && !saving && nameValid && changed;
    
    // Load the profile once each time the modal opens (not on every auth token refresh, which would wipe edits)
    $: if (show && !openedBefore) {
        openedBefore = true;
        loadProfile();
    } else if (!show) {
        openedBefore = false;
    }
    
    async function loadProfile() {
        if (!$user) {
            error = 'You must be logged in to edit your profile';
            loadFailed = true;
            return;
        }
        
        loadingProfile = true;
        loadFailed = false;
        error = '';
        
        try {
            const profile = await getProfile($user.id);
            if (!profile) {
                loadFailed = true;
                error = 'Your profile could not be found. Please try logging out and back in.';
                return;
            }
            displayName = profile.display_name ?? '';
            bio = profile.bio ?? '';
            initialDisplayName = displayName.trim();
            initialBio = bio.trim();
        } catch (err) {
            console.error('Error loading profile:', err);
            loadFailed = true;
            error = 'Failed to load your profile. Please try again.';
        } finally {
            loadingProfile = false;
        }
    }
    
    async function handleSubmit() {
        if (!canSave || !$user) return;
        
        saving = true;
        error = '';
        
        try {
            await updateProfile($user.id, {
                display_name: trimmedName,
                bio: trimmedBio || null
            });
            
            // The profile is the source of truth. Syncing auth metadata only keeps the sidebar greeting current,
            // so a failure here should not make the save look like it failed.
            if (trimmedName !== initialDisplayName) {
                try {
                    await auth.updateDisplayName(trimmedName);
                } catch (syncErr) {
                    console.error('Profile saved, but syncing auth metadata failed:', syncErr);
                }
            }
            
            show = false;
            dispatch('success');
        } catch (err: any) {
            console.error('Error saving profile:', err);
            const message = String(err?.message ?? '').toLowerCase();
            
            if (message.includes('profiles_bio_length')) {
                error = `Your bio must be between 1 and ${PROFILE_BIO_MAX} characters.`;
            } else if (message.includes('profiles_display_name_length')) {
                error = `Your display name must be between 1 and ${DISPLAY_NAME_MAX} characters.`;
            } else if (message.includes('column') && message.includes('bio')) {
                error = 'Profiles are not set up for bios yet. Please try again later.';
            } else if (err?.code === 'PGRST116') {
                error = 'Your profile could not be found, so nothing was saved.';
            } else {
                error = 'Failed to save your profile. Please check your connection and try again.';
            }
        } finally {
            saving = false;
        }
    }
    
    function handleClose() {
        if (!saving) {
            show = false;
            dispatch('close');
        }
    }
    
    function handleKeydown(event: KeyboardEvent) {
        if (event.key === 'Escape' && show && !saving) {
            handleClose();
        }
    }
</script>

<svelte:window on:keydown={handleKeydown} />

{#if show}
    <div class="modal-overlay" on:click={handleClose} on:keydown={handleKeydown} role="dialog" aria-modal="true" aria-labelledby="profile-modal-title" tabindex="-1">
        <!-- svelte-ignore a11y_click_events_have_key_events, a11y_no_noninteractive_element_interactions -->
        <div class="modal-content" on:click|stopPropagation role="document">
            <div class="modal-header">
                <h2 id="profile-modal-title">Edit Profile</h2>
                <button class="close-btn" aria-label="Close" on:click={handleClose} disabled={saving}>×</button>
            </div>
            
            {#if loadingProfile}
                <div class="state-message">
                    <div class="loading-spinner dark"></div>
                    <p>Loading your profile...</p>
                </div>
            {:else}
                <form on:submit|preventDefault={handleSubmit}>
                    <div class="form-group">
                        <label for="profile-display-name">Display Name *</label>
                        <input
                            id="profile-display-name"
                            type="text"
                            bind:value={displayName}
                            placeholder="How should other dreamers see you?"
                            maxlength={DISPLAY_NAME_MAX}
                            disabled={saving || loadFailed}
                            required
                        />
                        <div class="field-hint" class:invalid={displayName.length > 0 && !nameValid}>
                            {#if displayName.length > 0 && trimmedName.length < DISPLAY_NAME_MIN}
                                At least {DISPLAY_NAME_MIN} characters
                            {:else}
                                Shown next to your dreams and reviews. It doesn't have to be your real name.
                            {/if}
                        </div>
                    </div>
                    
                    <div class="form-group">
                        <label for="profile-bio">About Me <span class="optional-hint">(optional)</span></label>
                        <textarea
                            id="profile-bio"
                            bind:value={bio}
                            placeholder="Tell other dreamers a little about yourself..."
                            rows="5"
                            maxlength={PROFILE_BIO_MAX}
                            disabled={saving || loadFailed}
                        ></textarea>
                        <div class="char-count">{bio.length}/{PROFILE_BIO_MAX}</div>
                    </div>
                    
                    {#if error}
                        <div class="error-message">
                            {error}
                            {#if loadFailed}
                                <button type="button" class="retry-link" on:click={loadProfile}>Try again</button>
                            {/if}
                        </div>
                    {/if}
                    
                    <div class="modal-actions">
                        <button type="button" class="cancel-btn" on:click={handleClose} disabled={saving}>
                            Cancel
                        </button>
                        <button type="submit" class="submit-btn" disabled={!canSave}>
                            {#if saving}
                                <span class="loading-spinner"></span>
                                Saving...
                            {:else}
                                Save Changes
                            {/if}
                        </button>
                    </div>
                </form>
            {/if}
        </div>
    </div>
{/if}

<style>
    .modal-overlay {
        position: fixed;
        top: 0;
        left: 0;
        width: 100%;
        height: 100%;
        background: rgba(0, 0, 0, 0.5);
        display: flex;
        align-items: center;
        justify-content: center;
        z-index: 1000;
        padding: var(--spacing);
    }
    
    .modal-content {
        background: var(--bg-primary);
        border-radius: var(--rad);
        border: 1px solid var(--border-color);
        box-shadow: 0 8px 32px rgba(0, 0, 0, 0.2);
        width: 100%;
        max-width: 520px;
        max-height: 90vh;
        overflow-y: auto;
    }
    
    .modal-header {
        display: flex;
        justify-content: space-between;
        align-items: center;
        padding: calc(var(--spacing) * 2);
        border-bottom: 1px solid var(--border-color);
    }
    
    .modal-header h2 {
        margin: 0;
        font-size: var(--x-larger);
        font-weight: 600;
        background: linear-gradient(135deg, #667eea 0%, #764ba2 100%);
        -webkit-background-clip: text;
        -webkit-text-fill-color: transparent;
        background-clip: text;
    }
    
    .close-btn {
        background: none;
        border: none;
        font-size: var(--x-larger);
        color: var(--text-secondary);
        cursor: pointer;
        padding: 0;
        width: 32px;
        height: 32px;
        display: flex;
        align-items: center;
        justify-content: center;
        border-radius: 50%;
        transition: all 0.2s ease;
    }
    
    .close-btn:hover {
        background: var(--bg-secondary);
        color: var(--text-primary);
    }
    
    .close-btn:disabled {
        opacity: 0.5;
        cursor: not-allowed;
    }
    
    form {
        padding: calc(var(--spacing) * 2);
    }
    
    .form-group {
        margin-bottom: calc(var(--spacing) * 2);
    }
    
    label {
        display: block;
        margin-bottom: calc(var(--spacing) * 0.5);
        font-weight: 500;
        color: var(--text-primary);
        font-size: var(--normal);
    }
    
    .optional-hint {
        font-size: var(--smaller);
        color: var(--text-muted);
        font-weight: normal;
        font-style: italic;
    }
    
    input, textarea {
        width: 100%;
        padding: calc(var(--spacing) * 1.5);
        border: 1px solid var(--border-color);
        border-radius: var(--rad);
        background: var(--bg-secondary);
        color: var(--text-primary);
        font-size: var(--normal);
        font-family: inherit;
        transition: border-color 0.2s ease;
        box-sizing: border-box;
    }
    
    input:focus, textarea:focus {
        outline: none;
        border-color: #667eea;
        box-shadow: 0 0 0 2px rgba(102, 126, 234, 0.1);
    }
    
    input:disabled, textarea:disabled {
        opacity: 0.6;
        cursor: not-allowed;
    }
    
    textarea {
        resize: vertical;
        min-height: 100px;
    }
    
    .field-hint {
        font-size: var(--small);
        color: var(--text-secondary);
        margin-top: calc(var(--spacing) * 0.5);
    }
    
    .field-hint.invalid {
        color: #dc3545;
    }
    
    .char-count {
        text-align: right;
        font-size: var(--small);
        color: var(--text-secondary);
        margin-top: calc(var(--spacing) * 0.5);
    }
    
    .state-message {
        display: flex;
        flex-direction: column;
        align-items: center;
        padding: calc(var(--spacing) * 4);
        color: var(--text-secondary);
    }
    
    .state-message p {
        margin: var(--spacing) 0 0 0;
    }
    
    .error-message {
        background: #fee;
        border: 1px solid #fcc;
        color: #c33;
        padding: calc(var(--spacing) * 1.5);
        border-radius: var(--rad);
        margin-bottom: calc(var(--spacing) * 2);
        font-size: var(--normal);
    }
    
    .retry-link {
        background: none;
        border: none;
        color: #c33;
        text-decoration: underline;
        cursor: pointer;
        padding: 0;
        margin-left: calc(var(--spacing) / 2);
        font-size: inherit;
    }
    
    .modal-actions {
        display: flex;
        gap: var(--spacing);
        justify-content: flex-end;
        margin-top: calc(var(--spacing) * 2);
        padding-top: calc(var(--spacing) * 2);
        border-top: 1px solid var(--border-color);
    }
    
    .cancel-btn {
        background: var(--bg-secondary);
        border: 1px solid var(--border-color);
        color: var(--text-primary);
        padding: calc(var(--spacing) * 1.5) calc(var(--spacing) * 2);
        border-radius: var(--rad);
        cursor: pointer;
        font-size: var(--normal);
        font-weight: 500;
        transition: all 0.2s ease;
    }
    
    .cancel-btn:hover:not(:disabled) {
        background: var(--text-secondary);
        color: var(--bg-primary);
    }
    
    .cancel-btn:disabled {
        opacity: 0.5;
        cursor: not-allowed;
    }
    
    .submit-btn {
        background: linear-gradient(135deg, #667eea 0%, #764ba2 100%);
        border: none;
        color: white;
        padding: calc(var(--spacing) * 1.5) calc(var(--spacing) * 2);
        border-radius: var(--rad);
        cursor: pointer;
        font-size: var(--normal);
        font-weight: 600;
        transition: all 0.2s ease;
        display: flex;
        align-items: center;
        gap: calc(var(--spacing) * 0.5);
        box-shadow: 0 2px 8px rgba(102, 126, 234, 0.2);
    }
    
    .submit-btn:hover:not(:disabled) {
        transform: translateY(-2px);
        box-shadow: 0 4px 12px rgba(102, 126, 234, 0.3);
    }
    
    .submit-btn:disabled {
        opacity: 0.6;
        cursor: not-allowed;
        transform: none;
        box-shadow: 0 2px 8px rgba(102, 126, 234, 0.2);
    }
    
    .loading-spinner {
        width: 16px;
        height: 16px;
        border: 2px solid rgba(255, 255, 255, 0.3);
        border-top: 2px solid white;
        border-radius: 50%;
        animation: spin 1s linear infinite;
    }
    
    .loading-spinner.dark {
        width: 32px;
        height: 32px;
        border: 3px solid var(--border-color);
        border-top: 3px solid #667eea;
    }
    
    @keyframes spin {
        0% { transform: rotate(0deg); }
        100% { transform: rotate(360deg); }
    }
    
    @media (max-width: 768px) {
        .modal-overlay {
            padding: calc(var(--spacing) * 0.5);
        }
        
        .modal-content {
            max-height: 95vh;
            max-height: 95dvh;
        }
        
        .modal-header {
            padding: calc(var(--spacing) * 1.5);
        }
        
        form {
            padding: calc(var(--spacing) * 1.5);
        }
        
        .modal-actions {
            flex-direction: column-reverse;
        }
        
        .cancel-btn, .submit-btn {
            width: 100%;
            justify-content: center;
        }
    }
</style>

