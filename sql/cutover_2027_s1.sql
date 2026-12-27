-- READ BEFORE RUNNING: one-time PRODUCTION cutover, after the season-aware app is deployed.
-- Run in the Supabase SQL editor / trusted database connection, never from the browser.
-- The 2026 archive is refreshed from the locked live record immediately before switching.
begin;
set local app.allow_season_rollover = 'yes';

do $rollover$
declare
  previous_state jsonb;
  match_total integer;
  new_state jsonb;
  utc_now text := to_char(clock_timestamp() at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"');
begin
  select data into previous_state
    from public.league_state where id='main' for update;
  if previous_state is null then
    raise exception 'No current league_state.main row';
  end if;
  if previous_state->>'seasonId' = '2027-S1' then
    raise notice 'Season rollover already completed; no changes made';
    return;
  end if;
  if coalesce(previous_state->>'seasonId','2026') <> '2026' then
    raise exception 'Unexpected active season: %', previous_state->>'seasonId';
  end if;
  if not exists (select 1 from public.league_seasons where season_id='2026' and status='staging') then
    raise exception '2026 staging archive missing or already closed';
  end if;
  if not exists (select 1 from public.league_seasons where season_id='2027-S1' and status='planned') then
    raise exception '2027-S1 plan missing or already activated';
  end if;
  match_total := jsonb_array_length(coalesce(previous_state->'games','[]'::jsonb));
  if match_total < 54 then
    raise exception 'Refusing cutover: only % live games, expected at least 54', match_total;
  end if;

  update public.league_seasons
  set status='closed', state=previous_state, game_count=match_total,
      state_md5=md5(previous_state::text), archived_at=now()
  where season_id='2026' and status='staging';

  update public.league_seasons
  set status='active'
  where season_id='2027-S1' and status='planned';

  new_state := jsonb_build_object(
    'seasonId', '2027-S1',
    'games', '[]'::jsonb,
    'players', '{}'::jsonb,
    'roster', coalesce(previous_state->'roster','[]'::jsonb),
    'lobbies', '[]'::jsonb,
    'updatedAt', utc_now
  );

  update public.league_state
  set data=new_state, updated_at=now()
  where id='main';

  insert into public.league_snapshots(client_id,data,updated_at)
  values ('season-rollover-2027-S1',new_state,now());
end;
$rollover$;
commit;

-- Verify after commit:
select season_id,status,game_count,(state_md5=md5(state::text)) hash_verified
from public.league_seasons order by season_id;
select data->>'seasonId' active_season,
       jsonb_array_length(data->'games') active_games,
       jsonb_array_length(data->'roster') retained_roster
from public.league_state where id='main';
