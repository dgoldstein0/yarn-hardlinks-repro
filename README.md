# yarn `nmMode: hardlinks-global` silently drops files past ext4's hardlink limit

## Background

`nmMode: hardlinks-global` makes Yarn's `node-modules` linker store one copy
of each unique file content in a global, content-addressable store
(`globalFolder`), and hardlink every destination path to it. This was being
considered as a way to save disk space across many installed copies of the
same package and many worktrees of the same repo.

The problem: a filesystem's hardlink count per inode is bounded. On ext4,
`EXT4_LINK_MAX` is 65000. If more than 65000 destination paths across the
whole machine end up resolving to the same content hash, Yarn needs to
create a 65001st-or-later hardlink to that one inode, which the kernel
refuses (`EMLINK`).

This was originally noticed because `@mui/icons-material` ships thousands of small,
largely-identical `.d.ts` files, and we installed it into enough workspaces &
worktrees that the shared store inode's link count was able to cross the ext4 ceiling.

## What this repro shows

Rather than depending on the real `@mui/icons-material` package (slow to
fetch, and the exact duplicate-content file count depends on its version),
this repro synthesizes the minimal condition directly: **a single package**
containing more files with identical content than the ext4 hardlink limit.
No multiple workspaces or worktrees are needed — one `yarn install` of one
package is enough.

The actual failure mode turns out to be worse than a hard `EMLINK` error:
**Yarn's install succeeds with exit code 0**, but silently omits whatever
files didn't fit under the hardlink cap. There is no warning in the install
log. A build consuming this package would simply find files missing.

## Layout

- `vendor/fake-many-files/` — a local fixture package. `package.json` is
  checked in; `scripts/generate-fixture.sh` generates 70,000 files
  (`f000000.txt` .. `f069999.txt`), each containing the identical content
  `x\n`. The generated files are gitignored (see below for why).
- `package.json` — the repro project, depending on the fixture via
  `file:./vendor/fake-many-files`.
- `.yarnrc.yml` — `nodeLinker: node-modules`, `nmMode: hardlinks-global`,
  with `globalFolder` pointed at `./.yarn/global` so the repro's store is
  self-contained and doesn't touch your real `~/.yarn` global store.

## Reproducing

```sh
./scripts/generate-fixture.sh   # writes 70000 identical files into vendor/fake-many-files
yarn install
./scripts/verify.sh
```

Expected (buggy) result:

```
$ yarn install
...
➤ YN0000: · Done in 36s 173ms        # exit code 0, no errors/warnings

$ ./scripts/verify.sh
source files:       70000
node_modules files:  64999
FAIL: 5001 file(s) are missing from node_modules/fake-many-files.
```

`65000` of the 70000 same-content files make it through — the store file
itself plus 64999 hardlinked copies, exactly `EXT4_LINK_MAX`. The remaining
5001 are dropped with no indication anything went wrong.

### Control: `nmMode: hardlinks-local` does not reproduce

Changing `.yarnrc.yml` to `nmMode: hardlinks-local` and re-running
(`rm -rf node_modules .yarn/global yarn.lock && yarn install`) installs all
70000 files correctly, since each install gets its own local store rather
than sharing one global, content-addressed inode across installs.

## Cleanup

```sh
rm -rf node_modules .yarn/global vendor/fake-many-files/f*.txt yarn.lock
````
