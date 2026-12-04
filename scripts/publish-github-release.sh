#!/usr/bin/env bash
#
# Publishes the artifacts in ARTIFACT_DIR as the GitHub release of TAG. A retry
# uploads only missing artifacts and fails if an artifact differs from the one
# already published under the same name, before it uploads anything.

set -euo pipefail

: "${TAG:?Set TAG to the release tag}"
: "${REPOSITORY:?Set REPOSITORY to the GitHub repository, for example nexigon/nexigon-os}"
ARTIFACT_DIR=${ARTIFACT_DIR:-dist}
GH=${GH:-gh}
SOURCE_COMMIT=${SOURCE_COMMIT:-$(git rev-parse HEAD)}

shopt -s nullglob
files=("${ARTIFACT_DIR}"/*)
if [ "${#files[@]}" -eq 0 ]; then
    echo "[ERROR] no release assets found in '${ARTIFACT_DIR}'" >&2
    exit 1
fi

if ! release=$("${GH}" api "repos/${REPOSITORY}/releases/tags/${TAG}" 2>/dev/null); then
    "${GH}" release create "${TAG}" "${files[@]}" \
        --repo "${REPOSITORY}" \
        --title "${TAG}" \
        --notes "Nexigon OS image build for ${SOURCE_COMMIT}."
    exit 0
fi

declare -A published=()
while IFS=$'\t' read -r name digest; do
    published["${name}"]="${digest}"
done < <(jq -r '.assets[] | [.name, (.digest // "")] | @tsv' <<<"${release}")

missing=()
for file in "${files[@]}"; do
    name=$(basename "${file}")
    if [ -z "${published[${name}]+set}" ]; then
        missing+=("${file}")
        continue
    fi
    local_digest="sha256:$(sha256sum "${file}" | cut -d ' ' -f 1)"
    if [ "${published[${name}]}" != "${local_digest}" ]; then
        echo "[ERROR] '${name}' differs from the asset published in release '${TAG}'" >&2
        exit 1
    fi
done

if [ "${#missing[@]}" -eq 0 ]; then
    echo "[INFO] release '${TAG}' already contains all assets"
    exit 0
fi
"${GH}" release upload "${TAG}" "${missing[@]}" --repo "${REPOSITORY}"
