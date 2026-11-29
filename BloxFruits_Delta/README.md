# COKEHUB // Blox Fruits Delta Release

Carpeta lista para subir a GitHub y ejecutar desde Delta con raw.

## Archivos

- `RAW_ONE_LINE.lua` — versión de una sola línea. Cambia la URL y pega esa línea en Delta.
- `BOOTSTRAP.lua` — bootstrap completo con el mismo comportamiento, más legible.
- `load.lua` — loader principal. Descarga `data.lua`, `ui.lua` y `core.lua`.
- `data.lua` — quests, bosses, entrances, códigos y temas.
- `ui.lua` — panel Exe black/silver, tabs, toggles, dock móvil.
- `core.lua` — lógica principal: farm, quest, boss, stats, chest, fruit, ESP, hotkeys y server hop interno.
- `serverhop.lua` — módulo suelto de server hop + scan de frutas/cofres/bosses con UI táctil propia.

## GitHub

Sube los seis archivos al mismo folder del repo.

Ejemplo si los subes a la raíz:

```text
https://raw.githubusercontent.com/TU_USUARIO/TU_REPO/main/
```

Ejemplo si subes esta carpeta como `BloxFruits_Delta`:

```text
https://raw.githubusercontent.com/TU_USUARIO/TU_REPO/main/BloxFruits_Delta/
```

La URL debe terminar en `/`.

## Delta

Opción de una línea:

1. Abrir `RAW_ONE_LINE.lua`.
2. Ya trae la URL real del repo terminada en `/`.
3. Pegar esa única línea en Delta.
4. Ejecutar.

URL base actual:

```text
https://raw.githubusercontent.com/darioquimbiurcoval34-design/IAS/main/BloxFruits_Delta/
```

Opción legible:

1. Abrir `BOOTSTRAP.lua`.
2. Cambiar solamente `RAW_BASE`.
3. Pegar el archivo completo en Delta.
4. Ejecutar.

Console esperado:

```text
[COKEHUB//BF] core ready at ...
[COKEHUB//BF] loader ready | ...
[COKEHUB//HOP] ready | place ... | job ...
[COKEHUB//BOOT] ready | base ...
```

## Controles

Server hop suelto:

- `J`: hop
- `K`: scan
- `L`: auto
- `X`: stop
- `P`: mostrar/ocultar panel
- Botones táctiles: `HOP`, `SCAN`, `AUTO`, `STOP`, `CLOSE`, `MINI`

Panel principal:

- Toggle maestro, farm, quest, boss, stats, chest, fruit, ESP.
- Dock móvil con acciones rápidas.
- Hotkeys PC documentadas en `core.lua`.

## Verificación local

Suite usada antes del release:

```text
UI_TEST_OK
CORE_TEST_OK
DEEP_UI_TEST_OK
DEEP_CORE_TEST_OK
REAL_HTTP_LOADER_TEST_OK
SERVERHOP_TEST_OK
RELEASE_BOOTSTRAP_TEST_OK
RAW_ONE_LINE_TEST_OK
```
