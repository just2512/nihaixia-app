# LOCAL-SQLITE-NATIVE-ASSET-PREWARM-20261204 — Find N2 TRACE build reliability

> Status: IN_PROGRESS / verified prewarm tool and CI integration implemented; exact-HEAD CI pending
> Owner: Remote (download/cache tooling, workflow integration, tests, DEP5/Fork inventory and PR)
> Baseline: master f424516af96f194c73acbf35095afd7f2166c66d
> User-reported failure: sqlite3 3.5.2 native-assets hook closed while downloading libsqlite3.arm.android.so from GitHub release-assets.

## 1. Root cause and exact asset identity

The failure is in the sqlite3 package native-assets download phase, not in the EmbeddingDeviceTraceTest source, instrumentation runner, AndroidX test dependencies, SHA validation or phone.

The filename identifies the arm (32-bit ARM) target architecture. It does not mean the Find N2 itself is 32-bit. A universal Android build can request both arm and arm64 assets; an arm64-only build should request only arm64.

The immutable upstream sqlite3-3.5.2 release publishes:
- ARM: libsqlite3.arm.android.so, asset id 521380060, 1,872,620 bytes, SHA-256 a42fa9d0f5c006d30b000d4904bc497705191c5d7330b178618546004295bb49.
- ARM64: libsqlite3.arm64.android.so, asset id 521380065, 1,831,784 bytes, SHA-256 0c2d3bfc8c87abceb21ed72a4bb49964121c5fe1a8ef3848d83ba907d01b6161.

These names, byte sizes and digests come from the upstream sqlite3 3.5.2 package source/release. The package hook derives its shared-cache directory from the first eight SHA characters and stores the downloaded binary as libsqlite3.so inside that ABI-specific directory. It rechecks the same SHA before reusing the cache.

## 2. Implementation

- tool/prewarm_sqlite_android_assets.py reads the exact locked sqlite3 version from pubspec.lock and refuses versions other than 3.5.2 until the manifest is deliberately updated.
- It supports arm and arm64 independently; default is both, covering universal APK builds.
- It tries the official GitHub release asset API, immutable release URL and three HTTPS mirrors. Each source is attempted once per run; it does not loop blind retries against a failing URL.
- It checks both exact byte length and SHA-256 before atomically installing the asset at the hook's exact shared cache path.
- Existing cache entries are treated as a hit only when both size and SHA match. Partial files, incorrect digests and HTML/error responses are never accepted.
- No pubspec dependency, package version, hook URL pattern, native binary, checksum or test is bypassed or modified.

## 3. Local Find N2 TRACE preparation

From the Flutter project root, after flutter pub get --enforce-lockfile and before the Android build:

    python tool/prewarm_sqlite_android_assets.py --architectures arm arm64

For an explicitly arm64-only build:

    python tool/prewarm_sqlite_android_assets.py --architectures arm64

Do not run flutter clean after prewarming, because it may remove .dart_tool cache output. Do not modify the model/test wiring to work around an asset download failure. Continue with the original instrumentation build/install/am instrument procedure after the verified cache is in place.

## 4. CI integration

The same script replaces duplicate Android prewarm shell blocks in the Branch validation and Android arm64 workflow jobs. This ensures CI and Local use one source list, one locked-version guard, one manifest and one verification rule. The separate Linux x64 host asset prewarm remains unchanged.

## 5. Acceptance

- Current PR baseline after rebase: master@f424516af96f194c73acbf35095afd7f2166c66d (post-#696 Stage 7 chunker merge).

- Python unit tests must pass without network access.
- Dry run must resolve the two exact hook cache paths from the current pubspec.lock.
- On CI, the prewarm step must report exact size and digest for each requested ABI before Flutter static analysis / Android instrumentation APK compile.
- Fork License and the full five required PR gates must pass on the final SHA.
- Find N2 TRACE remains UNKNOWN until Local runs the real instrumentation APKs and supplies the six raw TRACE records. A successful cache prewarm is not device TRACE evidence.
