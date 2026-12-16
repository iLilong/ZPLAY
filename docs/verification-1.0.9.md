# ZPLAY 1.0.9 — post-release verification

**16 December 2026 · Native Windows x64 1.0.9 · Published release**

- [Official release](https://github.com/iLilong/ZPLAY/releases/tag/v1.0.9)
- [Original successful native build and installer lifecycle tests](https://github.com/iLilong/ZPLAY/actions/runs/49817138676)
- [Successful post-release Windows integration verification](https://github.com/iLilong/ZPLAY/actions/runs/49833622780)
- [Verification evidence ZIP (Actions artifact; temporary)](https://github.com/iLilong/ZPLAY/actions/runs/49833622780/artifacts/17016472035)
- [Machine-readable results](verification/results.json)

The verification uses the **existing released installer and original native executable**, not a modified or rebuilt version. The public installer matches its SHA-256 receipt and the original runtime matches the native build receipt.

| Test | Result | Evidence |
| --- | --- | --- |
| Installer, repair, migration and uninstall | PASS | Original successful standard-user installer workflow |
| Published installer and native executable integrity | PASS | Both SHA-256 receipts verified |
| License and source inventory | PASS | GPL notice, source patch, upstream commit and listed bundled dependency license files present; not a legal compliance opinion |
| Local native playback | PASS | Decoded generated video and advancing playback clock |
| HTTP playback through Online Video | PASS | Native playback of controlled HTTP test media |
| Authorized download | PASS | Actual download queue completed; bundled FFprobe verified video in the downloaded MKV |
| Authenticated WebDAV browsing and streaming | PASS | Local password-protected WebDAV fixture rejected unauthenticated access, listed through rclone, and streamed through ZPLAY |
| Public HTTPS playback | PASS | MDN CC0 public sample played with advancing video clock |
| Windows PC / TV UI rendering | PASS | Actual native D3D11 WARP window screenshots; PC, TV, Video and Audio captured with distinct non-blank images |
| YouTube playback | USER-REPORTED PASS | The project owner confirms playback worked on their device on 16 December 2026. The earlier hosted Windows public-sample test returned a resolver error; its automated result is preserved. |
| Physical TV and hardware GPU output | USER-REPORTED PASS | Project owner reports successful physical TV and hardware GPU output on 16 December 2026. Device/GPU model, HDMI details and measured performance were not supplied; independent hosted testing remains virtual. |
| Individual cloud-provider sign-ins | PARTIAL — USER-REPORTED PASS | Project owner reports that some individual provider sign-ins passed. Provider names and test scope were not supplied; no universal-provider claim. Hosted testing used only a controlled authenticated WebDAV fixture. |

**Field-test update:** The three user-reported statuses above are distinct from the [original automated test results](verification/results.json), which remain unchanged. Specific hardware models and cloud providers have not yet been identified.

## Native Windows captures

These are unmodified screenshots of the native test runner at 1024×576 with synthetic color bars, captured after opening the shipped live panels. Settings continue below the viewport in the scrollable panels. They complement—not replace—the full-layout source-rendered showcase. The same run produced PC Hub and fullscreen TV Hub screenshots (available in the Actions evidence archive).

![Native Windows Video panel with synthetic playback test fixture](verification/video-panel.png)

![Native Windows Audio panel with synthetic playback test fixture](verification/audio-panel.png)

The report makes no claim of measured improvement in picture quality, HDMI audio quality, or universal streaming/provider support. Source availability, authorization and DRM restrictions still apply; this testing does not bypass those restrictions. Customized scripts may require manual migration.
