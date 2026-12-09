-- M9 inspiration folder. Paste into Supabase → SQL Editor → Run, once, before installing the M9 build.
-- Safe to run more than once. Adds one new table; nothing existing changes.
-- Same rules as the other tables: each person sees only their own rows, and the newest change wins.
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

alter table inspirations enable row level security;
drop policy if exists "own rows" on inspirations;
create policy "own rows" on inspirations for all to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
create index if not exists inspirations_sync_idx on inspirations (user_id, synced_at);
drop trigger if exists sync_guard on inspirations;
create trigger sync_guard before insert or update on inspirations
  for each row execute function fitted_sync_guard();

-- Photos go in your existing private folder in the "images" bucket, so storage needs no change.
notify pgrst, 'reload schema';
