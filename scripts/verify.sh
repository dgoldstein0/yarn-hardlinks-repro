#!/usr/bin/env bash
# Compares the fixture package's file list against what actually landed in
# node_modules after `yarn install`, to detect Yarn's hardlinks-global
# nmMode silently dropping files once it hits ext4's per-inode hardlink
# limit (EXT4_LINK_MAX = 65000) instead of erroring or falling back to a copy.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

src="vendor/fake-many-files"
dst="node_modules/fake-many-files"

if [ ! -d "$dst" ]; then
  echo "FAIL: $dst does not exist -- did you run 'yarn install'?"
  exit 1
fi

src_count=$(find "$src" -maxdepth 1 -name 'f*.txt' | wc -l)
dst_count=$(find "$dst" -maxdepth 1 -name 'f*.txt' | wc -l)

echo "source files:       $src_count"
echo "node_modules files:  $dst_count"

if [ "$src_count" -ne "$dst_count" ]; then
  missing=$((src_count - dst_count))
  echo "FAIL: $missing file(s) are missing from node_modules/fake-many-files."
  echo "Yarn reported a successful install (exit 0) but silently dropped files"
  echo "once the content-addressable store's hardlink count hit ext4's limit."
  exit 1
fi

echo "PASS: all files present."
