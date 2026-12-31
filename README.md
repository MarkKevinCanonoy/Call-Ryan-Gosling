<p align="center">
  <img src="docs/banner.png" alt="Call Ryan Gosling — Ad-free Android anime app" width="100%" />
</p>

<p align="center">
  <a href="https://github.com/MarkKevinCanonoy/Call-Ryan-Gosling/releases/latest">
    <img src="https://img.shields.io/badge/Download-Latest%20APK-f7f4ef?style=for-the-badge&logo=android&logoColor=101012" alt="Download Latest APK" />
  </a>
  <img src="https://img.shields.io/badge/Platform-Android%20(arm64--v8a)-183526?style=for-the-badge&logoColor=02d95c" alt="Android arm64-v8a" />
  <img src="https://img.shields.io/badge/Ads-Zero-e64468?style=for-the-badge" alt="Zero Ads" />
</p>

---

## What is Call Ryan Gosling?

**Call Ryan Gosling** is a free, standalone Android app for watching anime without ads, pop-ups, or shady browser redirects.

If you are familiar with **[ani-cli](https://github.com/pystardust/ani-cli)** on PC, this app works the same way — except it runs directly on your Android phone with a clean mobile interface and a built-in video player. You do **not** need a PC, Termux, or any external server running.

---

## Why Use This App?

- **Tired of annoying ads and pop-ups?** No fake play buttons, no new tabs opening every time you tap the screen, and no trackers.
- **Website blocked by your Wi-Fi or router?** Many anime sites get blocked on school, office, or home routers. This app grabs the video stream directly instead of loading cluttered web pages.
- **Fast and lightweight:** It checks multiple video mirrors at the same time and picks the fastest working one automatically.
- **Works anywhere:** Runs on Wi-Fi or mobile data straight from your phone.

---

## Features

- **Dub & Sub Support:** Switch between English Dub and Japanese Sub with one tap (defaults to Dub).
- **Auto-Synced Subtitles (`Sub` & `Dub`):** Automatically loads frame-accurate, same-provider subtitles for **Sub** (with hardsub fallback), and automatically aligns English Closed Captions for **Dub** to each episode's exact video cut. Also includes manual search, local `.srt` / `.vtt` / `.ass` import, sync offset (`-2.0s` to `+2.0s`), and adjustable **subtitle size** and **vertical position**.
- **Built-in `libmpv` Video Player:** Uses the same video engine as `mpv` on PC, right inside the app:
  - Full-episode caching ahead with a live white buffer line on the progress bar
  - Double-tap left/right to seek `±10s` and tap the screen to show or hide controls immediately
  - **Floating mini-player:** Press Back while watching to shrink the episode into a bottom pill so you can browse and jump right back in (or tap `×` to close)
  - One-tap **`Next Episode`** button and **`Fit` / `Fill`** screen toggle for tall `20.5:9` phones
  - True **quality selector** (`1080p`, `720p`, `480p`, `360p`) and **Safe HW / Software** decoder switcher
- **Browse by Mood & Search:** Browse real **Trending**, **Shonen**, **Dark Fantasy**, **Sci-Fi**, **Isekai**, and **Action** anime powered by AniList, or search any title directly.
- **Local Watch Log:** Automatically remembers your last watched episode and progress right on your phone.
- **In-App Updates:** Check for new releases right from **Settings → App Updates**, download the APK with a progress bar, and update in-place without uninstalling or losing your Watch Log.

---

## Screenshots

| Home | Search & Moods | Anime Details |
| :---: | :---: | :---: |
| <img src="docs/screenshots/home.png?v=2" alt="Home screen" width="220" /> | <img src="docs/screenshots/search.png?v=2" alt="Search screen" width="220" /> | <img src="docs/screenshots/detail.png?v=2" alt="Anime detail screen" width="220" /> |

<p align="center">
  <strong>Fullscreen Landscape Player (with live white buffer line &amp; Auto CC)</strong><br /><br />
  <img src="docs/screenshots/player.png?v=2" alt="Fullscreen landscape video player" width="680" />
</p>

---

## How to Install on Android

> **Requirement:** 64-bit Android phone (`arm64-v8a` — almost all Android phones from 2019 onward).

1. Go to the **[Latest Release page](https://github.com/MarkKevinCanonoy/Call-Ryan-Gosling/releases/latest)** and download the `.apk` file.
2. Open your phone's **Files** app and tap the downloaded `.apk`.
3. If Android asks, turn on **"Install unknown apps"** for your browser or Files app, then tap **Install**.
4. Open **Call Ryan Gosling** from your home screen and start watching.

> **Updating later?** Open **Settings → App Updates → Check for updates** inside the app to download and install newer versions right over your existing app—no uninstall needed, and your Watch Log and settings stay saved.

---

## Security & Privacy

- **No account or login required:** You never have to sign up or give an email/password.
- **No ads or ad SDKs:** The app contains zero advertising or tracking libraries.
- **Local storage only:** Your watch history, poster cache, and subtitle settings stay on your own phone.
- **Minimal permissions:** The app only asks for Internet access (to stream episodes and fetch posters/subtitles), Wake Lock (to keep your screen awake while a video is playing), and Install Packages (only used when you tap **Download & Install** in **Settings → App Updates**).
- **Why does Android warn about "unknown apps"?** Because this APK is shared directly through GitHub instead of the Google Play Store. Android shows that standard warning for any app installed outside the Play Store.

---

## How It Works & Technologies Used

| Layer | Technology | What It Does |
| :--- | :--- | :--- |
| **App Framework** | **Flutter (Dart)** | Builds the native Android app and responsive mobile UI |
| **Video Engine** | **`media_kit` (`libmpv`)** | Plays HLS streams smoothly with full-episode caching, external subtitles, and hardware/software decoding |
| **Stream Finder** | **Direct HLS Mirror Racer** | Searches anime, gets episode lists, and races video mirrors in parallel (similar to how `ani-cli` works) |
| **Metadata & Moods** | **AniList GraphQL API** | Loads HD cover art, banners, synopses, and real genre/trending lists (cached 30 days) |
| **Subtitles** | **Cinemeta + OpenSubtitles v3 + `.ass`/`.vtt` Cue Aligner** | Normalizes `.ass`/`.vtt`/`.srt` and automatically aligns English Closed Captions to each episode's exact video cut |
| **App Updates** | **GitHub Releases API + Android `FileProvider`** | Checks for newer releases and downloads/installs APK updates right inside the app |
| **Local Storage** | **`shared_preferences` & `path_provider`** | Saves watch history, preferences, and local subtitle files on your device |

---

## Troubleshooting

- **Video glitches or audio goes out of sync?**
  Tap the **tune icon** (top-right inside the player) and tap **Re-sync Audio & Video**, or switch **Video decoder** to **Software (No glitches)** in the player menu or Settings tab.
- **No Dub available for a new episode?**
  Tap **Play in Sub** right on the alert banner — newer episodes sometimes get Japanese Sub before English Dub is released.
- **Subtitles slightly early or late?**
  Tap **CC** inside the player and adjust the **Sync offset** (`-2.0s` to `+2.0s`). The app remembers your offset for that whole series.
