# FFlags Lite

Native Win32 x64 injector. No WebView2, Chromium, Python runtime, tray helper, or updater.

## Files

- `FFlagsLite.exe`
- `fflags_bloxfruits_fps.json`
- `FFlagsLite-win64.zip`

## Use

1. Extract the zip.
2. Open Roblox.
3. Run `FFlagsLite.exe`.
4. Press `INYECTAR`.

`ELEGIR JSON` picks a different preset. The status line shows the selected preset.

The injector detects `RobloxPlayerBeta.exe`, reads the exe path, resolves the parent `version-...` folder, writes `ClientSettings/ClientAppSettings.json` in that exact folder, downloads the current offsets dump, resolves flag names by exact or prefix-stripped match, and applies matching flags to memory only when the dump version matches the running client.

## Verification

```bat
FFlagsLite.exe --selftest
```

The self-test reports dump URL, dump version, offset count, flag resolution count, selected version folder, and running client PID.
