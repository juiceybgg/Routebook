Routebook for VHOLUME (pre-release)

Routes, checkpoints, splits and run history. It has nothing that changes your speed or position or can break leaderboards, so your runs stay.
This is a pre-release. It is the version I use myself, shared early. It is not an official release yet.

Install
  Close VHOLUME, then run INSTALL.cmd. It builds the mod with the game's own script compiler and starts the game when
  it is done. RESTORE.cmd takes it out again. After a game update run UPDATE.cmd.
  DELETE-DATA.cmd removes the runs and settings Routebook saved.
  If anything goes wrong: Steam > right-click VHOLUME > Properties > Installed Files > Verify integrity of game files
  puts the normal game back (your saves stay).

Leaderboards
  LEADERBOARDS on the main menu. It reads Steam's public leaderboard pages; nothing is uploaded.

Using it
  F6 opens the menu (runs, map, routes, stats, settings). The menu pauses the game and its timer and shows the cursor:
  click tabs, rows and buttons, scroll with the wheel. F6 again (or CLOSE) resumes.
  During play only the menu key, the time trial key and the corner view key do anything. Every key can be changed in
  Settings (rows starting with "Key").

  The live line under the game timer shows the split against your PB, plus PB, SoB, SoB runs and BPT.
    PB        your fastest completed run
    SoB       sum of best sections from any attempt, restarted ones included (updates live)
    SoB runs  sum of best sections from completed runs only
    BPT       best possible time from where you are now

Checkpoints
  The first completed run on a map is cut into 10 sections automatically and becomes the reference.
  Adding, moving and removing checkpoints happens on the MAP page.
  A checkpoint counts when your path enters its radius between two frames, so speed can't skip it, and the time is
  taken at the exact moment you enter it. Checkpoints count in order. A missed one shows red; the run still counts.
  Changing checkpoints starts a new layout: runs on the old layout no longer count for it.

Corner view
  A minimap in the corner, or a chase camera (Shift + the corner view key cycles minimap, chase cam, chase cam without
  clipping, off). Up / Down zoom, Left / Right spin the chase cam. The choice and the zoom are kept between levels.

Time trial (F7 by default)
  Stands Routebook down: no attempts, checkpoints, minimap or saving. Open the menu, set checkpoint 1 where you stand,
  walk to the end and set checkpoint 2. Touching 1 starts a timer, touching 2 stops it, touching 1 again restarts it.
  Nothing from the trial is stored. F7 again brings Routebook back exactly as it was.

Runs, compare and ghosts
  RUNS page: C marks a run for comparison; every other run then shows its sections against it. P (or the Replay button)
  runs both through a section together on the MAP page. Completed runs keep a ghost in Saved\RoutebookGhosts\<map>\
  (never in the game's own Ghosts folder) and two can be watched together from the compare window.

Settings worth knowing
  Run tracking: every run, finished runs only, or PB only (resets are always counted).
  Keep failed paths, Look, Layout, Colour, minimap, checkpoint radius, and a switch for each item on the Split HUD.

Data
  %LOCALAPPDATA%\VHOLUME\Saved\SaveGames\VhRoutesV4_<map>.sav (runs and routes per map), VhRouteSettingsV4.sav,
  VhRouteHistoryV4.sav. What changed in each version: CHANGELOG on the GitHub page.