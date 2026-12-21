# Changelog

## 3.17.1 (2026-12-21)

No change in the game.

- Installer: if the record of what is installed goes missing, the installer now recognises every one of my mods in the game file, so it can no longer save an already modded file as the original. It also knows the original file of the current VHOLUME version (Steam build 27527208).

## 3.17.0 (2026-12-19)

- Ghost files are read once and remembered, shared with GhostView, so the two mods no longer read the same ghost files separately. Imported ghosts are not looked at again after a restart.
- The map save no longer carries its own list of ghost files already looked at, so it is a little smaller.

## 3.16.0 (2026-12-19)

- Opening the menu on a map with many kept ghosts no longer stalls. Ghost files are imported one at a time in the background, and each file is only ever read once.
- Map saves are much smaller. Ghost runs keep their path in their ghost file instead of in the map save, and the save keeps up to 1500 runs. Completed runs and any run holding your PB, a gold, a reference or a best section are always kept, so sum of best, golds and PBs do not change. Lifetime attempt counts are not affected.
- Every attempt is now also kept in a longer rolling store (about 65,000 attempts) that only external tools read. Settings, History lines kept still sets the history shown in the menu.
- Route names containing | or ; no longer break the history lines.

## 3.15.0 (2026-12-17)

- The Leaderboards page now opens from the Mods button on the main menu instead of its own main menu entry. The Mods button appears when an installed mod has a menu page.
- Routebook can be switched off from the Mods page.

## 3.14.0 (2026-12-17)
- New setting, History lines kept (1000 to 3000, default 3000), so the run history file stops growing forever. Older saves still load.
- Each route now has its own id, so a route you create after deleting another can no longer show the deleted route's runs, PB or stats. Existing saves are upgraded the first time they load.
- Importing old runs can no longer hand out a run id that is already used, so PB tags, comparisons and ghost files stay with the right run.
- The time trial hint shows the keys you actually bound.
- Editing checkpoints in the middle of an attempt no longer records that attempt under the new layout.
- You can no longer bind one key to two actions, or to a key the open menu already uses.
- Leaderboards: a map card opens its map, and the small i opens its times. "Not ranked" cards say "finish" instead of overlapping text.
- Saved ghost files are deleted together with the run they belong to.
- While a GhostView watch is open, Routebook keeps its own time lines out of the way.

## 3.13.1 (2026-12-13)
- Fixed: opening Leaderboards without Steam signed in showed saved runs as new PBs and lost your places.

## 3.13.0 (2026-12-13)
Leaderboards.
- New on the main menu: your place and the time to the next bracket on every map, the full boards, and points standings.
- The split line can show your leaderboard place.
- Reads Steam's public leaderboard pages. Nothing is uploaded.
- Works on VHOLUME 1.0.1.359.

## 3.12.0 (2026-12-12)
Still a pre-release. A big readability update to the menu.
- The Runs list shows how far each run was off your PB with a coloured bar (gold on it, green close, orange a bit off, red further off), and when it was run (day/month). Every list has column headers and a colour key under it.
- The section table has bars for time gained and lost, a line for where the run lost and gained the most, and a chart of how far ahead or behind the run was after each section.
- The Stats page is a dashboard: true lifetime attempts, median finish, progress by day (scrolls back through the days), where the free time is (your PB sections against your best sections), how your finishes are spread, and a chart of every finished run.
- Routes moved onto the Map tab (next route, new route, delete, re-cut, checkpoint size), so there are four tabs plus the All layout. The path is coloured by section: green where you were faster, red where you lost time.
- Runs can be sorted (newest, fastest, only runs with a note) and you can type a short note on a run (N).
- New setting "Compare against": PB, sum of best, or sum of best of finished runs. The list, bars, path colours and Stats gaps all follow it. Default is the PB.
- Downloaded ghosts now load on workshop maps, including ghosts kept in GhostView, with their exact times.
- Works on VHOLUME 1.0.1.359.
## 3.11.0 (2026-12-12)
First public build, a pre-release.
- Nothing in Routebook changes your speed or position or can break leaderboards, so your runs stay.
- New setting "Run tracking": keep every run, finished runs only, or PB only. Resets are always counted.
- Every shortcut can be changed in the settings (menu, time trial, corner view, ghost window, trial checkpoints).
- The corner view (minimap or chase cam) and its zoom are kept between levels.
- Your PB, golds and sum of best no longer forget old runs: finished runs and the runs holding a PB or gold are kept past the 3000 run limit.
- Works on VHOLUME 1.0.1.359.