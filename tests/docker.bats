#!/usr/bin/env bats

bats_require_minimum_version 1.5.0
load helpers

@test "builds the image for the user who runs it" {
  configure 'DOCKER_EXTRA_PACKAGES=(vim nano)' 'DOCKER_BUILD_ARGS=(--pull)'
  "$SCRIPTS/docker_build.sh"
  called docker-build BUILDER_UID=1234
  called docker-build BUILDER_GID=1234
  called docker-build UBUNTU_VERSION=24.04
  called docker-build "EXTRA_PACKAGES=vim nano"
  called docker-build --pull
  [ "$(tail -n 1 "$CALLS/docker-build")" = "$ROOT/docker" ]
}

@test "removes the image and only its own containers" {
  DOCKER_PS='aaa\nbbb\n' "$SCRIPTS/docker_remove.sh"
  called docker-ps ancestor=yocto-build
  [ "$(cat "$CALLS/docker-rm")" = $'rm\n--force\naaa\nbbb' ]
  called docker-rmi yocto-build
  [ ! -e "$CALLS/docker-container" ]
}

@test "has nothing to remove" {
  DOCKER_IMAGE_RESULT=1 run "$SCRIPTS/docker_remove.sh"
  [ "$status" -eq 0 ]
  [ ! -e "$CALLS/docker-rm" ]
  [ ! -e "$CALLS/docker-rmi" ]
}
