# shellcheck shell=bash disable=SC2034
#
# Shared by the other scripts: settings and the paths that follow from them.

SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
ROOT_DIR="$(dirname "$SCRIPT_DIR")"

die() {
  echo "❌ $*" >&2
  exit 1
}

# shellcheck source=config.cfg
source "$SCRIPT_DIR/config.cfg"
if [ -f "$SCRIPT_DIR/config.local.cfg" ]; then
  # shellcheck source=/dev/null
  source "$SCRIPT_DIR/config.local.cfg"
fi

for name in WORKING_DIR_NAME YOCTO_RELEASE BITBAKE_BRANCH YOCTO_IMAGE YOCTO_MACHINE YOCTO_DISTRO DOCKER_IMAGE_NAME; do
  [ -n "${!name:-}" ] || die "$name is not set in config.cfg"
done
unset name

case "$WORKING_DIR_NAME" in
  /*) WORKING_DIR="$WORKING_DIR_NAME" ;;
  *) WORKING_DIR="$ROOT_DIR/$WORKING_DIR_NAME" ;;
esac

# Each release has its own sources and build directory. The download and
# shared state caches serve all of them.
RELEASE_DIR="$WORKING_DIR/$YOCTO_RELEASE"
BUILD_DIR="$RELEASE_DIR/build"
DEPLOY_DIR="$BUILD_DIR/tmp/deploy/images/$YOCTO_MACHINE"

# Where WORKING_DIR is mounted in the container. BitBake writes absolute paths
# into its output, so this must not depend on where the repository is.
CONTAINER_WORK_DIR="/work"
CONTAINER_RELEASE_DIR="$CONTAINER_WORK_DIR/$YOCTO_RELEASE"
