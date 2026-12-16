# ZPLAY 1.0.2 — standalone Windows x64

Native ZPLAY now loads `zplay.conf` (including directory-specific config);
the editor opens the new filename. The graphical installer migrates settings
from the former ZPLAY config and updates only exact known defaults, with
backups. Custom values, profiles and history are preserved.

Default scalers: spline36 / bilinear / mitchell; interpolation remains off.
Optional Action Detail (`Ctrl+Alt+Shift+M`) toggles a bounded local single-frame
deblur approximation in the GPU renderer, without affecting source media.
It is not AI reconstruction and can't recover erased detail. Visual effect and
GPU cost need testing on the user's laptop.

Online playback: use the always-visible Home link or More > link icon.
Ctrl+U opens the clean Montserrat Thin URL panel; Ctrl+V inserts the clipboard.
Quality caps: Best/2160p/1440p/1080p/720p/480p/360p/240p. Source-dependent;
the current stream is reloaded at the previous position when seekable.
The Windows package includes hash-pinned yt-dlp and Deno with their licenses.
These are separate upstream components, not original MPV installations.
Public site availability, sign-in restrictions and live rendition availability
are outside the player's control; visual and real-site playback testing remain
necessary.

The cumulative release applies narrow transformations to the SHA-verified
Update 57 runtime payload; all other UI, input and scripts remain unchanged.
The pinned GPL engine is mpv v0.42.0, commit
`b0841e8c4d156b8403dc1876c4cbd9011eb583f3`.

The single workflow compiles the native engine, proves that only zplay.conf is
loaded, verifies the package, and then builds/tests the graphical setup as a
standard Windows user. After all checks pass, download artifact
**ZPLAY-1.0.2-Setup-x64**, extract, and run **ZPLAY_Setup.exe** normally.
No Docker or MPV installation required on your computer.


## Cumulative UI/configuration 1.0.9 (16 December 2026)

The native engine remains 1.0.2. The source layer in `cumulative-ui/`
consolidates the later media hub/download/storage and picture/audio/menu
updates. Its manifest checks the exact prior runtime and every replacement
file. The native Lua test step now also tests the cumulative Hub, Playback
slider, main menu and Video/Audio panels with a mocked player API.

See [cumulative UI notes](cumulative-ui/README.md) for details, verification
limits and installer migration behaviour. The native build artifact name
is intentionally unchanged; verify the workflow run and installed
`ZPLAY-UI-VERSION.txt`.
