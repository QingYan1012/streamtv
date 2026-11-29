#!/usr/bin/env python3
"""StreamTV source checker & aggregator for GitHub Actions / local runs.

Fetches M3U playlists from sources/upstream.txt (plus existing sources/cn-main.m3u),
concurrently probes stream URLs (HTTP 2xx, non-empty, M3U8 sanity, TS null-packet
detection), deduplicates, sorts by latency, caps routes per channel, and writes
sources/cn-main.m3u + sources/manifest.json.
"""

from __future__ import annotations

import argparse
import concurrent.futures
import datetime as dt
import json
import re
import time
import urllib.error
import urllib.request
from dataclasses import dataclass
from pathlib import Path

USER_AGENT = "StreamTV-SourceChecker/1.0"
TS_PACKET_SIZE = 188
TS_SYNC_BYTE = 0x47
TS_NULL_PID = 0x1FFF
DEFAULT_MAX_PER_CHANNEL = 4
DEFAULT_TIMEOUT = 8.0
DEFAULT_WORKERS = 16


@dataclass
class ChannelEntry:
    extinf: str
    name: str
    url: str
    extra_lines: list[str]
    latency_ms: int | None = None


def normalize_name(name: str) -> str:
    cleaned = re.sub(
        r"\b(8k|4k|uhd|fhd|full ?hd|hd|sd|2160p|1080p|1080i|720p|576p|480p|360p|240p)\b",
        " ",
        name,
        flags=re.IGNORECASE,
    )
    cleaned = re.sub(r"(超高清|全高清|超蓝光|蓝光|超清|标清|高清|极清|原画)", " ", cleaned)
    return re.sub(r"[\s\-_.()\[\]]+", "", cleaned.lower()) or name.strip().lower()


def parse_m3u(text: str) -> list[ChannelEntry]:
    entries: list[ChannelEntry] = []
    pending_extinf: str | None = None
    extras: list[str] = []
    for raw in text.splitlines():
        line = raw.strip()
        if not line:
            continue
        if line.startswith("#EXTINF"):
            pending_extinf = line
            extras = []
        elif line.startswith("#"):
            if pending_extinf is not None:
                extras.append(line)
        else:
            if pending_extinf is not None:
                name = pending_extinf.split(",", 1)[-1].strip() or line
                entries.append(ChannelEntry(pending_extinf, name, line, extras))
                pending_extinf = None
                extras = []
    return entries


def fetch_text(url: str, timeout: float = 15.0) -> str:
    req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        raw = resp.read()
    try:
        return raw.decode("utf-8")
    except UnicodeDecodeError:
        return raw.decode("gbk", errors="replace")


def has_non_null_ts_packet(data: bytes) -> bool:
    idx = data.find(bytes([TS_SYNC_BYTE]))
    if idx < 0:
        return True
    checked = 0
    while idx + TS_PACKET_SIZE <= len(data) and checked < 16:
        if data[idx] != TS_SYNC_BYTE:
            idx = data.find(bytes([TS_SYNC_BYTE]), idx + 1)
            if idx < 0:
                break
            continue
        pid = ((data[idx + 1] & 0x1F) << 8) | data[idx + 2]
        if pid != TS_NULL_PID:
            return True
        checked += 1
        idx += TS_PACKET_SIZE
    return checked == 0


def probe_stream(entry: ChannelEntry, timeout: float) -> tuple[ChannelEntry, bool]:
    if not entry.url.startswith(("http://", "https://")):
        return entry, False
    started = time.monotonic()
    req = urllib.request.Request(entry.url, headers={"User-Agent": USER_AGENT})
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            if not (200 <= resp.status < 300):
                return entry, False
            chunk = resp.read(32768)
            if not chunk:
                return entry, False
            content_type = (resp.headers.get("Content-Type") or "").lower()
            if "html" in content_type and b"#EXTM3U" not in chunk:
                return entry, False
            if b"#EXTM3U" in chunk:
                text = chunk.decode("utf-8", errors="ignore")
                if "#EXTINF" not in text and ".ts" not in text and ".m3u8" not in text and "http" not in text:
                    return entry, False
            elif not has_non_null_ts_packet(chunk):
                return entry, False
            entry.latency_ms = int((time.monotonic() - started) * 1000)
            return entry, True
    except (urllib.error.URLError, TimeoutError, OSError, ValueError):
        return entry, False


def render_m3u(entries: list[ChannelEntry], sub_url: str | None) -> str:
    lines = ["#EXTM3U"]
    if sub_url:
        lines.append(f'#EXT-X-SUB-URL="{sub_url}"')
    for entry in entries:
        lines.append(entry.extinf)
        lines.extend(entry.extra_lines)
        lines.append(entry.url)
    return "\n".join(lines) + "\n"


def main() -> int:
    parser = argparse.ArgumentParser(description="Probe and clean StreamTV M3U sources.")
    parser.add_argument("--sources-dir", default="sources", help="Path to sources directory")
    parser.add_argument("--extra-dir", default=None, help="Optional extra directory of .m3u files to merge")
    parser.add_argument("--merge-only", action="store_true", help="Merge and deduplicate without probing/culling")
    parser.add_argument("--repo", default="OWNER/REPO", help="GitHub owner/repo for jsDelivr mirror header")
    parser.add_argument("--branch", default="main", help="GitHub branch for jsDelivr mirror header")
    parser.add_argument("--timeout", type=float, default=DEFAULT_TIMEOUT)
    parser.add_argument("--workers", type=int, default=DEFAULT_WORKERS)
    parser.add_argument("--max-per-channel", type=int, default=DEFAULT_MAX_PER_CHANNEL)
    args = parser.parse_args()

    sources_dir = Path(args.sources_dir)
    upstream_file = sources_dir / "upstream.txt"
    main_m3u = sources_dir / "cn-main.m3u"
    local_m3u = sources_dir / "cn-local.m3u"
    manifest_file = sources_dir / "manifest.json"

    raw_entries: list[ChannelEntry] = []
    if main_m3u.exists():
        raw_entries.extend(parse_m3u(main_m3u.read_text(encoding="utf-8", errors="replace")))

    if args.extra_dir:
        extra_path = Path(args.extra_dir)
        if extra_path.exists():
            for m3u_file in sorted(extra_path.glob("*.m3u")):
                raw_entries.extend(parse_m3u(m3u_file.read_text(encoding="utf-8", errors="replace")))

    if not args.merge_only and upstream_file.exists():
        for line in upstream_file.read_text(encoding="utf-8", errors="replace").splitlines():
            url = line.strip()
            if not url or url.startswith("#"):
                continue
            try:
                raw_entries.extend(parse_m3u(fetch_text(url)))
            except Exception as exc:  # noqa: BLE001
                print(f"[warn] failed to fetch upstream {url}: {exc}")

    # Deduplicate by URL before probing.
    seen_urls: set[str] = set()
    unique_entries: list[ChannelEntry] = []
    for entry in raw_entries:
        if entry.url not in seen_urls:
            seen_urls.add(entry.url)
            unique_entries.append(entry)

    if args.merge_only:
        healthy = unique_entries
    else:
        healthy = []
        if unique_entries:
            with concurrent.futures.ThreadPoolExecutor(max_workers=args.workers) as pool:
                futures = [pool.submit(probe_stream, entry, args.timeout) for entry in unique_entries]
                for fut in concurrent.futures.as_completed(futures):
                    entry, ok = fut.result()
                    if ok:
                        healthy.append(entry)

    # Group by normalized channel name, sort by latency, keep top N routes per channel.
    grouped: dict[str, list[ChannelEntry]] = {}
    for entry in healthy:
        grouped.setdefault(normalize_name(entry.name), []).append(entry)

    final_entries: list[ChannelEntry] = []
    for key in sorted(grouped.keys()):
        routes = sorted(grouped[key], key=lambda e: e.latency_ms if e.latency_ms is not None else 999999)
        final_entries.extend(routes[: args.max_per_channel])

    sub_url = f"https://cdn.jsdelivr.net/gh/{args.repo}@{args.branch}/sources/cn-main.m3u"
    main_m3u.write_text(render_m3u(final_entries, sub_url=sub_url), encoding="utf-8")

    local_count = len(parse_m3u(local_m3u.read_text(encoding="utf-8", errors="replace"))) if local_m3u.exists() else 0
    manifest = {
        "updated_at": dt.datetime.now(dt.timezone.utc).isoformat(),
        "files": {
            "cn-main.m3u": {
                "checked": len(unique_entries),
                "healthy": len(healthy),
                "published": len(final_entries),
                "channels": len(grouped),
            },
            "cn-local.m3u": {
                "published": local_count,
                "note": "region-locked routes preserved without overseas culling",
            },
        },
    }
    manifest_file.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"checked={len(unique_entries)} healthy={len(healthy)} published={len(final_entries)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
