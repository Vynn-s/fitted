-- M19 trips. Paste into Supabase → SQL Editor → Run, once, before installing the M19 build.
-- Safe to run more than once. Adds one new table; nothing existing changes.
-- Same rules as the other tables: each person sees only their own rows, and the newest change wins.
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

alter table trips enable row level security;
drop policy if exists "own rows" on trips;
create policy "own rows" on trips for all to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
create index if not exists trips_sync_idx on trips (user_id, synced_at);
drop trigger if exists sync_guard on trips;
create trigger sync_guard before insert or update on trips
  for each row execute function fitted_sync_guard();

notify pgrst, 'reload schema';
