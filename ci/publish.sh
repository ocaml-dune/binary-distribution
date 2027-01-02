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

mapfile -d '' targets < <(
  find artifacts -mindepth 1 -maxdepth 1 -type d -printf '%f\0' | sort -z)
if [ ${#targets[@]} = 0 ]; then
  echo "No artifacts to publish" >&2
  exit 1
fi
# The website does not start if it does not know the system of a target.
for target in "${targets[@]}"; do
  case $target in
    *-*-darwin* | *-*-linux* | *-*-windows*) ;;
    *) echo "Unknown target: $target. Add its system here and in lib/metadata.ml." >&2
       exit 1 ;;
  esac
done

rclone copyto -v artifacts "$remote/$directory"
rclone copyto -v static/install "$remote/install"

# Publishing a build again replaces its entry, but keeps the targets that were
# published before from the same commit. The website shows the first build
# that has a target as the latest one, so keep the newest first.
jq --argjson date "$timestamp.0" --arg commit "$commit" --arg tag "$tag" '
  ({
    $date,
    targets: $ARGS.positional,
    has_certificate: true,
    $commit
  } + if $tag == "" then {} else {$tag} end) as $new
  | map(select(.date == $date and .tag == $new.tag)) as $old
  | [$new | .targets += [$old[] | select(.commit == $commit).targets[]]
          | .targets |= unique]
    + (. - $old)
  | sort_by(-.date)
' metadata.json --args "${targets[@]}" > metadata.json.new
mv metadata.json.new metadata.json
