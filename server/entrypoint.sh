#!/bin/sh
# Updates yt-dlp in the data volume, then runs the requested command.
# yt-dlp lives outside the image so it can be updated without rebuilding it.
set -e

YTDLP_DIR="${MIXTAPE_DATA_DIR:-/data}/yt-dlp"

# Only the server updates yt-dlp at startup, not the tests.
if [ "$1" = "uvicorn" ]; then
    mkdir -p "$YTDLP_DIR"
    if ! pip install --quiet --no-cache-dir --disable-pip-version-check \
        --upgrade --target "$YTDLP_DIR" "yt-dlp[default]"; then
        echo "mixtape: could not update yt-dlp at startup" >&2
        if [ ! -d "$YTDLP_DIR/yt_dlp" ]; then
            echo "mixtape: no yt-dlp version installed, downloads will fail" >&2
        fi
    fi
fi

exec "$@"
