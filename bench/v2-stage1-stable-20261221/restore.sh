#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
archive=bench/v2-stage1-stable-20261221
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
for manifest in "$archive"/{RX,TX}_SHA256SUMS; do
    while read -r digest target; do
        mkdir -p "$stage/$(dirname "$target")"
        gzip -dc "$archive/${target##*/}.gz" > "$stage/$target"
        echo "$digest  $stage/$target" | sha256sum --check --status
        if [[ -e $target ]] && ! cmp -s "$stage/$target" "$target"; then
            echo "Existing build differs. Move $target aside before restoring." >&2
            exit 1
        fi
    done < "$manifest"
done
for manifest in "$archive"/{RX,TX}_SHA256SUMS; do
    while read -r digest target; do
        mkdir -p "$(dirname "$target")"
        if [[ ! -e $target ]]; then
            mv "$stage/$target" "$target"
        fi
    done < "$manifest"
    sha256sum -c "$manifest"
done
