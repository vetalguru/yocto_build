#!/usr/bin/env bats

bats_require_minimum_version 1.5.0
load helpers

content() {
  cat "$WORK/wrynose/$1/file"
}

@test "clones the branch of the release, and BitBake's own for bitbake" {
  "$SCRIPTS/sources_fetch.sh"
  [ "$(git -C "$WORK/wrynose/bitbake" branch --show-current)" = 2.18 ]
  [ "$(git -C "$WORK/wrynose/meta-yocto" branch --show-current)" = wrynose ]
}

@test "takes a tag or a branch from the list" {
  git -C "$UPSTREAM/meta-yocto" tag v1
  commit_upstream meta-yocto second
  configure "GIT_REPOS[2]='meta-yocto file://$UPSTREAM/meta-yocto v1'"
  "$SCRIPTS/sources_fetch.sh"
  [ "$(content meta-yocto)" = first ]
}

@test "does not move existing sources without --update" {
  "$SCRIPTS/sources_fetch.sh"
  commit_upstream meta-yocto second
  "$SCRIPTS/sources_fetch.sh"
  [ "$(content meta-yocto)" = first ]
}

@test "moves them with --update, more than once" {
  "$SCRIPTS/sources_fetch.sh"
  commit_upstream meta-yocto second
  "$SCRIPTS/yocto_build.sh" --update
  [ "$(content meta-yocto)" = second ]
  commit_upstream meta-yocto third
  "$SCRIPTS/yocto_build.sh" --update
  [ "$(content meta-yocto)" = third ]
}

@test "--update keeps changes that are not committed" {
  "$SCRIPTS/sources_fetch.sh"
  echo mine >"$WORK/wrynose/meta-yocto/file"
  commit_upstream meta-yocto second
  run "$SCRIPTS/sources_fetch.sh" --update
  fails_with "changes of your own"
  [ "$(content meta-yocto)" = mine ]
}

@test "--update keeps commits" {
  "$SCRIPTS/sources_fetch.sh"
  echo mine >"$WORK/wrynose/meta-yocto/file"
  git -C "$WORK/wrynose/meta-yocto" commit --quiet --all --message mine
  run "$SCRIPTS/sources_fetch.sh" --update
  fails_with "changes of your own"
  [ "$(content meta-yocto)" = mine ]
}

@test "notices that the settings no longer match the clone" {
  "$SCRIPTS/sources_fetch.sh"
  git -C "$UPSTREAM/bitbake" checkout --quiet -b 2.20
  commit_upstream bitbake second
  configure BITBAKE_BRANCH=2.20
  run "$SCRIPTS/sources_fetch.sh"
  fails_with "settings for bitbake have changed"
  "$SCRIPTS/sources_fetch.sh" --update
  [ "$(content bitbake)" = second ]
}

@test "starts over after an interrupted clone" {
  mkdir -p "$WORK/wrynose/bitbake.partial/.git"
  "$SCRIPTS/sources_fetch.sh"
  [ "$(content bitbake)" = first ]
  [ ! -e "$WORK/wrynose/bitbake.partial" ]
}

@test "keeps each release apart" {
  "$SCRIPTS/sources_fetch.sh"
  for name in openembedded-core meta-yocto; do
    git -C "$UPSTREAM/$name" branch scarthgap
  done
  git -C "$UPSTREAM/bitbake" branch 2.8
  configure YOCTO_RELEASE=scarthgap BITBAKE_BRANCH=2.8
  "$SCRIPTS/sources_fetch.sh"
  [ -d "$WORK/wrynose/bitbake" ]
  [ "$(git -C "$WORK/scarthgap/bitbake" branch --show-current)" = 2.8 ]
}

@test "rejects an unknown argument" {
  run "$SCRIPTS/sources_fetch.sh" --upgrade
  fails_with Usage
}
