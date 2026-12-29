# Sonora

Reproductor de música ligero, moderno y multiplataforma construido con Rust, Tauri 2 y WebView.

## Características

- Biblioteca local con escaneo de carpetas
- Metadatos de MP3, FLAC, OGG, OPUS, WAV, M4A, AAC, AIFF y WMA
- Reproducción con controles de volumen, progreso, anterior, siguiente y repetir
- Aleatorio y favoritos
- Búsqueda por título, artista o álbum
- Playlists locales
- Arrastre de archivos de audio
- Interfaz oscura responsive
- Persistencia local de biblioteca y configuraciones
- Binario ligero y sin navegador externo

## Desarrollo

Requisitos: Node.js 20+, Rust 1.78+.

```bash
npm install
npm run tauri dev
```

## Build Linux

```bash
sudo apt install -y libwebkit2gtk-4.1-dev libgtk-3-dev libappindicator3-dev librsvg2-dev
npm install
npm run tauri build
```

## Build Windows

Instala Rust y Node.js. Desde PowerShell:

```powershell
npm install
npm run tauri build
```

Tauri utiliza WebView2 en Windows. Para generar MSI o EXE puedes instalar las herramientas NSIS y WiX cuando estén disponibles.

## Controles

- Doble clic en una canción para reproducir.
- Usa el botón `Añadir música` para seleccionar una carpeta.
- Crea playlists con el botón `＋`.
- Los favoritos se guardan automáticamente.

## Ubicación de datos

La biblioteca y las playlists se almacenan en la carpeta de datos de la aplicación proporcionada por Tauri en Windows y Linux.
