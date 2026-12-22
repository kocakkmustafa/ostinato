# Video player permit fork: upstream notices

These four source trees are local copies of the pinned Flutter packages
`video_player` 2.11.1, `video_player_android` 2.12.2,
`video_player_avfoundation` 2.12.0, and `video_player_platform_interface`
6.9.0. Each package retains its upstream `LICENSE`, `AUTHORS`, and source
copyright headers. The upstream license is the BSD 3-Clause license,
Copyright 2013 The Flutter Authors. No separate upstream `NOTICE` or
`COPYING` file was present in the four pinned cache trees.

`UPSTREAM-SHA256.json` lists every original relative file path, byte count,
and SHA-256 before local changes. Its source is the existing local pub cache;
this fork does not alter the cache. The hosted archive hashes in
`pubspec.lock` identify a different artifact and are not substituted for
extracted source hashes. Local changes must be reviewed separately from this
upstream inventory.

This directory is not a production video acceptance claim. The normal lesson
media slot and native video admission flag remain disabled pending native
permit, build, and device verification.

## Canonical source integration · 2026-10-02

The native/audio integration is based on canonical Ostinato
`1de443d7a8216574232bde2620c19d359be65df0` and the isolated V2a source.
The V2 source receipt is
`5910a130fcfdb4702046c1048b65234575de6735ccb393572245f25b394ffa60`.
All 947 V2a source paths were rehashed before copying; 945 match that receipt.
The two V2a test-harness changes are `native_video_exact_ack_channel_test.dart`
(`44360f4a0f66f2c369d04aed5055f81adf67c44a2051d967985e5a2c446f6e34`)
and `practice_video_exact_retired_ack_test.dart`
(`0f79bae53cb8748f54e19cbf658b7cdd2d9ecfd5a5c8d8ef727e5d7ae26d50a5`).

This directory imports all 328 V2a fork source files, including
`FVPTrackedInstanceChannels.m` and `FVPTrackedInstanceChannels.h`.
The older prototype archive contained 326 files and lacks those two files.
`UPSTREAM-SHA256.json` remains the original upstream inventory; it is not a
digest of this modified fork.

The V15a source receipt is
`a02f05f818a4c62b398ceb9b71766a16917e22b68ca019a271b16e64c4401e00`.
Its malformed-local-file error regression and timing-compatible helper were
added to `VideoPermitBridgeTests.swift`, preserving V2a's exact native close
regression and product `closeExactPlayer` API. The resulting source declares
41 distinct Swift Testing methods. No V15a product file replaced V2a source.

The V1b source receipt is
`5caa7fc256e5a38c5c59e833328d644b29506b440c8390d3490d300aa73085d9`.
Its app channel/vendor integration test and JVM test-harness dependency changes
are carried separately. App and vendor Android production files match V2a.

This integration has source-byte checks only. Historical standalone plugin,
Robolectric, and Dart results do not validate the combined canonical app.
Practice acquisition, native video admission, and shipping media remain closed.

## Android local-file-only asset factory · 2026-12-03 (OST-095)

`VideoPlayerPlugin.java` (`video_player_android`): the shared predicate
`isLocalFilePath` (absolute path starting with a single `/`, no NUL) now guards
both the live `createForPlatformView` gate (behavior unchanged) and
`videoAssetWithOptions`, which previously opened `asset:`, `rtsp:` and remote
URLs and has no caller. It now throws `IllegalArgumentException` for any
non-local-file URI and otherwise returns `LocalVideoAsset`. This is defence in
depth, not a reachable hole closed. `UPSTREAM-SHA256.json` is unchanged. The
JVM tests were added in `VideoPlayerPluginTest.java` (three tests). They ran
locally on 2026-12-04 together with the other vendored JVM tests once the test
dependency was raised (OST-249, below): 130/130 passed, and the two asset
factory tests fail against the previous `videoAssetWithOptions`.
After this change `VideoPlayerPlugin.java` no longer matches the V2a Android
production file stated above; the difference is only this patch.

OST-249 · 2026-12-03: `video_player_android-2.12.2/android/build.gradle.kts`
raises the test-only dependency `org.robolectric:robolectric` from 4.16 to 4.17
(MIT; first release supporting SDK 37) so the vendored JVM unit tests compile
against the SDK 37 `android.jar` (`cannot access FingerprintManager`). It is a
`testImplementation` dependency: it does not enter the shipped package, and
`compileSdk` is unchanged. `UPSTREAM-SHA256.json` stays the original upstream
inventory; this file now differs from it intentionally.

OST-257 · 2026-12-04: test-only fixes in two vendored JVM tests so they match
what the production code does (no product file changes, no test removed,
skipped or ignored). `PlatformVideoViewTest.java`: three tests that dispose the
view now install a holder with a surface (`installHolder`), because Robolectric's
`FakeSurfaceHolder.getSurface()` returns null in 4.16 and 4.17 and the view's
dispose path fails closed on a null surface on purpose.
`VideoPlayerPluginTest.java` (`fencedClaimIsDeniedBeforeEventBindingOrExoCreation`):
`never(... any())` also matched the null handler of the cleanup's unbind; it is
now `never(... notNull())` plus a positive `isNull()` check. Both files now
differ from `UPSTREAM-SHA256.json` intentionally.

## Package tests run by hand · 2026-12-22 (O2-016-T1)

No CI job runs these. Unchanged upstream copies are green with the same local
tools (Dart 225 passed, 1 skipped), so every red test in the fork came from our
patch: 18 in `video_player_android`, 13 in `video_player_avfoundation`, and the
two controller test files of `video_player`, which did not compile. In the
simulator, eighteen Swift tests of `video_player_avfoundation` were red with
the permit refusal (the upstream Swift tests were not run).

- The Dart tests now state the permit contract: a refused call throws and
  reaches no native API; a permitted call keeps its upstream assertions, except
  two retry tests: a failed controller now needs a new one. No test was removed
  or skipped. New tests cover our own rules, among them the new
  file `video_player_platform_interface-6.9.0/test/video_permit_test.dart`.
  Breaking the Dart patch one line at a time (50 variants) turned the tests red
  every time.
- The iOS tests of players without a texture use the permitted path with a local
  file. Texture players are refused by our plugin, so their tests build the
  player class directly.
- One product fix in `video_player-2.11.1/lib/video_player.dart`: `VideoPlayer`
  read a private member of its controller and crashed with a controller that
  only implements `VideoPlayerController`. The platform that opened a player is
  now kept beside the class.

How to run. Dart: copy the four folders out of the repository, give each a
`pubspec_overrides.yaml` that points to its patched siblings, then
`flutter pub get`, `flutter analyze` and `flutter test` in each. Android: in
`android/`, `./gradlew :video_player_android:testDebugUnitTest` (130 tests, 39
of them ours). iOS: in a copy of `video_player_avfoundation-2.12.0/example`
next to the patched platform interface, scheme `Runner`, test target
`RunnerTests` on a simulator (92 tests, 47 of them ours). Result:
91 passed, 1 disabled by upstream as flaky.
The edited test files and `video_player.dart` differ from
`UPSTREAM-SHA256.json` intentionally.
