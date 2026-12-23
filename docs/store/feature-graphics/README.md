# Google Play feature graphic

`ostinato-play-feature-2.0.png`: 1024 x 500, 24-bit PNG without alpha.
SHA-256 `0dfd68bec1a9c81049ee001b505f8e5df3341a908a8acb19eddfef1797ac4bd8`.

- Made on 2026-12-23 by Yula Lab in a Claude Code session: the drawing code was written with Claude, the picture is what that code draws.
- Tool: `tool/play_feature_graphic_test.dart` in this repository, run with Flutter 3.47.5 (engine `ab598368592d`) on macOS (Apple silicon). No image model, no photo, no picture file as input.
- Written with `OSTINATO_WRITE_PLAY_GRAPHIC=1 flutter test tool/play_feature_graphic_test.dart`.
- Checked with the same command without the variable: it draws again and compares byte for byte. Three runs on the same Mac gave the same file. Another Flutter version or system may smooth edges differently; that was not tried. The check is not part of CI.

| Part | Source |
|---|---|
| Rounded square with the peach, lilac and mint gradient | the library mark of the app, drawn by code: colours `OstinatoColors.brandSpectrum`, form as in `lib/app/screens/library_screen.dart` |
| Background, lines and text colours | the app's dark palette, `lib/app/app_theme.dart` |
| Moving tab with the notes | the app's own widget `PracticeTabStrip`, not a screenshot |
| Notes and title in it | lesson `gtr-s2-m09-11`, "A minor pentatonic, open position": Ostinato's own exercise, no borrowed work |
| Coloured marks | the app's mark shapes, colours and names. **Example marks set in the script**, not a measured performance |
| Frame around the tab | drawn for the picture; the app's practice screen has more around the tab |
| "Guitar and ear training. It listens as you play." | words of the Play short description in `docs/store/listing.json` (2.0 draft) |
| Letters | Hanken Grotesk, copyright 2022 The Hanken Grotesk Project Authors, and IBM Plex Mono, copyright 2017 IBM Corp.; both SIL Open Font License 1.1, texts in `assets/fonts/OFL-HankenGrotesk.txt` and `assets/fonts/OFL-IBMPlexMono.txt` |

The app icon is not in the picture, because an image model made its design ([icon record](../../design/icon/approved-2026-10-16/README.md)).

The picture before this one (`ostinato-play-feature-1024x500.png`, added in `606bacdc` on 2026-09-25) had no recorded tool or author. Both stay unknown. It was taken out of this folder on 2026-12-23.

This picture was not uploaded to any store.
