import { invoke, convertFileSrc } from '@tauri-apps/api/core';

const audio = document.querySelector('#audio');
const playBtn = document.querySelector('#playBtn');
const progress = document.querySelector('#progress');
const volume = document.querySelector('#volume');
const elapsed = document.querySelector('#elapsed');
const duration = document.querySelector('#duration');
const nowTitle = document.querySelector('#nowTitle');
const nowArtist = document.querySelector('#nowArtist');
const miniCover = document.querySelector('#miniCover');
const recentGrid = document.querySelector('#recentGrid');
const mixGrid = document.querySelector('#mixGrid');
const trackList = document.querySelector('#trackList');
const favoriteList = document.querySelector('#favoriteList');
const searchList = document.querySelector('#searchList');
const playlistList = document.querySelector('#playlistList');

let library = [];
let queue = [];
let currentIndex = -1;
let favorites = new Set(JSON.parse(localStorage.getItem('sonora:favorites') || '[]'));
let playlists = JSON.parse(localStorage.getItem('sonora:playlists') || '[]');
let shuffle = false;
let repeat = false;

audio.volume = Number(volume.value) / 100;

function formatTime(seconds) {
  if (!Number.isFinite(seconds)) return '0:00';
  const minutes = Math.floor(seconds / 60);
  const secs = Math.floor(seconds % 60).toString().padStart(2, '0');
  return `${minutes}:${secs}`;
}

function escapeHtml(value) {
  const node = document.createElement('span');
  node.textContent = value || '';
  return node.innerHTML;
}

function getCover(track) {
  const palette = ['#5a7657', '#76576a', '#536878', '#75634f', '#5b667a'];
  const index = track ? track.title.length % palette.length : 0;
  return palette[index];
}

function trackMarkup(track, index) {
  return `<div class="track-row" data-index="${index}" role="button" tabindex="0">
    <span>${index + 1}</span>
    <div class="track-main"><div class="track-cover">${escapeHtml(track.title.charAt(0).toUpperCase())}</div><div class="track-text"><strong>${escapeHtml(track.title)}</strong><small>${escapeHtml(track.artist)}</small></div></div>
    <span class="album-cell">${escapeHtml(track.album)}</span>
    <span class="duration-cell">${formatTime(track.duration)}</span>
  </div>`;
}

function renderCards(container, tracks) {
  container.innerHTML = tracks.slice(0, 10).map((track) => {
    const index = queue.indexOf(track);
    return `<button class="music-card" data-index="${index}" style="--c1:${getCover(track)};--c2:#20252b">
      <span class="card-cover">${escapeHtml(track.title.charAt(0).toUpperCase())}</span>
      <span class="card-title">${escapeHtml(track.title)}</span>
      <span class="card-subtitle">${escapeHtml(track.artist)}</span>
    </button>`;
  }).join('');
}

function bindTrackRows(container) {
  container.querySelectorAll('.track-row').forEach((row) => {
    const play = () => playIndex(Number(row.dataset.index));
    row.addEventListener('dblclick', play);
    row.addEventListener('keydown', (event) => { if (event.key === 'Enter') play(); });
  });
}

function bindCards(container) {
  container.querySelectorAll('.music-card').forEach((card) => {
    card.addEventListener('click', () => playIndex(Number(card.dataset.index)));
  });
}

function renderLibrary() {
  queue = library.slice();
  const summary = document.querySelector('#librarySummary');
  if (summary) summary.textContent = `${library.length} canciones en tu biblioteca`;
  trackList.innerHTML = library.map((track, index) => trackMarkup(track, index)).join('');
  bindTrackRows(trackList);
  renderCards(recentGrid, library.slice(0, 10));
  renderCards(mixGrid, [...library].sort(() => Math.random() - 0.5).slice(0, 10));
}

async function loadLibrary() {
  try {
    library = await invoke('load_library');
    if (!Array.isArray(library)) library = [];
  } catch (error) {
    console.error(error);
    library = [];
  }
  renderLibrary();
}

async function addFolder() {
  const folders = await invoke('open_folder');
  if (!folders.length) return;
  const tracks = await invoke('scan_folders', { folders });
  library = tracks;
  renderLibrary();
}

function toAssetUrl(path) {
  if (!path) return '';
  return convertFileSrc(path);
}

async function playIndex(index) {
  if (!queue[index]) return;
  currentIndex = index;
  const track = queue[index];
  audio.src = toAssetUrl(track.path);
  audio.load();
  await audio.play().catch(() => {});
  nowTitle.textContent = track.title;
  nowArtist.textContent = track.artist;
  miniCover.textContent = track.title.charAt(0).toUpperCase();
  playBtn.textContent = '❚❚';
  document.title = `${track.title} — Sonora`;
  favoriteCurrent.classList.toggle('active', favorites.has(track.path));
  favoriteCurrent.textContent = favorites.has(track.path) ? '♥' : '♡';
}

function nextTrack() {
  if (!queue.length) return;
  if (shuffle) {
    playIndex(Math.floor(Math.random() * queue.length));
  } else {
    playIndex((currentIndex + 1) % queue.length);
  }
}

function previousTrack() {
  if (!queue.length) return;
  if (audio.currentTime > 4) {
    audio.currentTime = 0;
  } else {
    playIndex((currentIndex - 1 + queue.length) % queue.length);
  }
}

playBtn.addEventListener('click', async () => {
  if (!audio.src) {
    if (queue.length) playIndex(currentIndex >= 0 ? currentIndex : 0);
    return;
  }
  if (audio.paused) await audio.play(); else audio.pause();
});

audio.addEventListener('play', () => { playBtn.textContent = '❚❚'; });
audio.addEventListener('pause', () => { playBtn.textContent = '▶'; });
audio.addEventListener('timeupdate', () => {
  elapsed.textContent = formatTime(audio.currentTime);
  progress.value = audio.duration ? Math.round(audio.currentTime / audio.duration * 1000) : 0;
});
audio.addEventListener('loadedmetadata', () => { duration.textContent = formatTime(audio.duration); });
audio.addEventListener('ended', () => repeat ? playIndex(currentIndex) : nextTrack());

progress.addEventListener('input', () => {
  if (audio.duration) audio.currentTime = audio.duration * Number(progress.value) / 1000;
});
volume.addEventListener('input', () => { audio.volume = Number(volume.value) / 100; });

muteBtn.addEventListener('click', () => {
  audio.muted = !audio.muted;
  muteBtn.textContent = audio.muted ? '🔇' : '🔊';
});
document.querySelector('#previousBtn').addEventListener('click', previousTrack);
document.querySelector('#nextBtn').addEventListener('click', nextTrack);
document.querySelector('#shuffleBtn').addEventListener('click', (event) => {
  shuffle = !shuffle;
  event.currentTarget.classList.toggle('active', shuffle);
});
document.querySelector('#repeatBtn').addEventListener('click', (event) => {
  repeat = !repeat;
  event.currentTarget.classList.toggle('active', repeat);
});

favoriteCurrent.addEventListener('click', () => {
  if (currentIndex < 0) return;
  const path = queue[currentIndex].path;
  favorites.has(path) ? favorites.delete(path) : favorites.add(path);
  localStorage.setItem('sonora:favorites', JSON.stringify([...favorites]));
  favoriteCurrent.classList.toggle('active', favorites.has(path));
  favoriteCurrent.textContent = favorites.has(path) ? '♥' : '♡';
  renderFavorites();
});

function renderFavorites() {
  const tracks = library.filter((track) => favorites.has(track.path));
  favoriteList.innerHTML = tracks.length
    ? tracks.map((track) => trackMarkup(track, library.indexOf(track))).join('')
    : '<div class="empty-state">Aún no tienes favoritos.</div>';
  bindTrackRows(favoriteList);
}

function renderPlaylists() {
  playlistList.innerHTML = playlists.map((playlist, index) => `<button class="playlist-item" data-index="${index}">${escapeHtml(playlist.name)}</button>`).join('');
  playlistList.querySelectorAll('.playlist-item').forEach((button) => {
    button.addEventListener('click', () => {
      const playlist = playlists[Number(button.dataset.index)];
      queue = library.filter((track) => playlist.tracks.includes(track.path));
      showView('library');
      trackList.innerHTML = queue.map((track, index) => trackMarkup(track, index)).join('');
      bindTrackRows(trackList);
    });
  });
}

document.querySelector('#newPlaylist').addEventListener('click', () => {
  const name = window.prompt('Nombre de la playlist');
  if (!name?.trim()) return;
  playlists.push({ name: name.trim(), tracks: [] });
  localStorage.setItem('sonora:playlists', JSON.stringify(playlists));
  renderPlaylists();
});

document.querySelector('#addFolder').addEventListener('click', addFolder);

document.querySelector('#connectGoogle').addEventListener('click', () => {
  const configured = localStorage.getItem('sonora:google-client-id');
  if (!configured) {
    const clientId = window.prompt('Introduce tu Google OAuth Client ID');
    if (clientId?.trim()) localStorage.setItem('sonora:google-client-id', clientId.trim());
  }
  const active = Boolean(localStorage.getItem('sonora:google-client-id'));
  document.querySelector('#connectGoogle').classList.toggle('connected', active);
  if (active) window.alert('Google Drive listo para configurar. Requiere un Client ID OAuth válido.');
});

document.querySelector('#connectSpotify').addEventListener('click', () => {
  const configured = localStorage.getItem('sonora:spotify-client-id');
  if (!configured) {
    const clientId = window.prompt('Introduce tu Spotify OAuth Client ID');
    if (clientId?.trim()) localStorage.setItem('sonora:spotify-client-id', clientId.trim());
  }
  const active = Boolean(localStorage.getItem('sonora:spotify-client-id'));
  document.querySelector('#connectSpotify').classList.toggle('connected', active);
  if (active) window.alert('Spotify listo para conectar. A continuación se abrirá el flujo PKCE.');
});

document.querySelector('#viewAllLibrary').addEventListener('click', () => showView('library'));

document.querySelector('#libraryPlay').addEventListener('click', () => {
  if (library.length) playIndex(0);
});

function showView(name) {
  document.querySelectorAll('.view').forEach((view) => view.classList.add('hidden'));
  document.querySelector(`#${name}View`)?.classList.remove('hidden');
  document.querySelectorAll('.nav-item').forEach((item) => item.classList.toggle('active', item.dataset.view === name));
}

document.querySelectorAll('.nav-item').forEach((item) => {
  item.addEventListener('click', () => {
    const view = item.dataset.view;
    showView(view);
  });
});

searchInput.addEventListener('input', () => {
  const query = searchInput.value.trim().toLowerCase();
  if (!query) { showView('home'); return; }
  showView('search');
  document.querySelector('#searchTitle').textContent = `Resultados para “${searchInput.value}”`;
  const results = library.filter((track) => `${track.title} ${track.artist} ${track.album}`.toLowerCase().includes(query));
  searchList.innerHTML = results.length ? results.map((track) => trackMarkup(track, library.indexOf(track))).join('') : '<div class="empty-state">Sin resultados.</div>';
  bindTrackRows(searchList);
});

const dropOverlay = document.querySelector('#dropOverlay');
window.addEventListener('dragenter', (event) => { event.preventDefault(); dropOverlay.classList.add('visible'); });
window.addEventListener('dragover', (event) => event.preventDefault());
window.addEventListener('dragleave', (event) => { if (event.target === document.body) dropOverlay.classList.remove('visible'); });
window.addEventListener('drop', async (event) => {
  event.preventDefault();
  dropOverlay.classList.remove('visible');
  const files = [...event.dataTransfer.files].filter((file) => /\.(mp3|flac|ogg|opus|wav|m4a|aac|aiff|wma)$/i.test(file.name));
  if (!files.length) return;
  const tracks = await Promise.all(files.map(async (file) => ({
    id: file.name,
    title: file.name.replace(/\.[^.]+$/, ''),
    artist: 'Artista desconocido',
    album: 'Biblioteca local',
    path: file.path || file.name,
    duration: 0,
    art: null,
  })));
  library = [...library, ...tracks].filter((track, index, array) => array.findIndex((item) => item.path === track.path) === index);
  renderLibrary();
});

renderFavorites();
renderPlaylists();

const googleConnected = Boolean(localStorage.getItem('sonora:google-client-id'));
const spotifyConnected = Boolean(localStorage.getItem('sonora:spotify-client-id'));
document.querySelector('#connectGoogle')?.classList.toggle('connected', googleConnected);
document.querySelector('#connectSpotify')?.classList.toggle('connected', spotifyConnected);

loadLibrary();
