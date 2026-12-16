# ZPLAY — cumulative UI 1.0.9

Native Windows x64 engine 1.0.2 remains unchanged. This source update consolidates the 1.0.3–1.0.8 media hub, downloads/storage, typography and playback updates and the 16 December picture/audio/menu fixes:

- Vivid, Standard, Cinema and Professional picture presets with V3 adaptive SDR grain reduction, balanced colour, sharpness and vibrance; HDR/unknown source bypass.
- Audio Mode: Standard, Cinema, Music and Dialogue; grouped controls, direct unmarked Volume slider, live adjustment and Reset.
- Main Menu: Playback, Video, Audio, Subtitle, Tools. No three-dot overflow or footer; right-click or Ctrl+M. Tools includes Properties, Playlist and Menu.
- Playback: single horizontal speed slider, clean 1x/1.2x labels, pause at zero and reverse for seekable local media.
- Video: no Rendering quality row, Apply or selector chevrons; hardware decoding remains. Both settings panels support Escape, Backspace and Enter.
- Shared UI typography and pure-white ExtraLight subtitles. Default size 50; lower bar where available.

The existing native engine, original payload and pinned resolver are not altered. The packaged configuration is hash-checked against the verified 1.0.2 baseline. Existing zplay.conf, media, history and custom settings are preserved; existing managed scripts are replaced only when they match a known baseline, with backups. An unrecognized script causes known-script replacement to be skipped.

This is a source/configuration update. GitHub Actions must finish the Windows build and installer tests before distributing any executable. Visual playback, actual GPU denoising, service availability, and real Windows input still require testing on the installed player. Native installer and artifacts retain the 1.0.2 engine version.

For Windows, obtain the latest successful GitHub Actions artifact **ZPLAY-1.0.2-Setup-x64** from the run containing this update. Extract it and run `ZPLAY_Setup.exe` with ZPLAY closed. The native version inside that artifact is still 1.0.2; the installed folder's `ZPLAY-UI-VERSION.txt` identifies cumulative UI 1.0.9. Do not install a failed or older workflow artifact expecting the new UI. Existing manually modified script/config files may need the separate targeted patches instead of automatic replacement. The packaged fonts include Montserrat Thin and Light; ExtraLight subtitle rendering requires that font to be available to the renderer.

