#!/usr/bin/env bash
#
# Build a Yocto image in a Docker container.

set -euo pipefail

# shellcheck source=lib.sh
source "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/lib.sh"

usage() {
  cat <<USAGE
Usage: $0 [--update] [bitbake arguments]

Without bitbake arguments it builds $YOCTO_IMAGE for $YOCTO_MACHINE.

  --update   first move the Yocto sources to the newest commit of their branch

Examples:
  $0 core-image-minimal        build another image
  $0 -c menuconfig virtual/kernel
USAGE
}

UPDATE_ARGS=()
case "${1:-}" in
  -h | --help)
    usage
    exit 0
    ;;
  --update)
    UPDATE_ARGS=(--update)
    shift
    ;;
esac

RUN_QEMU="$RUN_QEMU_AFTER_BUILD"
if [ $# -gt 0 ]; then
  BITBAKE_ARGS=("$@")
  RUN_QEMU="false"
else
  BITBAKE_ARGS=("$YOCTO_IMAGE")
fi

#######################################
# Check requirements

REQUIRED_CMDS=(docker git)
if [ "$RUN_QEMU" = "true" ]; then
  # Better to hear about it now than after hours of building.
  case "$YOCTO_MACHINE" in
    qemux86-64) REQUIRED_CMDS+=(qemu-system-x86_64) ;;
    qemux86) REQUIRED_CMDS+=(qemu-system-i386) ;;
    qemuarm64) REQUIRED_CMDS+=(qemu-system-aarch64) ;;
    qemuarm | qemuarmv5) REQUIRED_CMDS+=(qemu-system-arm) ;;
    qemuriscv64) REQUIRED_CMDS+=(qemu-system-riscv64) ;;
    qemu*) ;;
    *)
      echo "ℹ️ $YOCTO_MACHINE is not a QEMU machine: the image will be built but not started."
      RUN_QEMU="false"
      ;;
  esac
fi
for cmd in "${REQUIRED_CMDS[@]}"; do
  command -v "$cmd" >/dev/null ||
    die "Missing required tool: $cmd. QEMU is needed only if RUN_QEMU_AFTER_BUILD is \"true\"."
done

#######################################
# Docker image and sources

echo "📁 Working dir: $WORKING_DIR"
"$SCRIPT_DIR/docker_build.sh"
"$SCRIPT_DIR/sources_fetch.sh" "${UPDATE_ARGS[@]}"

#######################################
# BitBake configuration

# BitBake reads everything again when a file changes, so leave equal ones alone.
write_if_changed() {
  local content
  content="$(cat)"
  if [ ! -f "$1" ] || [ "$(cat "$1")" != "$content" ]; then
    printf '%s\n' "$content" >"$1"
  fi
}

mkdir -p "$BUILD_DIR/conf"

write_if_changed "$BUILD_DIR/conf/auto.conf" <<CONF
# Written by yocto_build.sh on every run. Change scripts/config.cfg instead,
# or put settings of your own into local.conf.
MACHINE = "$YOCTO_MACHINE"
DISTRO = "$YOCTO_DISTRO"
DL_DIR = "$CONTAINER_WORK_DIR/downloads"
SSTATE_DIR = "$CONTAINER_WORK_DIR/sstate-cache"
BB_HASHSERVE_DB_DIR = "$CONTAINER_WORK_DIR/sstate-cache"
$(
  if [ "$YOCTO_USE_SSTATE_MIRROR" = "true" ]; then
    echo 'BB_HASHSERVE_UPSTREAM = "wss://hashserv.yoctoproject.org/ws"'
    echo 'SSTATE_MIRRORS = "file://.* http://sstate.yoctoproject.org/all/PATH;downloadfilename=PATH"'
  fi
)
$YOCTO_EXTRA_CONF
CONF

write_if_changed "$BUILD_DIR/conf/bblayers.conf" <<CONF
# Written by yocto_build.sh on every run. Change YOCTO_LAYERS in
# scripts/config.cfg instead.
LCONF_VERSION = "7"
BBPATH = "\${TOPDIR}"
BBFILES ?= ""
BBLAYERS = " \\
$(printf "  $CONTAINER_RELEASE_DIR/%s \\\\\n" "${YOCTO_LAYERS[@]}")
  "
CONF

#######################################
# Run the build in a container

RUN_ARGS=(
  --init
  --hostname yocto-builder
  --volume "$WORKING_DIR:$CONTAINER_WORK_DIR"
  --volume "$SCRIPT_DIR/yocto_build_inside.sh:/usr/local/bin/yocto_build_inside.sh:ro"
  --workdir "$CONTAINER_RELEASE_DIR"
)
if [ "$DOCKER_REMOVE_CONTAINER" = "true" ]; then
  RUN_ARGS+=(--rm)
fi
# There is no terminal in CI or in a pipe, and docker refuses -t without one.
if [ -t 0 ] && [ -t 1 ]; then
  RUN_ARGS+=(--interactive --tty)
fi
for name in http_proxy https_proxy no_proxy HTTP_PROXY HTTPS_PROXY NO_PROXY; do
  if [ -n "${!name:-}" ]; then
    RUN_ARGS+=(--env "$name")
  fi
done

echo "🚀 Running in Docker: bitbake ${BITBAKE_ARGS[*]}"
result=0
docker run "${RUN_ARGS[@]}" "${DOCKER_RUN_ARGS[@]}" "$DOCKER_IMAGE_NAME" \
  bash /usr/local/bin/yocto_build_inside.sh "${BITBAKE_ARGS[@]}" || result=$?
if [ "$result" -ne 0 ]; then
  echo "❌ Yocto build failed with exit code $result" >&2
  exit "$result"
fi
echo "✅ Yocto build completed successfully"

if [ "$RUN_QEMU" = "true" ]; then
  "$SCRIPT_DIR/qemu_run.sh"
elif [ -d "$DEPLOY_DIR" ]; then
  echo "📦 Images: $DEPLOY_DIR"
fi
