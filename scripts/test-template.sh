#!/usr/bin/env bash
#
# Builds a template against the layers and recipes of this checkout instead of
# the published repository. Secure boot templates get fresh development keys.

set -euo pipefail

cd -- "$(CDPATH='' cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
: "${TEMPLATE:?Set TEMPLATE to a template name from rugix-templates.toml}"

template_path=$(python3 -c '
import sys, tomllib
with open("rugix-templates.toml", "rb") as file:
    print(tomllib.load(file)[sys.argv[1]]["path"])
' "${TEMPLATE}")

project=".template-tests/${TEMPLATE}"
rm -rf "${project}"
mkdir -p "${project}/.nexigon-os"
cp -r "${template_path}/." "${project}/"
cp run-bakery "${project}/"
cp -r rugix-repository.toml layers mixins recipes "${project}/.nexigon-os/"

sed -i 's|^nexigon-os = .*$|nexigon-os = { path = ".nexigon-os" }|' "${project}/rugix-bakery.toml"
grep -Fqx 'nexigon-os = { path = ".nexigon-os" }' "${project}/rugix-bakery.toml"

cd "${project}"
if [ -x generate-keys.sh ]; then
    ./generate-keys.sh
fi

system=$(python3 -c '
import tomllib
with open("rugix-bakery.toml", "rb") as file:
    (system,) = tomllib.load(file)["systems"]
print(system)
')
echo "[INFO] building system '${system}' of template '${TEMPLATE}'"
./run-bakery bake system "${system}" --release-version template-test
