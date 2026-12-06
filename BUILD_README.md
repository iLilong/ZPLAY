# ZPLAY 1.0.1 — standalone Windows x64

Native ZPLAY now loads `zplay.conf` (including directory-specific config);
the editor opens the new filename. The graphical installer migrates settings
from the former ZPLAY config and updates only exact known defaults, with
backups. Custom values, profiles and history are preserved.

Default scalers: spline36 / bilinear / mitchell; interpolation remains off.
Optional Action Detail (`Ctrl+Alt+Shift+M`) toggles a bounded local single-frame
deblur approximation in the GPU renderer, without affecting source media.
It is not AI reconstruction and can't recover erased detail. Visual effect and
GPU cost need testing on the user's laptop.

The cumulative release applies narrow transformations to the SHA-verified
Update 57 runtime payload; all other UI, input and scripts remain unchanged.
The pinned GPL engine is mpv v0.42.0, commit
`b0841e8c4d156b8403dc1876c4cbd9011eb583f3`.

The single workflow compiles the native engine, proves that only zplay.conf is
loaded, verifies the package, and then builds/tests the graphical setup as a
standard Windows user. After all checks pass, download artifact
**ZPLAY-1.0.1-Setup-x64**, extract, and run **ZPLAY_Setup.exe** normally.
No Docker or MPV installation required on your computer.
