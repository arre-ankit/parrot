#!/bin/zsh
# Makes the two files to put on a GitHub release. Usage: scripts/package.sh owner/repo   (run ./build.sh first)
set -euo pipefail
cd "${0:A:h}/.."
REPO=${1:?owner/repo}
mkdir -p build/share
ditto -ck --keepParent --norsrc build/release/Parrot.app build/share/Parrot.zip
SUM=$(shasum -a 256 build/share/Parrot.zip | cut -d' ' -f1)
sed -e "s|@REPO@|$REPO|" -e "s|@SUM@|$SUM|" scripts/install.template.sh > build/share/install.sh
chmod +x build/share/install.sh
du -h build/share/*
