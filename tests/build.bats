#!/usr/bin/env bats

bats_require_minimum_version 1.5.0
load helpers

@test "builds the configured image" {
  run "$SCRIPTS/yocto_build.sh"
  [ "$status" -eq 0 ]
  [ "$(tail -n 1 "$CALLS/docker-run")" = core-image-sato ]
  called docker-run "$WORK:/work"
  called docker-run /work/wrynose
  called docker-run --rm
}

@test "works from any directory" {
  cd /
  run "$SCRIPTS/yocto_build.sh"
  [ "$status" -eq 0 ]
}

@test "keeps sources, caches and build output between runs" {
  "$SCRIPTS/yocto_build.sh"
  mkdir -p "$WORK/downloads" "$WORK/sstate-cache" "$BUILD/tmp"
  touch "$WORK/downloads/a" "$WORK/sstate-cache/b" "$BUILD/tmp/c" "$BUILD/conf/local.conf"
  "$SCRIPTS/yocto_build.sh"
  [ -f "$WORK/downloads/a" ]
  [ -f "$WORK/sstate-cache/b" ]
  [ -f "$BUILD/tmp/c" ]
  [ -f "$BUILD/conf/local.conf" ]
}

@test "leaves unchanged configuration files alone" {
  "$SCRIPTS/yocto_build.sh"
  touch -d '2020-01-01' "$BUILD/conf/auto.conf" "$BUILD/conf/bblayers.conf"
  "$SCRIPTS/yocto_build.sh"
  [ "$(stat -c %Y "$BUILD/conf/auto.conf")" = "$(date -d '2020-01-01' +%s)" ]
  [ "$(stat -c %Y "$BUILD/conf/bblayers.conf")" = "$(date -d '2020-01-01' +%s)" ]
}

@test "hands the machine, the distribution and the caches to BitBake" {
  configure YOCTO_MACHINE=qemuarm64 YOCTO_DISTRO=poky-altcfg
  "$SCRIPTS/yocto_build.sh"
  grep -x 'MACHINE = "qemuarm64"' "$BUILD/conf/auto.conf"
  grep -x 'DISTRO = "poky-altcfg"' "$BUILD/conf/auto.conf"
  grep -x 'DL_DIR = "/work/downloads"' "$BUILD/conf/auto.conf"
  grep -x 'SSTATE_DIR = "/work/sstate-cache"' "$BUILD/conf/auto.conf"
}

@test "writes the layers with their paths in the container" {
  configure 'YOCTO_LAYERS=(openembedded-core/meta meta-mine)'
  "$SCRIPTS/yocto_build.sh"
  grep -x 'BBPATH = "${TOPDIR}"' "$BUILD/conf/bblayers.conf"
  [ "$(grep -A 3 '^BBLAYERS' "$BUILD/conf/bblayers.conf")" = 'BBLAYERS = " \
  /work/wrynose/openembedded-core/meta \
  /work/wrynose/meta-mine \
  "' ]
}

@test "uses the shared state mirror only when asked to" {
  "$SCRIPTS/yocto_build.sh"
  run ! grep SSTATE_MIRRORS "$BUILD/conf/auto.conf"
  configure YOCTO_USE_SSTATE_MIRROR=true
  "$SCRIPTS/yocto_build.sh"
  grep SSTATE_MIRRORS "$BUILD/conf/auto.conf"
  grep BB_HASHSERVE_UPSTREAM "$BUILD/conf/auto.conf"
}

@test "adds the extra configuration lines" {
  configure "YOCTO_EXTRA_CONF='INHERIT += \"rm_work\"'"
  "$SCRIPTS/yocto_build.sh"
  grep -x 'INHERIT += "rm_work"' "$BUILD/conf/auto.conf"
}

@test "returns the exit code of a failed build and does not start QEMU" {
  stub qemu-system-x86_64 'touch "$CALLS/qemu"'
  configure RUN_QEMU_AFTER_BUILD=true
  DOCKER_RUN_RESULT=7 run "$SCRIPTS/yocto_build.sh"
  [ "$status" -eq 7 ]
  [[ "$output" == *"failed with exit code 7"* ]]
  [ ! -e "$CALLS/qemu" ]
}

@test "passes arguments on to bitbake" {
  run "$SCRIPTS/yocto_build.sh" -c 'two words' zlib
  [ "$status" -eq 0 ]
  [ "$(tail -n 3 "$CALLS/docker-run")" = $'-c\ntwo words\nzlib' ]
}

@test "does not ask docker for a terminal when there is none" {
  "$SCRIPTS/yocto_build.sh" </dev/null | cat
  run ! called docker-run --tty
}

@test "asks docker for a terminal when there is one" {
  script --quiet --return --command "$SCRIPTS/yocto_build.sh" /dev/null
  called docker-run --tty
}

@test "passes the proxy settings and the extra docker options on" {
  configure 'DOCKER_RUN_ARGS=(--cpus 8)' 'DOCKER_REMOVE_CONTAINER=false'
  https_proxy=http://proxy:3128 "$SCRIPTS/yocto_build.sh"
  called docker-run https_proxy
  called docker-run --cpus
  run ! called docker-run --rm
}

@test "asks for QEMU before the build and not after it" {
  configure RUN_QEMU_AFTER_BUILD=true YOCTO_MACHINE=qemuriscv64
  PATH="$BATS_TEST_TMPDIR/bin:$(only_basic_tools)" run "$SCRIPTS/yocto_build.sh"
  fails_with qemu-system-riscv64
  [ ! -e "$CALLS/docker-run" ]
}

only_basic_tools() {
  local dir="$BATS_TEST_TMPDIR/basic"
  mkdir -p "$dir"
  for tool in bash env dirname readlink cat git; do
    ln -s "$(type -P "$tool")" "$dir/$tool"
  done
  echo "$dir"
}

@test "does not need QEMU for a real board" {
  configure RUN_QEMU_AFTER_BUILD=true YOCTO_MACHINE=genericx86-64
  run "$SCRIPTS/yocto_build.sh"
  [ "$status" -eq 0 ]
  [[ "$output" == *"not a QEMU machine"* ]]
}

@test "refuses to run as root" {
  FAKE_ID=0 run "$SCRIPTS/yocto_build.sh"
  fails_with "not as root"
}

@test "names a setting that is missing" {
  configure YOCTO_MACHINE=
  run "$SCRIPTS/yocto_build.sh"
  fails_with "YOCTO_MACHINE is not set"
}

@test "takes an absolute working directory" {
  configure "WORKING_DIR_NAME=$BATS_TEST_TMPDIR/elsewhere"
  "$SCRIPTS/yocto_build.sh"
  [ -f "$BATS_TEST_TMPDIR/elsewhere/wrynose/build/conf/auto.conf" ]
  [ ! -e "$WORK" ]
}
