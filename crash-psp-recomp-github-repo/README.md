# Crash PSP Recomp Launcher

> Unofficial fan project. Contains **no game data, keys or Activision artwork**. Not affiliated with Activision. Crash Bandicoot is a trademark of Activision Publishing, Inc.


A Windows front end for [psprecomp](https://github.com/sp00nznet/psprecomp) covering
**Crash of the Titans** and **Crash: Mind over Mutant** (PSP).

## Honest status
- psprecomp is **alpha**. Its README says retail games recompile and run but do not yet render in general.
- psprecomp **cannot decrypt retail PSP executables yet** (roadmap phase 2b). You must supply a decrypted module.
- Nobody has brought these two games up on it. Treat stage 5/Play as experimental; expect to debug (see psprecomp docs/BRINGUP.md).
- `host/host_main.c` compiles and links against the toolkit (checked on Linux with a stub), but has never run a real Crash game.
- The launcher UI (launcher.ps1) was written without a Windows machine to test on. If a button misbehaves, the log pane shows the command that was run.

## Prerequisites (Windows)
Nothing to install. Stage 1 downloads portable CMake, Ninja and a MinGW/clang compiler (about 300 MB, once, into `tools\`) plus the psprecomp source. You only need an internet connection.

## Use
1. Double-click `Launch.bat`. Pick your games folder in the launcher (it defaults to your Documents folder). Disc images are matched by "titan" / "mutant" in the file or folder name. Use plain `.iso` (decompress .cso first).
2. The launcher also looks in your PPSSPP dump folder (`Documents\PPSSPP\PSP\SYSTEM\DUMP` by default) for files whose name contains the game's disc ID (run "2 Inspect" first). If it doesn't find yours, use the **Import EBOOT** buttons and pick the file.
   **Dump the decrypted EBOOT** for each game from PPSSPP (right-click game, Dev tools, Dump decrypted EBOOT.BIN) and save it as
   `work\titans\module.elf` and `work\mutant\module.elf`.
3. Click per game: 1 Toolkit, 2 Inspect, 3 Extract data, 4 Emit C, 5 Build, Play.

## Files
- `work\<game>\umd` extracted disc data (stands in for the UMD)
- `work\<game>\host\gen` generated C
- `work\<game>\build\game.exe` the native build

Only use discs you own. Nothing here distributes game data or keys.

## Discord Rich Presence
In the launcher click **Discord setup...** and follow the five steps (create a free application at
discord.com/developers, paste its Application ID, upload an art asset named `crash`, press **Test presence**).
Keep the Discord *desktop* app running. With "Discord Rich Presence" ticked, the launcher shows
"Playing <game>" with an elapsed timer while the game runs and clears it when you quit.

## Credits and license
Launcher and host code: MIT (see LICENSE). Built on [psprecomp](https://github.com/sp00nznet/psprecomp) by sp00nznet (MIT); `host/window_fx.c` is derived from its `src/window.c`. Portable tools are downloaded at first run from the official CMake, Ninja and llvm-mingw releases.
