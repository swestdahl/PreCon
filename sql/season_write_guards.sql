-- Final production trigger definitions after migrations:
-- guard_against_cross_season_writes
-- allow_verified_archive_only_season_rollover
-- generalize_verified_season_rollover_guard
create or replace function public.prevent_cross_season_league_write()
returns trigger language plpgsql security invoker set search_path = ''
as $$
declare old_season text; new_season text;
begin
  if tg_op = 'UPDATE' and old.id = 'main' then
    old_season := nullif(old.data->>'seasonId','');
    new_season := nullif(new.data->>'seasonId','');
    if old_season is not null and new_season is distinct from old_season then
      if current_setting('app.allow_season_rollover', true) is distinct from 'yes' then
        raise exception 'Season boundary: reload before saving league data.' using errcode='23514';
      end if;
    end if;
  end if;
  return new;
end;
$$;
revoke all on function public.prevent_cross_season_league_write() from public, anon, authenticated;
drop trigger if exists league_state_season_boundary on public.league_state;
create trigger league_state_season_boundary before update on public.league_state
for each row execute function public.prevent_cross_season_league_write();

create or replace function public.protect_completed_matches_from_stale_sync()
returns trigger language plpgsql security invoker set search_path = ''
as $$
declare current_season text; target_season text;
begin
  current_season := coalesce(nullif(old.data->>'seasonId',''), '2026');
  target_season := nullif(new.data->>'seasonId','');

  if old.id='main'
     and current_setting('app.allow_season_rollover', true)='yes'
     and target_season is not null
     and target_season is distinct from current_season
     and jsonb_array_length(coalesce(new.data->'games','[]'::jsonb))=0
     and exists (
       select 1 from public.league_seasons a
       where a.season_id=current_season and a.status='closed'
         and a.state=old.data and a.state_md5=md5(old.data::text)
     )
     and exists (
       select 1 from public.league_seasons b
       where b.season_id=target_season and b.status='active'
     )
  then
    return new;
  end if;

  if old.id = 'main' and exists (
    select 1 from jsonb_array_elements(coalesce(old.data->'games','[]'::jsonb)) o
    where o->>'id' is not null and not exists (
      select 1 from jsonb_array_elements(coalesce(new.data->'games','[]'::jsonb)) n
      where n->>'id'=o->>'id'
    )
  ) then
    raise exception 'Match history protection: upload omits existing match IDs. Refresh from cloud before saving.'
      using errcode='P0001';
  end if;
  return new;
end;
$$;
revoke all on function public.protect_completed_matches_from_stale_sync() from public, anon, authenticated;
-- Existing protect_completed_matches_from_stale_sync trigger remains attached.
