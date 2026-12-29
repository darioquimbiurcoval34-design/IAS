use lofty::prelude::*;
use lofty::probe::Probe;
use serde::{Deserialize, Serialize};
use std::fs;
use std::path::{Path, PathBuf};
use tauri::Manager;
use walkdir::WalkDir;

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Track {
    pub id: String,
    pub title: String,
    pub artist: String,
    pub album: String,
    pub path: String,
    pub duration: f64,
    pub art: Option<String>,
}

fn is_audio(path: &Path) -> bool {
    matches!(
        path.extension().and_then(|v| v.to_str()).map(|v| v.to_ascii_lowercase()),
        Some(ext) if matches!(ext.as_str(), "mp3" | "flac" | "ogg" | "opus" | "wav" | "m4a" | "aac" | "aiff" | "wma")
    )
}

fn scan_directory(root: &Path) -> Vec<Track> {
    let mut tracks = Vec::new();

    for entry in WalkDir::new(root).follow_links(true).into_iter().filter_map(Result::ok) {
        let path = entry.path();
        if !path.is_file() || !is_audio(path) {
            continue;
        }

        let mut title = path.file_stem().and_then(|v| v.to_str()).unwrap_or("Sin título").to_string();
        let mut artist = "Artista desconocido".to_string();
        let mut album = "Álbum desconocido".to_string();
        let mut duration = 0.0;

        if let Ok(tagged) = Probe::open(path).and_then(|p| p.read()) {
            duration = tagged.properties().duration().as_secs_f64();

            if let Some(tag) = tagged.primary_tag().or_else(|| tagged.tags().first()) {
                if let Some(value) = tag.title() {
                    title = value.to_string();
                }
                if let Some(value) = tag.artist() {
                    artist = value.to_string();
                }
                if let Some(value) = tag.album() {
                    album = value.to_string();
                }
            }
        }

        let id = path.to_string_lossy().to_string();
        tracks.push(Track {
            id: id.clone(),
            title,
            artist,
            album,
            path: id,
            duration,
            art: None,
        });
    }

    tracks.sort_by(|a, b| a.title.to_lowercase().cmp(&b.title.to_lowercase()));
    tracks
}

fn app_data_dir(app: &tauri::AppHandle) -> Result<PathBuf, String> {
    app.path().app_data_dir().map_err(|e| e.to_string())
}

#[tauri::command]
async fn scan_folders(app: tauri::AppHandle, folders: Vec<String>) -> Result<Vec<Track>, String> {
    let mut tracks = Vec::new();
    for folder in folders {
        tracks.extend(scan_directory(Path::new(&folder)));
    }

    tracks.sort_by(|a, b| a.title.to_lowercase().cmp(&b.title.to_lowercase()));
    tracks.dedup_by(|a, b| a.path == b.path);

    let dir = app_data_dir(&app)?;
    fs::create_dir_all(&dir).map_err(|e| e.to_string())?;
    fs::write(dir.join("library.json"), serde_json::to_vec(&tracks).map_err(|e| e.to_string())?).map_err(|e| e.to_string())?;

    Ok(tracks)
}

#[tauri::command]
fn load_library(app: tauri::AppHandle) -> Result<Vec<Track>, String> {
    let dir = app_data_dir(&app)?;
    let path = dir.join("library.json");
    if !path.exists() {
        return Ok(Vec::new());
    }
    let bytes = fs::read(path).map_err(|e| e.to_string())?;
    serde_json::from_slice(&bytes).map_err(|e| e.to_string())
}

#[tauri::command]
fn save_playlists(app: tauri::AppHandle, playlists: serde_json::Value) -> Result<(), String> {
    let dir = app_data_dir(&app)?;
    fs::create_dir_all(&dir).map_err(|e| e.to_string())?;
    fs::write(dir.join("playlists.json"), serde_json::to_vec_pretty(&playlists).map_err(|e| e.to_string())?).map_err(|e| e.to_string())
}

#[tauri::command]
fn load_playlists(app: tauri::AppHandle) -> Result<serde_json::Value, String> {
    let dir = app_data_dir(&app)?;
    let path = dir.join("playlists.json");
    if !path.exists() {
        return Ok(serde_json::json!([]));
    }
    let bytes = fs::read(path).map_err(|e| e.to_string())?;
    serde_json::from_slice(&bytes).map_err(|e| e.to_string())
}

#[tauri::command]
async fn open_folder(app: tauri::AppHandle) -> Result<Vec<String>, String> {
    use tauri_plugin_dialog::DialogExt;

    let result = app.dialog().file().blocking_pick_folder();
    match result {
        Some(file) => match file {
            tauri_plugin_dialog::FilePath::Path(path) => Ok(vec![path.to_string_lossy().to_string()]),
            tauri_plugin_dialog::FilePath::Url(url) => Ok(vec![url.to_string()]),
        },
        None => Ok(Vec::new()),
    }
}

#[cfg_attr(mobile, tauri::mobile_entry_point)]
pub fn run() {
    tauri::Builder::default()
        .plugin(tauri_plugin_dialog::init())
        .invoke_handler(tauri::generate_handler![scan_folders, load_library, save_playlists, load_playlists, open_folder])
        .run(tauri::generate_context!())
        .expect("error while running Sonora");
}
