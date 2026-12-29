#!/usr/bin/env bash
# Usage: ci/publish.sh [--testing] DATE COMMIT [TAG]
#
# Upload artifacts/<target>/ and the install script to get.dune.build, and add
# the build to metadata.json. Without TAG, it is the nightly build of DATE.

set -euo pipefail

export RCLONE_CONFIG="${RCLONE_CONFIG:-rclone.conf}"
remote=dune-binary-distribution:/dune
if [ "$1" = --testing ]; then
  remote=$remote/test
  shift
fi
date=$1
commit=$2
tag=${3-}

# The website reads the targets as OCaml constructors: Aarch64_apple_darwin.
targets=$(find artifacts -mindepth 1 -maxdepth 1 -type d -printf '%f\n' | sort |
  jq -Rn '[inputs | gsub("-"; "_") | [(.[:1] | ascii_upcase) + .[1:]]]
          | if . == [] then error("no artifacts") else . end')

rclone copyto -v artifacts "$remote/${tag:-$date}"
rclone copyto -v static/install "$remote/install"

# Publishing a build again replaces its entry.
jq --argjson date "$(date -ud "$date" +%s).0" --argjson targets "$targets" \
  --arg commit "$commit" --arg tag "$tag" '
  ({$date, $targets, has_certificate: true, $commit}
   + if $tag == "" then {} else {$tag} end) as $new
  | [$new] + map(select(.date != $date or .tag != $new.tag))' metadata.json > metadata.json.new
mv metadata.json.new metadata.json
