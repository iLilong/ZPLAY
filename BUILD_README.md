# ZPLAY 1.0.0 — private Windows build

This is a standalone GPL-licensed fork of mpv, pinned to upstream commit
`b0841e8c4d156b8403dc1876c4cbd9011eb583f3` (v0.42.0).
The source patch contains the native product-identity changes, approved icon,
independent application/registry paths, and build modifications. Runtime
installer payload is the approved Update 57 configuration and UI, not any
personal MPV configuration, media files, or user history.

The GitHub Actions workflow clones the pinned engine, applies the patch,
builds a Windows x64 executable, then checks product name, native executable
metadata, SHA256 and startup on Windows. On success download the
**ZPLAY-1.0.0-Windows-x64** workflow artifact, extract and run
`INSTALL_ZPLAY.cmd`. Keep your old MPV until actual playback and migration
have been tested on your computer. No Docker is needed on your computer.
