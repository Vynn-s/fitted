-- M7 wishlist. Paste into Supabase → SQL Editor → Run, once, before installing the M7 build.
-- Safe to run more than once. Existing clothes get wishlist = false, so they stay in the closet.
-- Older builds of the app keep syncing fine after this: they just don't send the new columns.
alter table items add column if not exists wishlist boolean not null default false;
alter table items add column if not exists link text;

-- Tell the database API about the new columns right away.
notify pgrst, 'reload schema';
