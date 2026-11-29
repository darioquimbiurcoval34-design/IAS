# FFlags Lite

Injector ligero de FastFlags para Roblox/Blox Fruits, derivado de la parte funcional de `Roblox-Fastflag-Manager`.

- GUI **Win32 nativa** compilada como `FFlagsLite.exe`. No usa WebView2, Chromium, `pywebview`, Python embebido, Pillow ni pystray.
- Escribe `ClientSettings/ClientAppSettings.json` en las versiones detectadas de Roblox, Bloxstrap, Voidstrap, Fishstrap, Froststrap o Plexity.
- Aplica flags en memoria mediante RVAs de `FFlags.hpp` de imtheo, con caché mínima en `%LOCALAPPDATA%\ffm_lite\offsets_min.json`.
- Preset incluido para Blox Fruits: cielo gris, texturas/mips recortados, nubes y sombras recortadas, menos partículas/decals y FPS target alto.

## Uso

1. Ejecuta `FFlagsLite.exe`.
2. Carga el preset con **Cargar preset** o abre tu propio JSON con **Abrir JSON**.
3. Deja `JSON` y `Memoria` marcados.
4. Para flags de arranque, inicia Roblox con el juego cerrado o usa **Solo JSON** y luego abre Roblox.
5. Para flags en vivo, abre Roblox/Blox Fruits primero y pulsa **Aplicar seleccion** o **Solo memoria**.

## Controles

- **FPS target** + **Poner FPS**: actualiza `DFIntTaskSchedulerTargetFps` y `DFIntApplicationFrameRate`.
- **Todas las versiones**: escribe el JSON en cada versión detectada.
- **Merge**: conserva las claves existentes en `ClientAppSettings.json`.
- **Refrescar RVAs**: descarga el dump actual aunque haya caché.
- **Forzar live**: permite escribir memoria aunque la versión del dump no coincida con la carpeta del proceso corriendo.
- **Verificar RVAs**: comprueba qué flags del JSON tienen offset disponible.
- **Abrir JSON / Guardar JSON**: carga o guarda el editor de flags.

## Archivos

- `FFlagsLite.exe`: ejecutable Windows x64 nativo, sin runtime externo.
- `fflags_bloxfruits_fps.json`: preset de Blox Fruits para FPS.
- `fflags_lite_native.cpp`: fuente C++ del ejecutable.
- `fflags_lite_gui.py` y `ffm_lite.py`: referencia Python opcional del mismo núcleo.
- `build_windows.bat`: rebuild con MinGW-w64.

## Rebuild desde Windows

Con MinGW-w64 en el PATH:

```bat
build_windows.bat
```

El `.bat` genera `FFlagsLite.exe` y `FFlagsLite-win64.zip`.

Desde Linux con MinGW-w64:

```bash
x86_64-w64-mingw32-g++ -std=c++17 -O2 -Wall -Wextra -municode -mwindows -static \
  fflags_lite_native.cpp -lcomctl32 -lcomdlg32 -lurlmon -lole32 -o FFlagsLite.exe
```

Autotest interno:

```bat
FFlagsLite.exe --selftest
```

Escribe `%TEMP%\fflags_lite_selftest.txt` y sale con código `0` cuando todo pasa.

## Notas técnicas

- Las escrituras en memoria usan `OpenProcess` con máscara `VM_READ | VM_WRITE | VM_OPERATION`, `NtReadVirtualMemory`, `NtWriteVirtualMemory` y fallback `VirtualProtectEx` + `WriteProcessMemory`.
- Si Roblox está elevado, ejecuta el `.exe` con el mismo nivel de integridad para que `OpenProcess` funcione.
- Los strings mayores de 15 bytes se aplican por JSON, no por memoria.
- `ClientAppSettings.json` se escribe con reemplazo atómico y readback de verificación.
