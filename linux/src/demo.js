// Demo data for screenshots and for a look at the interface without a network.
// Start with VIDSINK_PORT_DEMO=1.

import { state } from './runtime.js'

export function seedDemo() {
  const now = Date.now()
  state.binaries = { ytdlp: '/usr/local/bin/yt-dlp', ffmpeg: '/usr/local/bin/ffmpeg' }
  state.items = [
    {
      id: 'a', url: 'https://youtube.com/watch?v=1', title: 'Faces of a City — Episode 4', thumbnail: null,
      duration: 1840, domain: 'youtube.com', audioOnly: false, height: 'best', playlistItems: null, entryCount: 1,
      state: 'downloading', progress: 62.4, bytesDownloaded: 640_000_000, bytesTotal: 1_030_000_000,
      speedBps: 6_400_000, etaSeconds: 61, destination: '/Users/me/Movies/VidSink', addedAt: now, priority: 0,
      retryCount: 0, error: null, filePath: null, fileCount: 0
    },
    {
      id: 'b', url: 'https://youtube.com/watch?v=2', title: 'Urakunzwe — album', thumbnail: null, duration: 3600,
      domain: 'youtube.com', audioOnly: true, height: 'best', playlistItems: '1-16', entryCount: 16,
      state: 'queued', progress: 0, bytesDownloaded: 0, bytesTotal: 96_000_000, speedBps: 0, etaSeconds: null,
      destination: '/Users/me/Movies/VidSink', addedAt: now - 1, priority: 0, retryCount: 0, error: null,
      filePath: null, fileCount: 0
    },
    {
      id: 'c', url: 'https://vimeo.com/3', title: 'A short film about rain', thumbnail: null, duration: 620,
      domain: 'vimeo.com', audioOnly: false, height: 1080, playlistItems: null, entryCount: 1,
      state: 'completed', progress: 100, bytesDownloaded: 240_000_000, bytesTotal: 240_000_000, speedBps: 0,
      etaSeconds: 0, destination: '/Users/me/Movies/VidSink', addedAt: now - 90, priority: 0, retryCount: 0,
      error: null, filePath: '/Users/me/Movies/VidSink/A short film about rain.mp4', fileCount: 1
    }
  ]
  state.settings = { ...state.settings, outputFolder: '/Users/me/Movies/VidSink' }
  state.library = [
    { id: 'l1', title: 'Faces of a City — Episode 4', filePath: '/Users/me/Movies/VidSink/Faces of a City — Episode 4.mp4', sizeBytes: 1_030_000_000, duration: 1840, thumbnail: null, audioOnly: false, favorite: true, addedAt: now - 60, sourceUrl: 'https://youtube.com/watch?v=1' },
    { id: 'l2', title: 'Urakunzwe — 06 Ndagukunda', filePath: '/Users/me/Movies/VidSink/Urakunzwe/06 Ndagukunda.mp3', sizeBytes: 6_900_000, duration: 214, thumbnail: null, audioOnly: true, favorite: false, addedAt: now - 3600, sourceUrl: 'https://music.youtube.com/playlist?list=OLAK5uy' },
    { id: 'l3', title: 'A short film about rain', filePath: '/Users/me/Movies/VidSink/A short film about rain.mp4', sizeBytes: 240_000_000, duration: 620, thumbnail: null, audioOnly: false, favorite: false, addedAt: now - 90_000, sourceUrl: 'https://vimeo.com/3' },
    { id: 'l4', title: 'Urakunzwe — 11 Iyambere', filePath: '/Users/me/Movies/VidSink/Urakunzwe/11 Iyambere.mp3', sizeBytes: 7_400_000, duration: 231, thumbnail: null, audioOnly: true, favorite: true, addedAt: now - 3600, sourceUrl: 'https://music.youtube.com/playlist?list=OLAK5uy' }
  ]
  state.history = [
    { id: 'h1', title: 'Faces of a City — Episode 4', url: 'https://youtube.com/watch?v=1', domain: 'youtube.com', status: 'completed', filePath: '/Users/me/Movies/VidSink/Faces of a City — Episode 4.mp4', sizeBytes: 1_030_000_000, finishedAt: now - 60 },
    { id: 'h2', title: 'Urakunzwe — 16 tracks', url: 'https://music.youtube.com/playlist?list=OLAK5uy', domain: 'music.youtube.com', status: 'completed', filePath: '/Users/me/Movies/VidSink/Urakunzwe', sizeBytes: 96_000_000, finishedAt: now - 3600 }
  ]

  if (process.env.VIDSINK_PORT_DEMO_PICKER) {
    state.probe = playlistProbe()
  } else if (process.env.VIDSINK_PORT_DEMO_PROBE) {
    state.probe = videoProbe()
  }
}

function playlistProbe() {
  const titles = ['Ndagukunda', 'Urakoze', 'Urakunzwe', 'Ntakibazo', 'Uwambere', 'Amahoro',
    'Ndagusaba', 'Uwanyu', 'Nkunda', 'Uramutse', 'Iyambere', 'Ndagukunda (live)']
  return {
    url: 'https://music.youtube.com/playlist?list=OLAK5uy_kFZ66',
    domain: 'music.youtube.com',
    title: 'Urakunzwe',
    uploader: 'Igor Mabano',
    duration: null,
    thumbnail: null,
    isPlaylist: true,
    entryCount: titles.length,
    entries: titles.map((title, index) => ({
      id: `e${index}`,
      index: index + 1,
      title,
      url: `https://music.youtube.com/watch?v=${index}`,
      duration: 180 + index * 7,
      thumbnail: null,
      uploader: 'Igor Mabano'
    })),
    heights: [],
    audioBitrates: [],
    subtitles: [],
    formats: []
  }
}

function videoProbe() {
  return {
    url: 'https://youtube.com/watch?v=1',
    domain: 'youtube.com',
    title: 'Faces of a City — Episode 4',
    uploader: 'Kigali Film Room',
    duration: 1840,
    thumbnail: null,
    isPlaylist: false,
    entryCount: 0,
    entries: [],
    heights: [2160, 1440, 1080, 720],
    audioBitrates: [128, 256],
    subtitles: ['en', 'fr'],
    formats: []
  }
}
