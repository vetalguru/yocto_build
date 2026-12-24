#!/usr/bin/env bash
#
# Runs in the container, started by yocto_build.sh in the directory with the
# sources of one release. The arguments go to bitbake.

set -eo pipefail

RELEASE_DIR="$PWD"

# The function keeps this script's arguments away from oe-init-build-env.
enter_build_env() {
  # shellcheck source=/dev/null
  source "$RELEASE_DIR/openembedded-core/oe-init-build-env" "$RELEASE_DIR/build" "$RELEASE_DIR/bitbake" >/dev/null
}
enter_build_env

result=0
bitbake "$@" || result=$?

# The BitBake server outlives bitbake by a moment, to write its caches. It holds
# this lock for as long as it runs, and the container ends with this script.
flock --timeout 60 bitbake.lock true || true

exit "$result"
