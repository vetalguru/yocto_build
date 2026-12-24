#!/usr/bin/env bash
#
# Remove the Docker image and the containers made from it. Sources, caches and
# build output in the working directory stay.

set -euo pipefail

# shellcheck source=lib.sh
source "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/lib.sh"

mapfile -t containers < <(docker ps --all --quiet --filter "ancestor=$DOCKER_IMAGE_NAME")
if [ "${#containers[@]}" -gt 0 ]; then
  echo "🗑️ Removing containers based on image '$DOCKER_IMAGE_NAME'..."
  docker rm --force "${containers[@]}"
fi

if docker image inspect "$DOCKER_IMAGE_NAME" >/dev/null 2>&1; then
  echo "🗑️ Removing Docker image '$DOCKER_IMAGE_NAME'..."
  docker rmi "$DOCKER_IMAGE_NAME"
else
  echo "ℹ️ No Docker image named '$DOCKER_IMAGE_NAME' found."
fi

echo "✅ Docker cleanup completed."
