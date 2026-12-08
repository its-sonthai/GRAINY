-- ============================================================================
-- GRAINY — Supabase PostgreSQL Schema & Row-Level Security (Migration 001)
-- Photos remain private on-device; only user profile metadata, custom recipes,
-- and public editorial/Explore catalogs are stored in Supabase.
-- ============================================================================

create extension if not exists "pgcrypto";

-- 1. User Profiles (1:1 with auth.users via Sign in with Apple)
create table if not exists public.profiles (
    id uuid primary key references auth.users (id) on delete cascade,
    display_name text,
    email text,
    created_at timestamptz not null default now(),
    updated_at timestamptz not null default now()
);

alter table public.profiles enable row level security;

create policy "Users can view own profile"
    on public.profiles for select
    using (auth.uid() = id);

create policy "Users can insert own profile"
    on public.profiles for insert
    with check (auth.uid() = id);

create policy "Users can update own profile"
    on public.profiles for update
    using (auth.uid() = id)
    with check (auth.uid() = id);

-- 2. Synced Camera Lab Custom Recipes (strict per-user isolation)
create table if not exists public.custom_recipes (
    id uuid primary key,
    user_id uuid not null references auth.users (id) on delete cascade,
    name text not null check (char_length(trim(name)) > 0 and char_length(name) <= 80),
    base_camera_id text not null,
    is_favorite boolean not null default false,
    exposure real not null,
    contrast real not null,
    saturation real not null,
    temperature real not null,
    tint real not null,
    fade real not null,
    grain real not null,
    bloom real not null,
    halation real not null,
    vignette real not null,
    sharpness real not null,
    created_at timestamptz not null default now(),
    updated_at timestamptz not null default now()
);

create index if not exists idx_custom_recipes_user_updated
    on public.custom_recipes (user_id, updated_at desc);

alter table public.custom_recipes enable row level security;

create policy "Users can view own custom recipes"
    on public.custom_recipes for select
    using (auth.uid() = user_id);

create policy "Users can insert own custom recipes"
    on public.custom_recipes for insert
    with check (auth.uid() = user_id);

create policy "Users can update own custom recipes"
    on public.custom_recipes for update
    using (auth.uid() = user_id)
    with check (auth.uid() = user_id);

create policy "Users can delete own custom recipes"
    on public.custom_recipes for delete
    using (auth.uid() = user_id);

-- 3. Editorial Magazine Stories (public read-only for published issues)
create table if not exists public.editorial_stories (
    id text primary key,
    kicker text not null,
    title text not null,
    subtitle text not null,
    body_summary text not null,
    featured_camera_id text not null,
    season_tag text not null,
    read_minutes integer not null default 3,
    accent_hex text not null default '#C27A33',
    sort_order integer not null default 0,
    is_published boolean not null default true,
    published_at timestamptz not null default now()
);

alter table public.editorial_stories enable row level security;

create policy "Published editorial stories are readable by everyone"
    on public.editorial_stories for select
    using (is_published = true);

-- 4. Curated Seasonal Film Recipes (Explore discovery)
create table if not exists public.curated_recipes (
    id text primary key,
    title text not null,
    subtitle text not null,
    season_tag text not null,
    base_camera_id text not null,
    exposure real not null,
    contrast real not null,
    saturation real not null,
    temperature real not null,
    tint real not null,
    fade real not null,
    grain real not null,
    bloom real not null,
    halation real not null,
    vignette real not null,
    sharpness real not null,
    sort_order integer not null default 0,
    is_published boolean not null default true
);

alter table public.curated_recipes enable row level security;

create policy "Published curated recipes are readable by everyone"
    on public.curated_recipes for select
    using (is_published = true);

-- 5. Camera Release Announcements (New Camera Releases in Explore)
create table if not exists public.camera_releases (
    id text primary key,
    camera_id text not null,
    title text not null,
    subtitle text not null,
    category text not null,
    badge_label text not null,
    release_notes text not null,
    sort_order integer not null default 0,
    is_published boolean not null default true,
    released_at timestamptz not null default now()
);

alter table public.camera_releases enable row level security;

create policy "Published camera releases are readable by everyone"
    on public.camera_releases for select
    using (is_published = true);
