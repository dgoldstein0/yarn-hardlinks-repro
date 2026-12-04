#!/usr/bin/env bash
# Generates vendor/fake-many-files/f000000.txt .. f069999.txt, 70000 files
# with byte-for-byte identical content. This stands in for the real-world
# case (@mui/icons-material shipping ~117k near-identical .d.ts files):
# what matters for the bug is a single package containing more distinct
# filenames than the ext4 hardlink limit (65000) that all hash to the same
# content, so Yarn's content-addressable hardlinks-global store tries to
# link them all to one inode.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

dir="vendor/fake-many-files"
count=70000

existing=$(find "$dir" -maxdepth 1 -name 'f*.txt' | wc -l)
if [ "$existing" -eq "$count" ]; then
  echo "Fixture already has $count files, skipping generation."
  exit 0
fi

echo "Generating $count identical files in $dir ..."
python3 -I -c "
import os
d = '$dir'
for i in range($count):
    with open(os.path.join(d, f'f{i:06d}.txt'), 'w') as f:
        f.write('x\n')
"
echo "Done."
