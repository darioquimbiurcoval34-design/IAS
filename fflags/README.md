# FFlags Lite

Native Win32 x64 injector. No WebView2, Chromium, Python runtime, tray helper, or updater.

## Files

- `FFlagsLite.exe`
- `fflags_bloxfruits_fps.json`
- `fflags_live_fuerte.json`
- `FFlagsLite-win64.zip`

## Use

1. Extract the zip.
2. Run `FFlagsLite.exe`.
3. Press `INYECTAR`.
4. Restart Roblox for the JSON changes to load.

The window has one button. The title says `FFLAGS INJECTOR` / `NADA MAS`. Every step prints to the visible console and log panel: preset count, live-preset count, running client, dump URL/build/RVA count, per-flag `VALIDA`/`IGNORADO` result, chosen `version-...` folder, JSON paths, FPS-cap file state, and live-write results or errors. Each `INYECTAR` downloads the dump first, drops names outside the official allowlist from JSON, drops names absent from the current dump, and writes only the remaining good flags. When Roblox is open with the matching dump build, it also writes `fflags_live_fuerte.json` plus the loaded JSON flags into process memory and reads each address back to verify it.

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

FPS-cap flags such as `DFIntTaskSchedulerTargetFps`, `DFIntApplicationFrameRate`, and `FFlagGameBasicSettingsFramerateCap5` are not written to `ClientAppSettings.json`. The injector sets `<int name="FramerateCap">9999</int>` in `%LOCALAPPDATA%\Roblox\GlobalBasicSettings_13.xml` and marks it read-only, then applies matching live-memory flags only when offsets dump version equals the running client folder.

`fflags_live_fuerte.json` is the stronger live-only set:

- `FFlagGameBasicSettingsFramerateCap5=False`
- `FFlagApplicationFrameRateClampToDisplay=False`
- `FFlagMovePrerender=True`
- `FFlagMovePrerenderV2=True`
- `FFlagDebugCheckRenderThreading=True`
- `FFlagDebugForceFSMCPULightCulling=True`
- `FFlagDebugGraphicsDisableDirect3D11=False`
- `DFIntTaskSchedulerTargetFps=9999`
- `DFIntApplicationFrameRate=9999`
- `FIntTaskSchedulerThreadMin=2400`

These are memory writes with read-back verification, three write attempts per flag, and `NtWriteVirtualMemory` first. Flags missing from the dump are logged as `live SKIP`. `FFlagTaskSchedulerLimitTargetFpsTo2402`, `DFFlagTextureQualityOverrideEnabled`, and `DFIntTextureQualityOverride` are absent from the current dump and are not included.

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

Self-test reports dump URL, dump build, offset count, allowlisted keys, valid keys that will be written, live keys resolved, ignored flags, and running client PID.
