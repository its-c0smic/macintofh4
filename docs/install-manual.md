# Manual installation

The launcher does all of this. Use these steps only if you prefer the terminal or need to
install into a bottle the launcher cannot see.

```sh
CX="/Applications/CrossOver.app/Contents/SharedSupport/CrossOver"
BOTTLE="$HOME/Library/Application Support/CrossOver/Bottles/Steam"
```

## 1. Quit CrossOver and the game

`osascript -e 'quit app "CrossOver"'`

## 2. Back up

```sh
for f in "$CX/lib/wine/x86_64-windows/kernelbase.dll" "$CX/lib/wine/x86_64-windows/d3d12.dll" \
         "$BOTTLE/drive_c/windows/system32/kernelbase.dll" "$BOTTLE/drive_c/windows/system32/d3d12.dll"; do
  [ -f "$f.bak_macintofh4" ] || cp -p "$f" "$f.bak_macintofh4"
done
cp -p "$BOTTLE/cxbottle.conf" "$BOTTLE/cxbottle.conf.bak_macintofh4"
```

## 3. Copy the patches

```sh
cp patches/kernelbase.dll "$CX/lib/wine/x86_64-windows/kernelbase.dll"
cp patches/kernelbase.dll "$BOTTLE/drive_c/windows/system32/kernelbase.dll"
cp patches/d3d12.dll     "$CX/lib/wine/x86_64-windows/d3d12.dll"
cp patches/d3d12.dll     "$BOTTLE/drive_c/windows/system32/d3d12.dll"
```

## 4. Environment

Add to the `[EnvironmentVariables]` section of `$BOTTLE/cxbottle.conf`:

```ini
"CX_GRAPHICS_BACKEND" = "d3dmetal"
"HB_D3D12_REAL" = "apd12.dll"
"HB_TSSHIM_EXPLICIT_INPUT_OFFSETS" = "1"
"HB_TSSHIM_FIX_WORLD_ENTRY" = "1"
"HB_TSSHIM_FIX_ALIGNED_HEAP" = "1"
"HB_TSSHIM_FIX_DRIFT_ZONE" = "1"
```

`CX_GRAPHICS_BACKEND=d3dmetal` selects CrossOver's D3DMetal backend, `HB_D3D12_REAL` tells the
proxy which provider to forward to, and the four `HB_TSSHIM_FIX_*` / `HB_TSSHIM_EXPLICIT_*`
flags enable the stride, world-entry, heap and drift-zone fixes. These names are compiled into
the shipped `d3d12.dll`; copy them exactly as written.

## 5. Run

Start Steam inside the bottle, then launch Forza Horizon 4. `apd12.dll` (the GPTK 4 provider)
must exist in `$BOTTLE/drive_c/windows/system32`.

## Rollback

```sh
for f in "$CX/lib/wine/x86_64-windows/kernelbase.dll" "$CX/lib/wine/x86_64-windows/d3d12.dll" \
         "$BOTTLE/drive_c/windows/system32/kernelbase.dll" "$BOTTLE/drive_c/windows/system32/d3d12.dll"; do
  [ -f "$f.bak_macintofh4" ] && mv "$f.bak_macintofh4" "$f"
done
mv "$BOTTLE/cxbottle.conf.bak_macintofh4" "$BOTTLE/cxbottle.conf"
```

## Troubleshooting

- **No window, CPU idle:** the CrossOver engine and the bottle must both carry the patched
  `kernelbase.dll`; compare `shasum -a 256` with `SHA256SUMS`.
- **Black screen:** `CX_GRAPHICS_BACKEND` must be `d3dmetal` and `apd12.dll` must be present.
- **Stretched or exploding geometry:** `HB_TSSHIM_EXPLICIT_INPUT_OFFSETS` is missing or `0`.
- **Launcher cannot see the bottle:** press **Choose…** and pick the folder containing `drive_c`.
