#!/usr/bin/env bash
#
# Everything that CI checks without running the scripts.

set -euo pipefail
cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/.."

HADOLINT="hadolint/hadolint@sha256:60a367c4f6679361127a2ab02bf783bbcea8f08bc6abc244416824423861c92b"

shellcheck scripts/*.sh scripts/config.cfg tests/*.sh tests/*.bash tests/*.bats
shfmt --diff --indent 2 --case-indent scripts tests
yamllint --strict .github
docker run --rm --interactive "$HADOLINT" <docker/Dockerfile
echo "✅ No complaints"
