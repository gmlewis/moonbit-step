#!/bin/sh
# Forwards to the repository-level SolidCore+gpui cc wrapper when this tool is
# built from its own workspace root.
DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
exec "$DIR/../../mooncc-solidcore-gpui.sh" "$@"
