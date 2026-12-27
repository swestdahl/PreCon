-- Applied to the live Supabase project as migration:
-- stage_2026_archive_and_2027_season
-- Included here for reproducibility; do not rerun blindly on a new project.
create table if not exists public.league_seasons (
  season_id text primary key,
  label text not null,
  starts_on date not null,
  ends_on date not null,
  status text not null check (status in ('planned','staging','active','closed')),
  state jsonb,
  game_count integer check (game_count is null or game_count >= 0),
  state_md5 text,
  archived_at timestamptz,
  created_at timestamptz not null default now(),
  constraint league_seasons_dates check (ends_on >= starts_on),
  constraint closed_season_has_archive check (status <> 'closed' or (state is not null and archived_at is not null and state_md5 is not null))
);
alter table public.league_seasons enable row level security;
revoke all on public.league_seasons from anon, authenticated;
grant select on public.league_seasons to anon, authenticated;
create policy "closed league seasons are readable" on public.league_seasons
  for select to anon, authenticated using (status = 'closed');
-- One-time stage from authoritative live state, NOT a final archive:
insert into public.league_seasons(season_id,label,starts_on,ends_on,status,state,game_count,state_md5)
select '2026','2026 Recorded Season',date '2026-09-12',date '2026-12-26','staging',
       data,jsonb_array_length(data->'games'),md5(data::text)
from public.league_state where id='main'
on conflict (season_id) do nothing;
insert into public.league_seasons(season_id,label,starts_on,ends_on,status)
values ('2027-S1','2027 Season 1',date '2027-01-02',date '2027-06-30','planned')
on conflict (season_id) do nothing;
