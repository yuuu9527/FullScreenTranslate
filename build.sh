#!/bin/sh
set -eu
cd "$(dirname "$0")"

# This project is Roothide-only. Do not silently fall back to Rootless.
if [ "$#" -eq 0 ]; then
    set -- roothide
fi
if [ "$#" -ne 1 ] || [ "$1" != roothide ]; then
    printf 'Only the Roothide scheme is supported for this project.\n' >&2
    exit 2
fi

: "${THEOS:?Set THEOS to a compatible Theos toolchain first}"
printf '\nBuilding Roothide\n'
make clean THEOS_PACKAGE_SCHEME=roothide
make package THEOS_PACKAGE_SCHEME=roothide
