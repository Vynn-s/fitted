-- Fitted database setup. Paste into Supabase → SQL Editor → Run. Safe to run more than once.
-- Each user sees only their own rows and photos (row-level security).

create table if not exists items (
  id uuid primary key,
  user_id uuid not null default auth.uid() references auth.users on delete cascade,
  image_file text not null,
  category text not null,
  color_hex text not null,
  is_neutral boolean not null,
  styles text[] not null default '{}',
  warmth text not null,
  name text,
  brand text,
  price_paid double precision,
  notes text,
  wishlist boolean not null default false,
  link text,
  created_at timestamptz not null,
  updated_at timestamptz not null,
  deleted_at timestamptz,
  synced_at timestamptz not null default now()
);

create table if not exists outfits (
  id uuid primary key,
  user_id uuid not null default auth.uid() references auth.users on delete cascade,
  item_ids uuid[] not null,
  style text,
  render_file text,
  saved_at timestamptz not null,
  updated_at timestamptz not null,
  deleted_at timestamptz,
  synced_at timestamptz not null default now()
);

create table if not exists wear_logs (
  id uuid primary key,
  user_id uuid not null default auth.uid() references auth.users on delete cascade,
  item_ids uuid[] not null,
  worn_on timestamptz not null,
  updated_at timestamptz not null,
  deleted_at timestamptz,
  synced_at timestamptz not null default now()
);

create table if not exists custom_styles (
  id uuid primary key,
  user_id uuid not null default auth.uid() references auth.users on delete cascade,
  name text not null,
  updated_at timestamptz not null,
  deleted_at timestamptz,
  synced_at timestamptz not null default now()
);

create table if not exists inspirations (
  id uuid primary key,
  user_id uuid not null default auth.uid() references auth.users on delete cascade,
  image_file text not null,
  styles text[] not null default '{}',
  created_at timestamptz not null,
  updated_at timestamptz not null,
  deleted_at timestamptz,
  synced_at timestamptz not null default now()
);

create table if not exists planned_days (
  id uuid primary key,
  user_id uuid not null default auth.uid() references auth.users on delete cascade,
  day text not null,
  item_ids uuid[] not null,
  style text,
  updated_at timestamptz not null,
  deleted_at timestamptz,
  synced_at timestamptz not null default now()
);

create table if not exists trips (
  id uuid primary key,
  user_id uuid not null default auth.uid() references auth.users on delete cascade,
  name text not null,
  city text not null,
  start_day text not null,
  end_day text not null,
  style text not null,
  updated_at timestamptz not null,
  deleted_at timestamptz,
  synced_at timestamptz not null default now()
);

-- Newest change wins. An older write keeps the newer row but re-stamps it,
-- so the device that sent the older write pulls the newer row on its next sync.
-- synced_at is the server's clock, so the pull cursor never depends on a phone's clock.
create or replace function fitted_sync_guard() returns trigger language plpgsql as $$
begin
  if tg_op = 'UPDATE' and old.updated_at > new.updated_at then
    old.synced_at := clock_timestamp();
    return old;
  end if;
  new.synced_at := clock_timestamp();
  return new;
end $$;

do $$
declare t text;
begin
  foreach t in array array['items', 'outfits', 'wear_logs', 'custom_styles', 'inspirations', 'planned_days', 'trips'] loop
    execute format('alter table %I enable row level security', t);
    execute format('drop policy if exists "own rows" on %I', t);
    execute format('create policy "own rows" on %I for all to authenticated
                    using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id)', t);
    execute format('create index if not exists %I on %I (user_id, synced_at)', t || '_sync_idx', t);
    execute format('drop trigger if exists sync_guard on %I', t);
    execute format('create trigger sync_guard before insert or update on %I
                    for each row execute function fitted_sync_guard()', t);
  end loop;
end $$;

-- Photos: private bucket, one folder per user named after their user id.
insert into storage.buckets (id, name, public) values ('images', 'images', false)
on conflict (id) do nothing;

drop policy if exists "fitted own images" on storage.objects;
create policy "fitted own images" on storage.objects for all to authenticated
  using (bucket_id = 'images' and (storage.foldername(name))[1] = (select auth.uid())::text)
  with check (bucket_id = 'images' and (storage.foldername(name))[1] = (select auth.uid())::text);
