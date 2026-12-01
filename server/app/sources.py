"""Recognition of shared links.

Any public http(s) link is accepted: yt-dlp then says whether it can read
it, and gives the site name and the video id. For Instagram, the id can be
read from the address, which makes it possible to spot a duplicate before
even downloading.
"""

from __future__ import annotations

import ipaddress
import re
from dataclasses import dataclass
from urllib.parse import urlsplit

_URL_RE = re.compile(r"https?://[^\s<>\"']+", re.IGNORECASE)
_INSTAGRAM_HOSTS = {"instagram.com", "www.instagram.com", "m.instagram.com", "instagr.am"}
_MEDIA_KINDS = {"reel", "reels", "p", "tv"}
_CODE_RE = re.compile(r"^[A-Za-z0-9_-]{5,}$")
_HOST_PREFIXES = ("www.", "m.", "mobile.", "vm.", "vt.")
# Most common two-level suffixes, to name the site without a dependency.
_TWO_PART_SUFFIXES = {"co.uk", "com.au", "co.jp", "com.br", "co.kr", "com.tr", "co.in"}


@dataclass(frozen=True)
class SourceRef:
    source: str
    source_id: str | None
    url: str


def parse_url(text: str) -> SourceRef | None:
    """Returns the reference of the first supported link found in the text."""
    for match in _URL_RE.finditer(text or ""):
        url = match.group(0).rstrip(".,;)")
        host = (urlsplit(url).hostname or "").lower()
        if not _is_public_host(host):
            continue
        if host in _INSTAGRAM_HOSTS:
            ref = _parse_instagram(url)
            if ref is not None:
                return ref
            continue  # profile, story...: not a video
        return SourceRef(site_name(host), None, url)
    return None


def site_name(host: str) -> str:
    """Short site name, provisional: yt-dlp gives the real one after extraction.
    "www.tiktok.com" and "vm.tiktok.com" give "tiktok"."""
    host = host.lower()
    for prefix in _HOST_PREFIXES:
        if host.startswith(prefix):
            host = host[len(prefix):]
            break
    labels = host.split(".")
    if len(labels) >= 3 and ".".join(labels[-2:]) in _TWO_PART_SUFFIXES:
        name = labels[-3]
    elif len(labels) >= 2:
        name = labels[-2]
    else:
        name = labels[0]
    if host == "youtu.be":
        name = "youtube"
    return re.sub(r"[^a-z0-9]", "", name) or "web"


def _is_public_host(host: str) -> bool:
    """The server must not go and read an address on its own network."""
    if not host or host == "localhost" or "." not in host:
        return False
    if host.endswith((".local", ".lan", ".internal", ".home", ".localhost")):
        return False
    try:
        address = ipaddress.ip_address(host.strip("[]"))
    except ValueError:
        return True
    return address.is_global


def _parse_instagram(url: str) -> SourceRef | None:
    segments = [s for s in urlsplit(url).path.split("/") if s]
    if not segments:
        return None
    # Redirecting share links: the reel's code is only known after yt-dlp.
    if segments[0] == "share" and len(segments) >= 2:
        return SourceRef("instagram", None, url)
    # /reel/<code>, or /<account>/reel/<code>
    for index in (0, 1):
        if len(segments) > index + 1 and segments[index] in _MEDIA_KINDS:
            code = segments[index + 1]
            if _CODE_RE.match(code):
                return SourceRef("instagram", code, url)
            return None
    return None
