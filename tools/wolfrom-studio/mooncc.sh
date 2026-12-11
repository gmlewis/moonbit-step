#!/bin/sh
# Native link wrapper for Wolfrom Gearbox Studio (delegates to moonbit-15-gpui's shim).
set -eu

STUDIO_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
exec "$STUDIO_DIR/../../../moonbit-15-gpui/tools/mooncc.sh" "$@"
