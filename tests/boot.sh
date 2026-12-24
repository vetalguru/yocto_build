#!/usr/bin/env bash
#
# Boot the image that was built and wait for its login prompt. It needs
# QEMU_GRAPHIC_MODE="false" in config.local.cfg.

set -euo pipefail

# shellcheck source=../scripts/lib.sh
source "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/../scripts/lib.sh"

log="$(mktemp)"
"$SCRIPT_DIR/qemu_run.sh" </dev/null >"$log" 2>&1 &
qemu=$!
trap 'kill "$qemu" 2>/dev/null || true; cat "$log"; rm -f "$log"' EXIT

for _ in {1..300}; do
  # The host name in the prompt is the machine that the image was built for.
  if grep --quiet --text "$YOCTO_MACHINE login:" "$log"; then
    exit 0
  fi
  kill -0 "$qemu" 2>/dev/null || die "QEMU has stopped"
  sleep 1
done
die "No login prompt in five minutes"
