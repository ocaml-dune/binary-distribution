#!/usr/bin/env bash
# Usage: ci/fetch-nightly.sh [--all]
#
# Download the latest daily binaries of ocaml/dune, check where they come from
# and pack them in artifacts/<target>/. Write their date and commit to
# $GITHUB_OUTPUT, or nothing if they are already published. With --all, do not
# check that.

set -euo pipefail

# Some binaries may have failed to build: publish the others.
run=$(gh run list -R ocaml/dune --workflow binaries.yml --event schedule \
  --branch main --status completed --limit 1 \
  --json databaseId,headSha,createdAt \
  --jq '.[] | "\(.databaseId) \(.headSha) \(.createdAt[:10])"')
read -r id commit date <<< "$run"

targets=$(gh api "repos/ocaml/dune/actions/runs/$id/artifacts?per_page=100" \
  --jq '.artifacts[].name | select(startswith("dune-"))
        | select(startswith("dune-monitor-") | not)
        | ltrimstr("dune-")')

# Files that are published do not change: only add targets that are missing, and
# leave a day alone if it has a build of another commit.
if [ "${1-}" != --all ]; then
  targets=$(jq -r --arg date "$date" --arg commit "$commit" \
    --arg targets "$targets" '
    ($targets | split("\n")) as $built
    | map(select(.tag == null)) as $nightlies
    | [$nightlies[] | select(.commit == $commit).targets[]] as $published
    | [$nightlies[] | select((.date | todate[:10]) == $date)] as $same_day
    | if $built - $published == [] or any($same_day[]; .commit != $commit)
      then empty
      else ($built - [$same_day[].targets[]])[]
      end' metadata.json)
fi
if [ -z "$targets" ]; then
  echo "Nothing new to publish for $date, $commit"
  exit
fi

for target in $targets; do
  out=artifacts/$target
  name=dune-$date-$target
  case $target in
    *windows*) binary=dune.exe ;;
    *) binary=dune ;;
  esac
  download=$(mktemp -d)
  gh run download "$id" -R ocaml/dune --name "dune-$target" --dir "$download"
  gh attestation verify "$download/$binary" -R ocaml/dune \
    --bundle "$download/attestation.json" \
    --signer-workflow ocaml/dune/.github/workflows/binaries.yml \
    --source-ref refs/heads/main --source-digest "$commit"
  mkdir -p "$out/$name"
  cp "$download/attestation.json" "$out"
  # Artifacts do not keep permissions.
  install -m 755 "$download/$binary" "$out/$name"
  cp -r env completions tool-wrappers "$out/$name"
  tar --format=posix -C "$out" -c "$name" | gzip -9 > "$out/$name.tar.gz"
  rm -r "${out:?}/$name" "$download"
done

printf '%s\n' "date=$date" "commit=$commit" >> "$GITHUB_OUTPUT"
