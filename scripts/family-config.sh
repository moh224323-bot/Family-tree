#!/bin/sh
# Build command for another family's Vercel site: points every page at that family's own database.
# The original site has no build command, so it keeps the config.js in the repo.
set -e
[ -n "$FT_URL" ] && [ -n "$FT_KEY" ] || { echo "Set FT_URL and FT_KEY in the Vercel project's environment variables"; exit 1; }
# FT_ONLY=tree: the site shows the family tree only (no events, memories or tournaments).
printf "window.FT_CONFIG = { url: '%s', key: '%s', only: '%s' };\n" "$FT_URL" "$FT_KEY" "${FT_ONLY:-}" > config.js
echo "config.js -> $FT_URL"
