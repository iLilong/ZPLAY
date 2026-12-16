# Interface preview notes

The images in this directory are representative source-rendered UI previews, not photographs of the installed Windows executable.

The previews were generated using the actual cumulative 1.0.9 Lua renderers (`zplay_panels.lua`, `cinema_menu.lua` and `media_library.lua`), a small mock player API and ASS drawing adapter, and FFmpeg/libass with Montserrat fonts. All titles, paths, playback times, devices, stream results, storage rows and download progress are illustrative fixtures; they do not indicate live network connections or actual downloads. The personal greeting was shortened in the Home image. Narrow panels were cropped to their visible bounds for readability; the unused area of the mock player canvas was removed.

Thumbnails use the source UI's default placeholders because no actual user media is included. All sliders show sample values, not prescribed settings. The visual previews demonstrate the interface layout and controls; they do not establish denoising or enhancement quality, hardware performance, or actual Windows input behaviour.

The native Windows x64 build for 1.0.9 is independently verified by [GitHub Actions run 49817138676](https://github.com/iLilong/ZPLAY/actions/runs/49817138676).
