-- SonarCast community backend (Supabase / Postgres)
-- Run in the Supabase SQL editor. Then:
--   1. Authentication → Providers: enable "Anonymous sign-ins".
--   2. Storage: create a PUBLIC bucket named "catch-photos" (policies below).

create extension if not exists "pgcrypto";

create table if not exists public.catches (
  id           uuid primary key default gen_random_uuid(),
  author_id    uuid not null references auth.users(id) on delete cascade,
  author_name  text not null default '',
  photo_url    text,
  species_id   text,
  species_name text,
  weight_kg    numeric,
  length_cm    numeric,
  bait         text,
  tackle       text,
  caption      text check (char_length(caption) <= 500),
  spot_name    text,                    -- name only: exact coordinates are never stored
  conditions   jsonb not null default '{}'::jsonb,
  hidden       boolean not null default false,   -- set by moderators
  created_at   timestamptz not null default now()
);

create table if not exists public.likes (
  catch_id   uuid not null references public.catches(id) on delete cascade,
  user_id    uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (catch_id, user_id)
);

create table if not exists public.topics (
  id          uuid primary key default gen_random_uuid(),
  author_id   uuid not null references auth.users(id) on delete cascade,
  author_name text not null default '',
  title       text not null check (char_length(title) between 1 and 120),
  body        text not null default '' check (char_length(body) <= 2000),
  hidden      boolean not null default false,
  created_at  timestamptz not null default now()
);

-- Comments on catches and replies to topics share one table.
create table if not exists public.comments (
  id          uuid primary key default gen_random_uuid(),
  parent_id   uuid not null,
  author_id   uuid not null references auth.users(id) on delete cascade,
  author_name text not null default '',
  body        text not null check (char_length(body) between 1 and 1000),
  hidden      boolean not null default false,
  created_at  timestamptz not null default now()
);
create index if not exists comments_parent_idx on public.comments(parent_id, created_at);

create table if not exists public.reports (
  id          uuid primary key default gen_random_uuid(),
  reporter_id uuid not null references auth.users(id) on delete cascade,
  target_id   uuid not null,
  kind        text not null check (kind in ('catch','topic','comment')),
  reason      text,
  created_at  timestamptz not null default now()
);

-- Feed views with counters
create or replace view public.catches_feed with (security_invoker = on) as
select c.*,
  (select count(*) from public.likes l where l.catch_id = c.id)::int     as like_count,
  (select count(*) from public.comments m where m.parent_id = c.id and not m.hidden)::int as comment_count,
  exists(select 1 from public.likes l where l.catch_id = c.id and l.user_id = auth.uid()) as liked_by_me
from public.catches c
where not c.hidden;

create or replace view public.topics_feed with (security_invoker = on) as
select t.*,
  (select count(*) from public.comments m where m.parent_id = t.id and not m.hidden)::int as reply_count
from public.topics t
where not t.hidden;

-- Row level security
alter table public.catches  enable row level security;
alter table public.likes    enable row level security;
alter table public.topics   enable row level security;
alter table public.comments enable row level security;
alter table public.reports  enable row level security;

create policy "read catches"   on public.catches  for select using (auth.role() = 'authenticated' and not hidden);
create policy "insert own catch" on public.catches for insert with check (auth.uid() = author_id);
create policy "delete own catch" on public.catches for delete using (auth.uid() = author_id);

create policy "read likes"     on public.likes for select using (auth.role() = 'authenticated');
create policy "like as self"   on public.likes for insert with check (auth.uid() = user_id);
create policy "unlike as self" on public.likes for delete using (auth.uid() = user_id);

create policy "read topics"    on public.topics for select using (auth.role() = 'authenticated' and not hidden);
create policy "insert own topic" on public.topics for insert with check (auth.uid() = author_id);
create policy "delete own topic" on public.topics for delete using (auth.uid() = author_id);

create policy "read comments"  on public.comments for select using (auth.role() = 'authenticated' and not hidden);
create policy "insert own comment" on public.comments for insert with check (auth.uid() = author_id);
create policy "delete own comment" on public.comments for delete using (auth.uid() = author_id);

create policy "file report"    on public.reports for insert with check (auth.uid() = reporter_id);

-- Storage: users upload into a folder named after their user id
create policy "upload own photos" on storage.objects for insert to authenticated
  with check (bucket_id = 'catch-photos' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "delete own photos" on storage.objects for delete to authenticated
  using (bucket_id = 'catch-photos' and (storage.foldername(name))[1] = auth.uid()::text);

-- ---------------------------------------------------------------
-- Spot atlas: country databases built from OpenStreetMap (ODbL).
-- Read-only for the app; filled by supabase/seed_atlas_*.sql.
-- ---------------------------------------------------------------
create table if not exists public.atlas_spots (
  id text primary key,
  country text not null,            -- ISO 3166-1 alpha-2, e.g. 'MA'
  name text not null,
  name_ar text,
  name_en text,
  region text,
  lat double precision not null,
  lon double precision not null,
  env text not null,                -- WaterEnvironment name
  terrain text not null,            -- TerrainType name
  species text[] not null default '{}',
  updated_at timestamptz not null default now()
);
create index if not exists atlas_spots_country_idx on public.atlas_spots (country);
create index if not exists atlas_spots_latlon_idx on public.atlas_spots (lat, lon);
alter table public.atlas_spots enable row level security;
drop policy if exists "atlas readable by everyone" on public.atlas_spots;
create policy "atlas readable by everyone" on public.atlas_spots for select using (true);

-- Bounding-box query used by the app (map area → spots), capped for speed.
create or replace function public.atlas_in_box(s double precision, w double precision, n double precision, e double precision, max_rows int default 600)
returns setof public.atlas_spots language sql stable as $$
  select * from public.atlas_spots
  where lat between s and n and lon between w and e
  order by md5(id)  -- spatially even sample when the box holds more than max_rows
  limit least(max_rows, 1500);
$$;
grant execute on function public.atlas_in_box to anon, authenticated;

-- ---------------------------------------------------------------
-- Account deletion (App Store 5.1.1(v) / Google Play account deletion policy).
-- Deleting the auth user cascades to catches, likes, topics, comments, reports.
-- The app removes the user's photos from storage before calling this.
-- ---------------------------------------------------------------
create or replace function public.delete_my_account()
returns void language plpgsql security definer set search_path = public, auth as $$
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  delete from auth.users where id = auth.uid();
end;
$$;
revoke all on function public.delete_my_account() from public, anon;
grant execute on function public.delete_my_account() to authenticated;

-- Users may remove their own photos.
drop policy if exists "delete own photos" on storage.objects;
create policy "delete own photos" on storage.objects for delete to authenticated
  using (bucket_id = 'catch-photos' and (storage.foldername(name))[1] = auth.uid()::text);
