# Routebook

Routes, checkpoints, splits and run history for VHOLUME.

[Download 3.13.0](https://github.com/juiceybgg/Routebook/releases/download/v3.13.0/Routebook-3.13.0.zip)

For VHOLUME Steam build <!-- build -->27325765<!-- /build -->, Windows. [Older versions](https://github.com/juiceybgg/Routebook/releases)

This is a pre-release, not an official release yet. It is the version I use myself, shared early so it can sit in the Mod Loader, so things can change or break. If something breaks, open an issue and say what you did. What changed in each version: [CHANGELOG](CHANGELOG.md). Known issues: [issues](https://github.com/juiceybgg/Routebook/issues).

## What it does

- Leaderboards. A page on the main menu with your place and the time to the next bracket on every map, the full boards and points standings.
- Routes and checkpoints. The first completed run on a map is cut into 10 sections and becomes the reference. Add, move and remove checkpoints on the MAP page.
- Splits on screen. A line under the game timer shows the split against your PB, plus PB, sum of best, sum of best from finished runs, and best possible time. Each item has its own switch.
- Run history. Every attempt, finished or restarted, with sections, golds and totals. Choose in the settings whether to keep every run, finished runs only, or PB only.
- Stats. A dashboard with your true attempt count, median finish, progress by day, where the free time is (your PB sections against your best ones), how your finishes are spread and a chart of every finish. Runs show their gap to the PB (or the sum of best, your choice) in colour.
- Compare and replay. Mark a run, see every other run against it section by section, replay two runs through a section together, or watch the two ghosts side by side.
- Corner view. A minimap or a chase camera in the corner; zoom and choice are kept between levels.
- Time trial. Two temporary gates and a timer, with Routebook stood down and nothing stored.
- All its keys can be changed in the settings.

Routebook has nothing that changes your speed or position or can break leaderboards, so your runs stay.

## Install

Want this together with my other mods? Use the [VHOLUME Mod Loader](https://github.com/juiceybgg/VHOLUME-Mod-Loader): it installs, updates and removes them for you.

1. Unzip it somewhere like your Desktop (not the game folder).
2. Close VHOLUME and run `INSTALL.cmd`.
3. The game starts when it's done. Press F6 in a level.

Python is used for one install step. If your PC does not have it, the installer asks before downloading a portable copy.

To uninstall, run `RESTORE.cmd`. Your runs and settings stay; `DELETE-DATA.cmd` removes them too.

If anything goes wrong, you can always get the normal game back with Steam: right-click VHOLUME > Properties > Installed Files > Verify integrity of game files. Your saves are not touched.

## How it works

Routebook is internal: it runs inside the game as a script, the same way the game's own features do. There's no injector, DLL or program running next to the game. The installer puts the script files in the game's `Script` folder, lets the game compile them once, adds the result to the game's compiled script file, then removes its files again. A copy of the original file is kept so `RESTORE.cmd` can put it back exactly.

The leaderboard features download Steam's public leaderboard pages for VHOLUME. Nothing is uploaded.

## Game updated?

Run `UPDATE.cmd`. If that doesn't fix it, check [releases](https://github.com/juiceybgg/Routebook/releases) for a new version.

<details>
<summary>No new version yet? Go back to the matching game version</summary>

1. Press Win+R, enter `steam://open/console`.
2. Run the command for your Routebook version from the table and wait for *Depot download complete*. The download lands in `steamapps\content\app_4131730\depot_4131731` inside your Steam folder.
3. Copy the downloaded files over your VHOLUME folder, then run `INSTALL.cmd`.

Steam can update the game again later. Verify integrity of game files gets you back to the latest version.

<!-- versions -->
| Routebook | VHOLUME Steam build | Game updated | Steam console command for that game version |
|---|---|---|---|
| [3.12.0](https://github.com/juiceybgg/Routebook/releases/tag/v3.12.0) | 27325765 | 2026-12-11 | `download_depot 4131730 4131731 5022810199269099972` |
| [3.11.0](https://github.com/juiceybgg/Routebook/releases/tag/v3.11.0) | 27325765 | 2026-12-11 | `download_depot 4131730 4131731 5022810199269099972` |

<!-- /versions -->

</details>

## Notes

Unofficial, not affiliated with the VHOLUME devs.

## Screenshots

Click one to see it full size.

<table>
<tr><td align="center"><a href="media/runs.webp"><img src="media/runs.webp" width="280" alt="Runs: every attempt with its gap to your PB"></a><br><sub>Runs: every attempt with its gap to your PB</sub></td><td align="center"><a href="media/map.webp"><img src="media/map.webp" width="280" alt="Map: your route and checkpoints"></a><br><sub>Map: your route and checkpoints</sub></td><td align="center"><a href="media/stats.webp"><img src="media/stats.webp" width="280" alt="Stats: progress by day, where the free time is"></a><br><sub>Stats: progress by day, where the free time is</sub></td></tr>
<tr><td align="center"><a href="media/settings.webp"><img src="media/settings.webp" width="280" alt="Settings and keys"></a><br><sub>Settings and keys</sub></td><td align="center"><a href="media/all.webp"><img src="media/all.webp" width="280" alt="All: everything on one page"></a><br><sub>All: everything on one page</sub></td><td align="center"><a href="media/compare.webp"><img src="media/compare.webp" width="280" alt="Compare two runs section by section"></a><br><sub>Compare two runs section by section</sub></td></tr>
<tr><td align="center"><a href="media/time-trial.webp"><img src="media/time-trial.webp" width="280" alt="Time trial"></a><br><sub>Time trial</sub></td><td align="center"><a href="media/in-game.webp"><img src="media/in-game.webp" width="280" alt="In game: split line and minimap"></a><br><sub>In game: split line and minimap</sub></td><td align="center"><a href="media/corner-view.png"><img src="media/corner-view.png" width="280" alt="Corner view"></a><br><sub>Corner view</sub></td></tr>
</table>
