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
tag=${3-} # empty for a nightly build

# Stable builds are stored by release, nightly builds by date.
directory=${tag:-$date}
timestamp=$(date -ud "$date" +%s)

# The website reads the targets as OCaml constructors: Aarch64_apple_darwin.
targets=$(find artifacts -mindepth 1 -maxdepth 1 -type d -printf '%f\n' |
  sort | sed 's/-/_/g; s/^./\U&/')
if [ -z "$targets" ]; then
  echo "No artifacts to publish" >&2
  exit 1
fi

rclone copyto -v artifacts "$remote/$directory"
rclone copyto -v static/install "$remote/install"

# Publishing a build again replaces its entry. The website shows the first build
# that has a target as the latest one, so keep the newest first.
jq --argjson date "$timestamp.0" --arg commit "$commit" --arg tag "$tag" \
  --arg targets "$targets" '
  ({
    $date,
    targets: ($targets | split("\n") | map([.])),
    has_certificate: true,
    $commit
  } + if $tag == "" then {} else {$tag} end) as $new
  | [$new] + map(select(.date != $date or .tag != $new.tag))
  | sort_by(-.date)
' metadata.json > metadata.json.new
mv metadata.json.new metadata.json
