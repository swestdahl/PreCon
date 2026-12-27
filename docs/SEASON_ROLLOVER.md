# Season rollover (2026 → 2027 Season 1)

## Cutover executed — 2026 Season → 2027 Season 1

**Status:** Complete in production. PR #2 was merged and GitHub Pages deployment succeeded. The guarded transaction was executed once after deployment.

- `2026`: **closed**, 54 archived matches, 202 player appearances, 31 roster members; MD5 verified. Archived standings reproduce Matt 83, Steven 82, Lou/Dillion/Trent 54.
- `2027-S1`: **active**, 0 matches, 0 lobbies, 31 roster members retained. Scheduled play period begins Saturday, January 2, 2027.
- Anonymous read access to the closed archive was tested. A simulated stale 2026 write was **rejected**, while a simulated 2027 match write succeeded; both tests were rolled back, leaving 0 actual new games.
- Re-running the same cutover was verified idempotent: there is still exactly one rollover snapshot and one active season.
- **Manual browser smoke check remaining:** open the deployed page on a fresh and previously used browser, confirm `2027 Season 1 · Jan–Jun`, archived 2026 standings, and roster. Do not create a real match merely for testing.

The original one-time SQL below is retained for reproducibility **and should not be executed again for the next season**.


Issue: https://github.com/swestdahl/PreCon/issues/1

## State and schedule
- **2026:** recorded September 12–December 26; 54 games at staging (may be refreshed at cutover).
- **2027-S1:** January 2 through June 30, 2027; next six-month boundary July 1.
- The active browser app continues using `public.league_state(id='main')` for now. Archived state is frozen in `public.league_seasons`, alongside readable metadata.
- The SQL schema `stage_2026_archive_and_2027_season` and trigger `guard_against_cross_season_writes` were applied to production as reversible, **non-destructive preparation**.
- `league_seasons` has RLS enabled: anonymous/authenticated can **read closed seasons only**; they cannot insert/update/delete archives. The public app's older permissive `league_state` policies remain unchanged; this is a pre-existing security limitation.
- `league_state` trigger blocks any attempt to change an already-set `seasonId`, unless the trusted SQL transaction explicitly sets `app.allow_season_rollover=yes`.
- The client checks season IDs before attempting to upload a local snapshot, as a second defense.

## Transition checklist
1. Confirm all 2026 matches are entered; compare final standings to Matt 83, Steven 82 and the three players at 54.
2. Deploy and test this PR **before** any cutover. Check browser caches on a clean and stale device.
3. Check the staging 2026 archive and live state match; if the late entries changed it, the cutover SQL **refreshes the archive in the same transaction**.
4. Run [the one-time cutover SQL](../sql/cutover_2027_s1.sql) from a trusted administrative SQL connection. Never expose the SQL operation as a client-side RPC.
5. Confirm `2026` status closed, `2027-S1` status active, 2026 archive hash valid, 2027 active record empty with roster intact.
6. Reload two browsers; confirm the season header changes to `2027 Season 1 · Jan–Jun`, archived results appear under Season Archive, and old-device uploads are refused.
7. Enter a test 2027 game only after cutover; ensure it affects 2027 standings and does not alter the closed 2026 record.

## Recovery
- Pre-cutover 2026 match records remain in the staging `league_seasons` row, and in the existing append-only `league_snapshots` history.
- The cutover transaction is atomic: a failure rolls the archive close and active reset back together.
- Do not invoke the old `clearData` reset: the feature branch replaces it with a non-destructive informational control.
- For July 2027, generalize the SQL to archive `2027-S1` and begin `2027-S2`; don't reuse the January 2027 file.

## Security note
As of this work, the published app still writes complete JSON snapshots from a browser using a publishable key. Season checks prevent **accidental cross-season restores** but are not a substitute for proper per-user authentication/authorization. A future improvement is to move match mutation to authenticated, revision-checked server operations.
