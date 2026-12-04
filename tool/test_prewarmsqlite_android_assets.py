from __future__ import annotations

import hashlib
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from prewarm_sqlite_android_assets import (
    ASSETS,
    AssetSpec,
    PrewarmError,
    cache_path,
    candidate_urls,
    download_one_verified_source,
    file_matches_spec,
    prewarm,
    prewarm_asset,
    read_locked_sqlite_version,
)


class SqliteAndroidAssetPrewarmTests(unittest.TestCase):
    def setUp(self) -> None:
        self.root = Path(tempfile.mkdtemp())
        (self.root / "pubspec.lock").write_text(
            'packages:\n  sqlite3:\n    dependency: transitive\n'
            '    description:\n      name: sqlite3\n'
            '    version: "3.5.2"\n  stack_trace:\n    version: "1.12.2"\n',
            encoding="utf-8",
        )

    def test_reads_only_the_sqlite3_lock_block(self) -> None:
        self.assertEqual(read_locked_sqlite_version(self.root / "pubspec.lock"), "3.5.2")

    def test_rejects_a_different_locked_version(self) -> None:
        path = self.root / "pubspec.lock"
        path.write_text(
            'packages:\n  sqlite3:\n    version: "3.5.3"\n',
            encoding="utf-8",
        )
        with self.assertRaisesRegex(PrewarmError, "not 3.5.2"):
            prewarm(self.root, ("arm",), opener=lambda *_: None)

    def test_does_not_borrow_version_from_the_next_package_block(self) -> None:
        path = self.root / "pubspec.lock"
        path.write_text(
            "packages:\n"
            "  sqlite3:\n"
            "    dependency: transitive\n"
            "  stack_trace:\n"
            "    version: 1.12.2\n",
            encoding="utf-8",
        )
        with self.assertRaisesRegex(PrewarmError, "no locked version"):
            read_locked_sqlite_version(path)

    def test_requires_sqlite3_entry_in_lockfile(self) -> None:
        path = self.root / "pubspec.lock"
        path.write_text("packages:\n  stack_trace:\n    version: 1.12.2\n", encoding="utf-8")
        with self.assertRaisesRegex(PrewarmError, "does not contain"):
            read_locked_sqlite_version(path)

    def test_arm_and_arm64_manifest_match_official_published_digests(self) -> None:
        self.assertEqual(
            ASSETS["arm"].sha256,
            "a42fa9d0f5c006d30b000d4904bc497705191c5d7330b178618546004295bb49",
        )
        self.assertEqual(
            ASSETS["arm64"].sha256,
            "0c2d3bfc8c87abceb21ed72a4bb49964121c5fe1a8ef3848d83ba907d01b6161",
        )
        self.assertEqual(ASSETS["arm"].asset_id, 521380060)
        self.assertEqual(ASSETS["arm64"].asset_id, 521380065)

    def test_cache_paths_match_sqlite3_hook_hash_directories(self) -> None:
        self.assertEqual(
            cache_path(self.root, ASSETS["arm"]).relative_to(self.root).as_posix(),
            ".dart_tool/hooks_runner/shared/sqlite3/build/"
            "download-a42fa9d0/libsqlite3.so",
        )
        self.assertEqual(
            cache_path(self.root, ASSETS["arm64"]).relative_to(self.root).as_posix(),
            ".dart_tool/hooks_runner/shared/sqlite3/build/"
            "download-0c2d3bfc/libsqlite3.so",
        )

    def test_cache_verification_requires_exact_size_and_sha256(self) -> None:
        payload = b"data"
        spec = AssetSpec(
            architecture="test",
            filename="asset.bin",
            asset_id=1,
            size_bytes=len(payload),
            sha256=hashlib.sha256(payload).hexdigest(),
        )
        path = self.root / "asset.bin"
        path.write_bytes(payload)
        self.assertTrue(file_matches_spec(path, spec))
        path.write_bytes(b"bad!")
        self.assertFalse(file_matches_spec(path, spec))
        path.write_bytes(b"data-extra")
        self.assertFalse(file_matches_spec(path, spec))

    def test_candidate_order_starts_with_api_then_release_and_https_mirrors(self) -> None:
        urls = candidate_urls(ASSETS["arm"])
        self.assertEqual(
            urls[0],
            (
                "https://api.github.com/repos/simolus3/sqlite3.dart/releases/assets/521380060",
                True,
            ),
        )
        self.assertIn(
            "https://github.com/simolus3/sqlite3.dart/releases/download/"
            "sqlite3-3.5.2/libsqlite3.arm.android.so",
            [url for url, _ in urls],
        )
        self.assertTrue(all(url.startswith("https://") for url, _ in urls))
        self.assertEqual(len(urls), 5)

    def test_prewarm_uses_a_valid_existing_cache_without_network(self) -> None:
        payload = b"cache-ok"
        spec = AssetSpec(
            architecture="test",
            filename="asset.bin",
            asset_id=7,
            size_bytes=len(payload),
            sha256=hashlib.sha256(payload).hexdigest(),
        )
        target = cache_path(self.root, spec)
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(payload)
        calls = []

        def forbidden_network(*_args):
            calls.append(True)
            raise AssertionError("Valid cache must not access the network")

        result = prewarm_asset(
            self.root,
            spec,
            timeout=1,
            opener=forbidden_network,
            output=lambda _: None,
        )
        self.assertEqual(result, target)
        self.assertEqual(calls, [])

    def test_failed_first_source_falls_back_to_second_verified_source(self) -> None:
        payload = b"verified"
        spec = AssetSpec(
            architecture="test",
            filename="asset.bin",
            asset_id=7,
            size_bytes=len(payload),
            sha256=hashlib.sha256(payload).hexdigest(),
        )
        calls = []

        def opener(url, _api, _spec, destination, _timeout):
            calls.append(url)
            if len(calls) == 1:
                raise ConnectionError("first source closed")
            destination.parent.mkdir(parents=True, exist_ok=True)
            destination.write_bytes(payload)

        result = prewarm_asset(
            self.root,
            spec,
            timeout=1,
            opener=opener,
            output=lambda _: None,
        )
        self.assertEqual(len(calls), 2)
        self.assertTrue(file_matches_spec(result, spec))

    def test_truncated_download_removes_temporary_file_and_never_seeds_cache(self) -> None:
        remaining = b"short"
        spec = AssetSpec(
            architecture="test",
            filename="asset.bin",
            asset_id=7,
            size_bytes=8,
            sha256=hashlib.sha256(b"verified").hexdigest(),
        )
        target = self.root / "cache" / "libsqlite3.so"

        class TruncatedResponse:
            headers = {"Content-Length": str(spec.size_bytes)}

            def __enter__(self):
                return self

            def __exit__(self, *_args):
                return False

            def read(self, _size=-1):
                nonlocal remaining
                if remaining:
                    data, remaining = remaining, b""
                    return data
                return b""

        with patch(
            "prewarm_sqlite_android_assets.urllib.request.urlopen",
            return_value=TruncatedResponse(),
        ):
            with self.assertRaisesRegex(PrewarmError, "Truncated asset"):
                download_one_verified_source(
                    "https://example.invalid/asset",
                    False,
                    spec,
                    target,
                    1,
                )

        self.assertFalse(target.exists())
        self.assertEqual(list(target.parent.glob("*.download")), [])

    def test_partial_or_wrong_bytes_are_not_accepted(self) -> None:
        spec = AssetSpec(
            architecture="test",
            filename="asset.bin",
            asset_id=7,
            size_bytes=8,
            sha256=hashlib.sha256(b"verified").hexdigest(),
        )
        target = cache_path(self.root, spec)
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(b"partial")
        self.assertFalse(file_matches_spec(target, spec))

    def test_failed_sources_leave_no_unverified_cache_file(self) -> None:
        spec = AssetSpec(
            architecture="test",
            filename="asset.bin",
            asset_id=7,
            size_bytes=8,
            sha256=hashlib.sha256(b"verified").hexdigest(),
        )
        calls = []

        def failed_source(url, _api, _spec, _destination, _timeout):
            calls.append(url)
            raise ConnectionError("connection closed")

        with self.assertRaisesRegex(PrewarmError, "All verified sources failed"):
            prewarm_asset(
                self.root,
                spec,
                timeout=1,
                opener=failed_source,
                output=lambda _: None,
            )
        self.assertEqual(len(calls), 5)
        self.assertFalse(cache_path(self.root, spec).exists())


if __name__ == "__main__":
    unittest.main()
