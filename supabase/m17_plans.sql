-- M17 planned outfits. Paste into Supabase → SQL Editor → Run, once, before installing the M17 build.
-- Safe to run more than once. Adds one new table; nothing existing changes.
-- Same rules as the other tables: each person sees only their own rows, and the newest change wins.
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

alter table planned_days enable row level security;
drop policy if exists "own rows" on planned_days;
create policy "own rows" on planned_days for all to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
create index if not exists planned_days_sync_idx on planned_days (user_id, synced_at);
drop trigger if exists sync_guard on planned_days;
create trigger sync_guard before insert or update on planned_days
  for each row execute function fitted_sync_guard();

notify pgrst, 'reload schema';
