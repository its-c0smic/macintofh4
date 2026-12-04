<p align="center"><img src="docs/assets/hero.jpg" alt="Forza Horizon 4"></p>

# MacintoFH4

A macOS launcher and Wine patch set for **Forza Horizon 4** on Apple Silicon. It finds the Wine
engine your bottle uses, checks your Steam library, installs the two patched DLLs into the engine
and bottle, keeps backups, and starts the game. There is no terminal work.

Built on an Apple M4 running macOS 27.2.1. The patches target the CrossOver 26.3 engine with
GPTK 4 (D3DMetal).

## What it does

- Finds a CrossOver 26.3 engine, or any Wine engine installed under an application's `engines`
  folder, then picks the engine recorded by the selected bottle.
- Finds bottles that contain Steam and Forza Horizon 4, including libraries on external drives.
- Installs `kernelbase.dll` and `d3d12.dll` into the engine and the bottle, with SHA-256 checks,
  a per-bottle lock, and `*.bak_macintofh4` backups.
- Writes the environment variables the shim needs and removes them again on restore.
- Confirms Steam ownership through Steam OpenID, then runs `steam.exe -applaunch 1293830`.
- Keeps you signed in to Steam: the launcher asks Steam to shut down cleanly when it quits, so
  Steam saves its session instead of losing it.
- Restores the original files byte for byte, and verifies each restore before deleting a backup.

## Screenshots

| | |
|---|---|
| <img src="docs/images/play.jpg" alt="Play screen"> | <img src="docs/images/patches.png" alt="Patches screen"> |
| <img src="docs/images/diagnostics.png" alt="Diagnostics screen"> | <img src="docs/images/account.png" alt="Account screen"> |
| <img src="docs/images/settings.png" alt="Settings window"> | |

Captured on an M4 with the CrossOver 26.3 engine and the game on an external drive. Steam is
signed out here, so Account shows the sign-in path while Play starts Steam and the game either
way.

## Requirements

- Apple Silicon Mac, macOS 13 or newer.
- A CrossOver 26.3 engine with GPTK 4 (D3DMetal), from
  [CrossOver](https://www.codeweavers.com/crossover).
- A Steam account that owns Forza Horizon 4 (app `1293830`), installed in a bottle.
- `apd12.dll` (the GPTK 4 D3D12 provider) present in the bottle. The launcher warns when it is
  missing but does not ship it.

## Install the launcher

Download `MacintoFH4.app.zip` from [Releases](../../releases), unzip it, and move the app to
`/Applications`. The build is ad-hoc signed, so the first launch needs right-click → **Open**.

To build it yourself (Xcode command line tools, no other dependencies):

```sh
./launcher/build.sh
open build/MacintoFH4.app
```

For a self-contained app that carries the installed engine, run `BUNDLE_ENGINE=1 ./launcher/build.sh`.
That writes `build/MacintoFH4-Engine.app` and is meant for your own Mac: the CrossOver-based engine
is licensed to CodeWeavers and is not included in published releases.

## First run

1. **Engine** — install CrossOver 26.3, then reopen the launcher. The app also reads engines that
   other installers keep in an application-support `engines` folder.
2. **Bottle** — pick the bottle that contains Steam and Forza Horizon 4. The launcher also
   accepts a bottle you choose by hand, and finds game libraries through the bottle's drives.
3. **Patches** — press Install. The launcher backs up four files, checks the patch checksums,
   copies them into the engine and bottle, and writes the environment.
4. **Steam** — sign in through Steam in your browser. The callback is a local listener; the
   launcher reads your public game list, or uses a Steam Web API key if your profile is private.

When all four steps are green, press **Play**. Steam opens in the bottle (sign in there the first
time) and the game is asked to launch after the configured delay (20 seconds by default,
adjustable in Setup).

## What gets patched

| File | Installed to | Why |
|---|---|---|
| `kernelbase.dll` | Engine `lib/wine/x86_64-windows` and bottle `system32` | Answers the UWP/VCLibs package query the game blocks on at startup. |
| `d3d12.dll` | Engine `lib/wine/x86_64-windows` and bottle `system32` | D3D12 proxy shim: input-stride fix, aligned-heap repair, world-entry and drift-zone exception bypasses. |

The shim forwards to the real D3DMetal provider and is controlled by these variables:

```ini
"CX_GRAPHICS_BACKEND" = "d3dmetal"
"HB_D3D12_REAL" = "apd12.dll"
"HB_TSSHIM_EXPLICIT_INPUT_OFFSETS" = "1"
"HB_TSSHIM_FIX_WORLD_ENTRY" = "1"
"HB_TSSHIM_FIX_ALIGNED_HEAP" = "1"
"HB_TSSHIM_FIX_DRIFT_ZONE" = "1"
```

These names are compiled into the shipped `d3d12.dll`; set them exactly as shown. The app
presents them as toggles in Setup and writes the block for you.

`kernelbase.dll` is tied to the engine build. After a CrossOver or game update, open Patches and
check the file state; a changed engine file shows up as **Changed** instead of **Patched**.

## Restore and uninstall

Press **Restore originals** on the Patches screen, or restore the `*.bak_macintofh4` backups by
hand. The launcher restores each file, compares it with the backup hash, and only then deletes the
backup. It also removes the environment entries it added and leaves other bottle settings alone.

Command line fallback: [`scripts/install.sh`](scripts/install.sh) and
[`scripts/uninstall.sh`](scripts/uninstall.sh). Manual steps:
[`docs/install-manual.md`](docs/install-manual.md).

## Troubleshooting

- **The game closes during startup.** Open Patches and check both files. A kernelbase entry that
  reads **Changed** means the engine build no longer matches the bundled patch; restore the
  originals and use the patch build for your engine version.
- **Black screen or a D3D12 error.** Confirm `apd12.dll` exists in the bottle and that Setup uses
  the D3DMetal backend. The launcher warns when the provider is missing.
- **Steam says the game is not owned.** Sign in again with the account that owns app `1293830`. If
  your profile hides game details, add a Steam Web API key in Account; it is kept in memory only.
- **Steam asks for your password again.** Quit the launcher from its menu or press Quit, not
  Force Quit: the launcher asks Steam to close itself so it can write its login state. If Steam was
  killed, sign in once more and quit normally.
- **No bottles are listed.** Install CrossOver 26.3, or use **Choose bottle** in Setup and pick the
  folder that contains `drive_c`.
- **The game is not found on an external drive.** Check that the drive is mounted and that the
  bottle still maps it; the launcher reads the bottle's `dosdevices` to find it.

## Security and privacy

- Sign-in uses Steam OpenID. The launcher never sees your Steam password and stores no token.
- The optional Steam Web API key stays in memory for the session and is never written to disk or
  to the log.
- No telemetry, analytics, or network calls other than Steam sign-in and the ownership check.
- Patches are copied locally. The launcher does not download DLLs at runtime.

## Contributing

Bug reports are most useful with the Diagnostics report (Copy report) and the launcher log. Do not
attach game executables, `apd12.dll`, or Steam binaries. Build and test with the commands below
before opening a pull request.

## Build and test

```sh
./launcher/build.sh                  # builds build/MacintoFH4.app
BUNDLE_ENGINE=1 ./launcher/build.sh  # self-contained local build, not for release
./launcher/tests/run.sh              # install, restore, env, lock, corrupt patches, ownership
```

The test suite builds against the same `Installer.swift` the app uses and runs on a temporary
fixture bottle. It needs no game and no CrossOver install.

## Known limits

- Online play is not stable. Story, single-player races, and the festival work best.
- Some textures and shadows are still wrong under D3DMetal; that is a driver-level limit.
- CrossOver 25 and Intel Macs are untested. CrossOver 26.3 with GPTK 4 is the supported setup.
- The bundled `kernelbase.dll` patch is version-specific and does not boot on every engine build.
  The launcher reports its checksum so you can see which build you have.

## Artwork and trademarks

The banner and screenshot art is the Forza Horizon 4 store artwork, © Microsoft Corporation /
Playground Games. It is included only to identify the game this tool launches. No game code,
executables, or other game assets are distributed here. Forza Horizon 4 is a trademark of
Microsoft. This project is not affiliated with Microsoft, Playground Games, Valve, or CodeWeavers.

## License

MIT. See [LICENSE](LICENSE).
