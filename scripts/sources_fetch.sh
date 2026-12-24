#!/usr/bin/env bash
#
# Clone the Yocto repositories that are not there yet. With --update, also move
# the ones that are to the newest commit of their branch.

set -euo pipefail

# shellcheck source=lib.sh
source "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/lib.sh"

UPDATE="false"
case "${1:-}" in
  "") ;;
  --update) UPDATE="true" ;;
  *) die "Usage: $0 [--update]" ;;
esac

# What was fetched is noted in the clone's own git config, to tell a changed
# setting and commits of the user's own from an untouched clone.
remember() {
  git -C "$1" config yocto-build.source "$2"
  git -C "$1" config yocto-build.commit "$(git -C "$1" rev-parse HEAD)"
}

mkdir -p "$RELEASE_DIR"

for entry in "${GIT_REPOS[@]}"; do
  read -r name url ref <<<"$entry"
  if [ -z "$ref" ]; then
    ref="$YOCTO_RELEASE"
    [ "$name" != "bitbake" ] || ref="$BITBAKE_BRANCH"
  fi
  dir="$RELEASE_DIR/$name"

  if [ ! -e "$dir" ]; then
    echo "🌐 Cloning $name ($ref)..."
    # An interrupted clone must not pass for a finished one.
    rm -rf "$dir.partial"
    git clone --quiet --depth 1 --branch "$ref" "$url" "$dir.partial"
    remember "$dir.partial" "$url $ref"
    mv "$dir.partial" "$dir"
  elif [ "$UPDATE" = "true" ]; then
    if [ -n "$(git -C "$dir" status --porcelain)" ] ||
      [ "$(git -C "$dir" rev-parse HEAD)" != "$(git -C "$dir" config yocto-build.commit)" ]; then
      die "$dir has changes of your own. Update it by hand."
    fi
    echo "🔄 Updating $name ($ref)..."
    git -C "$dir" fetch --quiet --depth 1 "$url" "$ref"
    git -C "$dir" checkout --quiet --detach FETCH_HEAD
    remember "$dir" "$url $ref"
  elif [ "$(git -C "$dir" config yocto-build.source)" != "$url $ref" ]; then
    die "The settings for $name have changed. Run yocto_build.sh --update to fetch '$ref' from $url."
  fi
  echo "✅ $name: $(git -C "$dir" log -1 --format='%h %cs %s')"
done
