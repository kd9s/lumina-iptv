# Lumina IPTV (Flutter — Windows & iOS)

A responsive, dark-mode cinema **IPTV Player** built with **Flutter (Dart)** targeting both **Windows (Desktop)** and **iOS (iPhone & iPad)** from a single codebase, powered natively by **`media_kit` (`libmpv`)** with full **Arabic (RTL default) + English (LTR)** support.

## Highlights
- **Native `libmpv` Playback (`media_kit`)**: Plays `.ts`, `.m3u8`, `MKV`, `HEVC (H.265)`, and `AC3/EAC3` natively with zero local proxy or transcoding. Passes custom HTTP headers (`User-Agent` defaulting to `VLC/3.0.20 LibVLC/3.0.20` and `Referer`) directly via `Media(url, httpHeaders: {...})`.
- **Rich Player Controls**: Fullscreen (`window_manager` on Windows / landscape immersive mode on iOS), Aspect/Fit modes (`Contain`, `Cover`, `Fill`, `16:9`, `4:3`), audio & embedded/external subtitles (with automatic/manual **UTF-8 / Windows-1256** Arabic decoding), hardware acceleration (GPU) toggle, playback speed, live EPG bar, channel zapping drawer, Windows keyboard shortcuts, and iOS touch gestures (brightness, volume, seek, double-tap ±10s).
- **Complete IPTV Suite**: Xtream Codes API, M3U/M3U8 URL, local `.m3u` picker (`file_picker`), multi-profile manager, Live TV, Movies (VOD), Series (seasons & episodes), XMLTV/Xtream EPG with progress bars, Favorites, Continue Watching, and Parental Control PIN lock.
- **High Performance & Persistence**: Isolate-offloaded M3U & XMLTV parsing (`compute()`), lazy `ListView.builder` / `GridView.builder` for 20,000+ items, Hive local storage + disk JSON cache.
- **Responsive Design**: Collapsible Cinema Sidebar + split view on Windows & iPad; Bottom Navigation Bar + safe-area mobile layout on iPhone.

## Running & Building

```powershell
# 1. Add Flutter to PATH if not already global
$env:PATH = "C:\flutter\bin;$env:PATH"

cd C:\Users\DarkG\.gemini\antigravity\scratch\lumina-iptv-flutter

# 2. Fetch packages
flutter pub get

# 3. Verify static analysis & unit tests
flutter analyze
flutter test

# 4. Run on Windows Desktop
flutter run -d windows

# 5. Build Windows release
flutter build windows --release
```

### iOS Build (on macOS with Xcode)
```bash
flutter pub get
cd ios && pod install && cd ..
flutter run -d ios
flutter build ipa --release
```

> **Windows Prerequisites:** Make sure **Windows Developer Mode** (`start ms-settings:developers`) and the Visual Studio **"Desktop development with C++"** workload (MSVC + CMake + Windows SDK) are installed.
