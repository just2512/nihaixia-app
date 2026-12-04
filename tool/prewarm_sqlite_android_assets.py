#!/usr/bin/env python3
"""Prewarm sqlite3 3.5.2 Android native assets without bypassing hook SHA checks.

Downloads each official binary from the immutable upstream release or HTTPS
mirrors, verifies the package-published byte size and SHA-256, and only then
writes the exact shared cache path consumed by package:sqlite3's build hook.
No dependency, package configuration, or source URL is changed.
"""
from __future__ import annotations

import argparse
import hashlib
import os
import re
import sys
import tempfile
import urllib.request
from dataclasses import dataclass
from pathlib import Path
from typing import Callable, Iterable


RELEASE_TAG = "sqlite3-3.5.2"
UPSTREAM_RELEASE = "https://github.com/simolus3/sqlite3.dart/releases/download"
UPSTREAM_API = "https://api.github.com/repos/simolus3/sqlite3.dart/releases/assets"


@dataclass(frozen=True)
class AssetSpec:
    architecture: str
    filename: str
    asset_id: int
    size_bytes: int
    sha256: str


ASSETS: dict[str, AssetSpec] = {
    "arm": AssetSpec(
        architecture="arm",
        filename="libsqlite3.arm.android.so",
        asset_id=521380060,
        size_bytes=1_872_620,
        sha256="a42fa9d0f5c006d30b000d4904bc497705191c5d7330b178618546004295bb49",
    ),
    "arm64": AssetSpec(
        architecture="arm64",
        filename="libsqlite3.arm64.android.so",
        asset_id=521380065,
        size_bytes=1_831_784,
        sha256="0c2d3bfc8c87abceb21ed72a4bb49964121c5fe1a8ef3848d83ba907d01b6161",
    ),
}


def _log(message: str) -> None:
    # Flush each candidate/result immediately; a failed download must show
    # which source stalled instead of appearing as a silent long-running job.
    print(message, flush=True)


class PrewarmError(RuntimeError):
    pass


def read_locked_sqlite_version(lock_file: Path) -> str:
    """Read only the sqlite3 package's version block in pubspec.lock."""
    try:
        lines = lock_file.read_text(encoding="utf-8").splitlines()
    except OSError as error:
        raise PrewarmError(f"Cannot read {lock_file}: {error}") from error

    for index, line in enumerate(lines):
        if line.strip() != "sqlite3:" or not line.startswith("  "):
            continue
        for candidate in lines[index + 1 :]:
            # Package entries are YAML siblings at two-space indentation;
            # nested metadata/fields are indented at least four spaces.
            if candidate.startswith("  ") and not candidate.startswith("    "):
                break
            if candidate and not candidate.startswith(" "):
                break
            match = re.match(r"""^\s+version:\s*["']?([^"'\s]+)""", candidate)
            if match:
                return match.group(1)
        raise PrewarmError("pubspec.lock contains sqlite3 but no locked version")
    raise PrewarmError("pubspec.lock does not contain the sqlite3 package")


def cache_path(project_root: Path, spec: AssetSpec) -> Path:
    """Match PrebuiltSqliteLibrary.dirname + Android's libsqlite3.so."""
    return (
        project_root
        / ".dart_tool"
        / "hooks_runner"
        / "shared"
        / "sqlite3"
        / "build"
        / f"download-{spec.sha256[:8]}"
        / "libsqlite3.so"
    )


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def file_matches_spec(path: Path, spec: AssetSpec) -> bool:
    if not path.is_file() or path.stat().st_size != spec.size_bytes:
        return False
    return sha256_file(path) == spec.sha256


def candidate_urls(spec: AssetSpec) -> list[tuple[str, bool]]:
    """Return ordered HTTPS sources; bool indicates GitHub API Accept header."""
    release_url = f"{UPSTREAM_RELEASE}/{RELEASE_TAG}/{spec.filename}"
    return [
        (f"{UPSTREAM_API}/{spec.asset_id}", True),
        (release_url, False),
        (f"https://ghfast.top/{release_url}", False),
        (f"https://gh-proxy.com/{release_url}", False),
        (f"https://ghproxy.net/{release_url}", False),
    ]


def download_one_verified_source(
    url: str,
    api_asset: bool,
    spec: AssetSpec,
    destination: Path,
    timeout: float,
) -> None:
    """Download once from one URL; verify before atomically replacing cache."""
    headers = {"User-Agent": f"nihaixia-sqlite-asset-prewarm/{RELEASE_TAG}"}
    if api_asset:
        headers["Accept"] = "application/octet-stream"
    request = urllib.request.Request(url, headers=headers)

    destination.parent.mkdir(parents=True, exist_ok=True)
    temporary_path: Path | None = None
    try:
        with tempfile.NamedTemporaryFile(
            mode="wb",
            prefix=f".{spec.filename}.",
            suffix=".download",
            dir=destination.parent,
            delete=False,
        ) as temporary:
            temporary_path = Path(temporary.name)
            digest = hashlib.sha256()
            byte_count = 0
            with urllib.request.urlopen(request, timeout=timeout) as response:
                content_length = response.headers.get("Content-Length")
                if content_length and int(content_length) != spec.size_bytes:
                    raise PrewarmError(
                        f"Unexpected Content-Length {content_length}; "
                        f"expected {spec.size_bytes}"
                    )
                while True:
                    chunk = response.read(128 * 1024)
                    if not chunk:
                        break
                    byte_count += len(chunk)
                    if byte_count > spec.size_bytes:
                        raise PrewarmError(
                            f"Download exceeded expected size {spec.size_bytes}"
                        )
                    digest.update(chunk)
                    temporary.write(chunk)
            temporary.flush()
            os.fsync(temporary.fileno())

        actual_sha = digest.hexdigest()
        if byte_count != spec.size_bytes:
            raise PrewarmError(
                f"Truncated asset: received {byte_count} bytes, "
                f"expected {spec.size_bytes}"
            )
        if actual_sha != spec.sha256:
            raise PrewarmError(
                f"SHA-256 mismatch: received {actual_sha}, expected {spec.sha256}"
            )
        os.replace(temporary_path, destination)
        temporary_path = None
    finally:
        if temporary_path is not None:
            temporary_path.unlink(missing_ok=True)


def prewarm_asset(
    project_root: Path,
    spec: AssetSpec,
    timeout: float,
    *,
    opener: Callable[..., None] = download_one_verified_source,
    output: Callable[[str], None] = _log,
) -> Path:
    destination = cache_path(project_root, spec)
    if file_matches_spec(destination, spec):
        output(
            f"CACHE HIT {spec.architecture}: {destination} "
            f"sha256={spec.sha256}"
        )
        return destination

    failures: list[str] = []
    for url, is_api in candidate_urls(spec):
        output(f"TRY {spec.architecture}: {url}")
        try:
            opener(url, is_api, spec, destination, timeout)
        except Exception as error:  # One attempt per source, then fail over.
            message = f"{type(error).__name__}: {error}"
            failures.append(f"{url} -> {message}")
            output(f"SOURCE FAILED {spec.architecture}: {message}")
            continue

        if not file_matches_spec(destination, spec):
            failures.append(f"{url} -> post-write verification failed")
            output(f"SOURCE REJECTED {spec.architecture}: post-write SHA check failed")
            continue

        output(
            f"PREWARM PASS {spec.architecture}: {destination} "
            f"bytes={spec.size_bytes} sha256={spec.sha256}"
        )
        return destination

    detail = "\n".join(f"  - {failure}" for failure in failures)
    raise PrewarmError(
        f"All verified sources failed for {spec.filename}. "
        "No unverified file was accepted into the hook cache.\n" + detail
    )


def prewarm(
    project_root: Path,
    architectures: Iterable[str],
    timeout: float = 90.0,
    *,
    opener: Callable[..., None] = download_one_verified_source,
    output: Callable[[str], None] = _log,
) -> list[Path]:
    version = read_locked_sqlite_version(project_root / "pubspec.lock")
    if version != "3.5.2":
        raise PrewarmError(
            f"Locked sqlite3 version is {version}, not 3.5.2. "
            "Update the pinned asset manifest and hashes before proceeding."
        )

    results = []
    for architecture in architectures:
        results.append(
            prewarm_asset(
                project_root,
                ASSETS[architecture],
                timeout,
                opener=opener,
                output=output,
            )
        )
    return results


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        description=(
            "Verify and prewarm immutable sqlite3 3.5.2 Android native assets. "
            "Default covers ARM32 and ARM64 for universal APK builds."
        )
    )
    parser.add_argument(
        "--project-root",
        type=Path,
        default=Path.cwd(),
        help="Flutter project root (default: current directory)",
    )
    parser.add_argument(
        "--architectures",
        nargs="+",
        choices=tuple(ASSETS),
        default=("arm", "arm64"),
        help="Android ABIs to prewarm (default: arm arm64)",
    )
    parser.add_argument(
        "--timeout",
        type=float,
        default=90.0,
        help="Per-source socket timeout in seconds (default: 90)",
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="Validate the lock and print URLs/cache destinations without downloading",
    )
    return parser


def main(argv: list[str] | None = None) -> int:
    args = build_parser().parse_args(argv)
    project_root = args.project_root.resolve()
    try:
        version = read_locked_sqlite_version(project_root / "pubspec.lock")
        if version != "3.5.2":
            raise PrewarmError(
                f"Locked sqlite3 version is {version}, not 3.5.2. "
                "Update the pinned asset manifest and hashes before proceeding."
            )
        if args.dry_run:
            for architecture in args.architectures:
                spec = ASSETS[architecture]
                print(
                    f"{architecture}: filename={spec.filename} "
                    f"bytes={spec.size_bytes} sha256={spec.sha256}"
                )
                print(f"cache={cache_path(project_root, spec)}")
                for url, _ in candidate_urls(spec):
                    print(f"source={url}")
            return 0

        prewarm(project_root, args.architectures, args.timeout)
        return 0
    except (PrewarmError, OSError, ValueError) as error:
        print(f"SQLITE ASSET PREWARM FAILED: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
