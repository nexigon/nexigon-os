#!/usr/bin/env bash

# Exercises the GitHub release publication: a new release, a retry that
# uploads only missing assets, and a retry with a different asset.
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
TEST_DIR=$(mktemp -d)
trap 'rm -rf "${TEST_DIR}"' EXIT

mkdir -p "${TEST_DIR}/bin" "${TEST_DIR}/dist"
printf 'image' >"${TEST_DIR}/dist/a.img.xz"
printf 'bundle' >"${TEST_DIR}/dist/a.rugixb"

cat >"${TEST_DIR}/bin/gh" <<'STUB'
#!/usr/bin/env bash
set -euo pipefail
printf '%s\n' "$*" >>"${GH_LOG}"
if [ "$1" = api ]; then
    if [ -z "${STUB_RELEASE:-}" ]; then
        exit 1
    fi
    printf '%s\n' "${STUB_RELEASE}"
fi
STUB
chmod +x "${TEST_DIR}/bin/gh"

export GH_LOG="${TEST_DIR}/gh.log"
publish() {
    ARTIFACT_DIR="${TEST_DIR}/dist" GH="${TEST_DIR}/bin/gh" TAG=2026.12 \
        REPOSITORY=nexigon/nexigon-os SOURCE_COMMIT=test-commit \
        "${ROOT}/scripts/publish-github-release.sh" >/dev/null
}

publish
grep -q '^release create 2026.12 .*a.img.xz .*a.rugixb' "${GH_LOG}"

image_digest="sha256:$(sha256sum "${TEST_DIR}/dist/a.img.xz" | cut -d ' ' -f 1)"
export STUB_RELEASE="{\"assets\":[{\"name\":\"a.img.xz\",\"digest\":\"${image_digest}\"}]}"
: >"${GH_LOG}"
publish
grep -q '^release upload 2026.12 .*a.rugixb' "${GH_LOG}"
if grep -q '^release upload .*a.img.xz' "${GH_LOG}"; then
    echo "retry uploaded an asset that was already published" >&2
    exit 1
fi

export STUB_RELEASE='{"assets":[{"name":"a.img.xz","digest":"sha256:0000"}]}'
: >"${GH_LOG}"
if publish 2>/dev/null; then
    echo "publication with a different asset succeeded" >&2
    exit 1
fi
if grep -q '^release upload' "${GH_LOG}"; then
    echo "publication with a different asset uploaded assets" >&2
    exit 1
fi
