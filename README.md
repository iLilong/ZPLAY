# ZPLAY

**A modern, standalone Windows media player with cinema-grade picture controls, custom sound presets and an integrated Media Hub.**

Windows x64 · Native ZPLAY 1.0.9 · Powered by a pinned GPL mpv engine

[Download ZPLAY 1.0.9 for Windows x64](https://github.com/iLilong/ZPLAY/releases/latest) · [Browse the 1.0.9 source](https://github.com/iLilong/ZPLAY/tree/release/zplay-1.0.9) · [Report an issue](https://github.com/iLilong/ZPLAY/issues)

![ZPLAY Media Hub with local media, resume progress, and quick actions](docs/images/home.png)

*The ZPLAY interface, rendered from its current Lua source using illustrative media and settings. See [preview notes](docs/preview-notes.md).*

## What makes ZPLAY different?

| Picture | Sound | Media |
| --- | --- | --- |
| Four picture modes | Four audio modes | Local video, music and photos |
| Adaptive SDR grain reduction | 10-band equalizer | Continue watching and playlists |
| Sharpness, clarity and vibrance | Dialogue enhancement | Online video search and streaming |
| HDR tone mapping and gradation | Direct volume and audio delay | Download queue and connected storage |
| Clean, live-access controls | Configurable output devices | Detailed media properties |

### Picture modes

Vivid, Standard, Cinema and Professional provide different starting points for picture adjustment. Increase clarity and colour without relying solely on aggressive sharpening.

<p align="center"><img src="docs/images/video.png" alt="Video panel with four picture presets, unmarked sliders, tone mapping and picture slots" width="70%"></p>

- Brightness, contrast, saturation, gamma, hue, sharpness and clarity.
- Shadow detail, highlight recovery, colour temperature, vibrance and blackness.
- Adaptive V3 SDR spatial grain reduction, designed to reduce noise before detail enhancement. HDR and unrecognized sources bypass the custom SDR processing.
- HDR tone mapping and contrast recovery, smooth gradation, motion clarity and hardware decoding.
- Aspect ratio, pan and scan, zoom, pan X/Y and saved picture slots.
- Native scaling defaults: spline36 luma upscaling, bilinear chroma and mitchell downscaling.

Picture enhancements are non-destructive playback processing. They cannot restore detail lost in the source; visual quality and performance depend on media and hardware.

### Audio modes

Standard, Cinema, Music and Dialogue — with separate equalizer, dialogue, output and playback sections.

<p align="center"><img src="docs/images/audio.png" alt="Audio panel showing a 10-band equalizer, four audio presets and a live horizontal volume slider" width="74%"></p>

- Ten frequency bands (31 Hz–16 kHz) and adjustable dialogue enhancement.
- Live volume and audio delay, audio track and device selection.
- Stereo and multichannel PCM output options; bitstream passthrough where supported by hardware.
- Instant changes, simple Reset, no Apply button or unnecessary selector chevrons. Audio filtering is unavailable during passthrough.

### Playback controls and properties

<table>
<tr>
<td width="50%" valign="top"><img src="docs/images/main-menu.png" alt="Minimal five-item main menu" width="100%"><br><img src="docs/images/playback.png" alt="Playback menu with horizontal speed slider and 1.2x label" width="100%"></td>
<td width="50%" valign="top"><img src="docs/images/properties.png" alt="Properties pane with sample 4K resolution, file information, codecs, frame rate, bitrate and audio information" width="100%"></td>
</tr>
</table>

- Main Menu: Playback, Video, Audio, Subtitle and Tools.
- Horizontal speed slider with concise values such as 1x and 1.2x; zero pauses, and reverse playback is available for seekable local media.
- Tools provides Properties, Playlist and Menu access. Properties displays available file, video and audio metadata, including resolution, frame rate, codecs and bitrate.
- Right-click or Ctrl+M opens the menu; Escape, Backspace and Enter navigate panels.
- Pure-white, lightweight Montserrat subtitles with lower-bar positioning when applicable.
- Minimal midnight-blue styling throughout.

## Integrated Media Hub

Open files and folders, browse media, resume unfinished playback and organize current or saved playlists from one interface. PC and TV layouts are supported.

| Online video | Download manager |
| --- | --- |
| ![Online search, video quality selection and playback controls](docs/images/online.png) | ![Download queue with status, progress, and format selection](docs/images/downloads.png) |
| Search by keyword or paste a supported URL. Choose a source-dependent video quality, up to 4320p when available. | Manage authorized downloads, pause, retry, cancel and choose the output format. |

![Connected storage interface with sample account names](docs/images/storage.png)

Connect supported storage through the included rclone backend. Online and storage access depend on provider availability, credentials, supported formats and source restrictions. ZPLAY does not bypass DRM or access controls. Only download content you are authorized to save.

## Install ZPLAY 1.0.9

1. Download [ZPLAY_1.0.9_Setup_x64.exe](https://github.com/iLilong/ZPLAY/releases/download/v1.0.9/ZPLAY_1.0.9_Setup_x64.exe) from the [official latest release](https://github.com/iLilong/ZPLAY/releases/tag/v1.0.9).
2. Optionally verify the file using the [SHA-256 checksum](https://github.com/iLilong/ZPLAY/releases/download/v1.0.9/ZPLAY_1.0.9_Setup_x64.sha256).
3. Close any running ZPLAY instance and run the installer.

No separate mpv installation is required. The build bundles the native player and supporting command-line components. The installer preserves existing settings and history; manually changed files may require migration review.

The native Windows x64 build and installer workflow passed on 16 December 2026 ([verified build](https://github.com/iLilong/ZPLAY/actions/runs/49817138676)). The public GitHub release contains the exact checksum-verified installer from that run. The recommended native 1.0.9 source is tagged [v1.0.9](https://github.com/iLilong/ZPLAY/releases/tag/v1.0.9); the main branch retains the older native engine baseline with the cumulative UI layer.

## Under the hood

- Native Windows x64 executable and graphical installer.
- Pinned GPL mpv v0.42.0 engine; FFmpeg-based media decoding and GPU rendering.
- Local `zplay.conf`, bundled Lua controls and GPU shaders.
- yt-dlp, Deno, FFmpeg/FFprobe and rclone support the integrated services.
- Upstream components retain their respective licenses. Consult the license notices in the distribution.

Build and installer automation, source-level interaction tests and migration checks passed for 1.0.9. The [post-release verification report](docs/verification-1.0.9.md) documents successful native Windows PC/TV rendering, real local and public HTTPS playback, authorized downloading and authenticated WebDAV. The project owner additionally reports successful physical TV and hardware GPU output, and partial success with individual cloud-provider sign-ins (provider names not yet specified). These are user-reported field tests, not independent automated verification. The project owner also confirms successful YouTube playback on their device; the earlier hosted Windows YouTube probe returned a resolver error. Individual provider coverage and measured hardware-specific image/audio quality remain unverified.

---

If ZPLAY is useful to you, consider starring the repository and sharing suggestions through Issues.
