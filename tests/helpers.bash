# shellcheck shell=bash
#
# Every test gets its own copy of the scripts. docker and QEMU are stubs that
# write down their arguments, one per line; git is real, with local repositories.

setup() {
  ROOT="$BATS_TEST_TMPDIR/repo"
  SCRIPTS="$ROOT/scripts"
  WORK="$ROOT/WORKING_DIR"
  BUILD="$WORK/wrynose/build"
  CALLS="$BATS_TEST_TMPDIR/calls"
  UPSTREAM="$BATS_TEST_TMPDIR/upstream"
  export CALLS

  mkdir -p "$ROOT" "$CALLS" "$BATS_TEST_TMPDIR/bin"
  cp -r "$BATS_TEST_DIRNAME/../scripts" "$BATS_TEST_DIRNAME/../docker" "$ROOT"
  rm -f "$SCRIPTS/config.local.cfg"

  stub docker '
    printf "%s\n" "$@" >"$CALLS/docker-$1"
    [ "$1" != run ] || exit "${DOCKER_RUN_RESULT:-0}"
    [ "$1" != ps ] || printf "%b" "${DOCKER_PS:-}"
    [ "$1" != image ] || exit "${DOCKER_IMAGE_RESULT:-0}"'
  stub id 'echo "${FAKE_ID:-1234}"'
  export PATH="$BATS_TEST_TMPDIR/bin:$PATH"

  export GIT_CONFIG_GLOBAL="$BATS_TEST_TMPDIR/gitconfig" GIT_CONFIG_NOSYSTEM=1
  git config --global user.name test
  git config --global user.email test@example.com
  git config --global uploadpack.allowAnySHA1InWant true
  make_upstream bitbake 2.18
  make_upstream openembedded-core wrynose
  make_upstream meta-yocto wrynose
  configure "GIT_REPOS=(
    'bitbake file://$UPSTREAM/bitbake'
    'openembedded-core file://$UPSTREAM/openembedded-core'
    'meta-yocto file://$UPSTREAM/meta-yocto'
  )" 'RUN_QEMU_AFTER_BUILD=false'
}

stub() {
  printf '#!/usr/bin/env bash\n%s\n' "$2" >"$BATS_TEST_TMPDIR/bin/$1"
  chmod +x "$BATS_TEST_TMPDIR/bin/$1"
}

# Each argument is a line of config.local.cfg.
configure() {
  printf '%s\n' "$@" >>"$SCRIPTS/config.local.cfg"
}

make_upstream() {
  git init --quiet --initial-branch "$2" "$UPSTREAM/$1"
  commit_upstream "$1" first
}

commit_upstream() {
  echo "$2" >"$UPSTREAM/$1/file"
  git -C "$UPSTREAM/$1" add file
  git -C "$UPSTREAM/$1" commit --quiet --message "$2"
}

# called docker-run --rm: that call had this argument
called() {
  grep --quiet --line-regexp --fixed-strings -- "$2" "$CALLS/$1"
}

fails_with() {
  [ "$status" -ne 0 ] && [[ "$output" == *"$1"* ]]
}
