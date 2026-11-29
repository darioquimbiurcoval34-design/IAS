# FFlags Lite

Native Win32 x64 injector. No WebView2, Chromium, Python runtime, tray helper, or updater.

## Files

- `FFlagsLite.exe`
- `fflags_bloxfruits_fps.json`
- `FFlagsLite-win64.zip`

## Use

1. Extract the zip.
2. Run `FFlagsLite.exe`.
3. Press `INYECTAR`.
4. Restart Roblox for the JSON changes to load.

The window has one button. The title says `FFLAGS INJECTOR` / `NADA MAS`. Every step prints to the visible console and log panel: preset count, running client, chosen `version-...` folder, JSON paths, FPS-cap file state, dump URL/build/RVA count, and live-write results or errors.

## Preset

`fflags_bloxfruits_fps.json` contains only locally configurable FastFlag keys:

- 4 CSG level-of-detail distances
- `FFlagHandleAltEnterFullscreenManually`
- `FIntDebugForceMSAASamples`
- `DFFlagDisableDPIScale`
- `FFlagDebugGraphicsPreferD3D11`
- `FFlagDebugGraphicsPreferVulkan`
- `FFlagDebugGraphicsPreferOpenGL`
- `FFlagDebugSkyGray`
- `DFFlagDebugPauseVoxelizer`
- `DFIntDebugFRMQualityLevelOverride`
- `FIntFRMMaxGrassDistance`
- `FIntFRMMinGrassDistance`
- `FIntGrassMovementReducedMotionFactor`

FPS-cap flags such as `DFIntTaskSchedulerTargetFps`, `DFIntApplicationFrameRate`, `FFlagGameBasicSettingsFramerateCap5`, and `FFlagTaskSchedulerLimitTargetFpsTo2402` are not written to `ClientAppSettings.json`. The injector sets `<int name="FramerateCap">9999</int>` in `%LOCALAPPDATA%\Roblox\GlobalBasicSettings_13.xml` and marks it read-only, then applies matching live-memory flags only when offsets dump version equals the running client folder.

`DFFlagTextureQualityOverrideEnabled` and `DFIntTextureQualityOverride` are absent from the current dump and are not included in the preset.

## Detection

The injector finds `RobloxPlayerBeta.exe`, resolves its parent `version-...` directory, and writes:

```text
<version-dir>\ClientSettings\ClientAppSettings.json
```

When Roblox is not running, it uses the newest installed `version-...` folder from stock Roblox, Bloxstrap, Voidstrap, Fishstrap, Froststrap, or Plexity. It also writes the legacy `%LOCALAPPDATA%\Roblox\ClientSettings\ClientAppSettings.json` path. `ClientAppSettings.json` is overwritten with the exact preset, so stale rejected keys do not survive.

## Verification

```bat
FFlagsLite.exe --selftest
```

Self-test reports dump URL, dump build, offset count, allowlisted preset keys resolved in the dump, live keys resolved, and running client PID.
