# Set up a worktree

A worktree is a checkout of tracked files only, so everything gitignored is missing: the first
import fails on `node_modules`, and the first build starts from a cold cache. Install what a
tool already shares, and link only what nothing shares and is expensive to rebuild. `$main` is
the main checkout, from SKILL.md.

## node_modules: install

```bash
bun install   # or pnpm install
```

bun and pnpm hardlink packages out of a global content-addressed store, so the worktree's files
are the same inodes as the main checkout's. Measured on a 123-package bun workspace: 42 ms, no
network, 3 MB of new disk. A link has nothing left to save.

npm and yarn classic copy the tree out of their cache, so there a second install is a full copy
on disk and linking `node_modules` pays - the plain link below.

### Linked isolated layouts misbuild silently

bun workspaces and pnpm build an isolated layout: `ls node_modules` shows one entry (`.bun` or
`.pnpm`), and each workspace package carries its own small `node_modules` of symlinks into it.

- Linking only the root brings the store without the per-package trees or their `.bin`, so the
  first script dies on `vite: command not found`.
- Linking the per-package trees too compiles the wrong code. A workspace dependency is a
  relative link (`packages/app/node_modules/@scope/core -> ../../../../shared/core`), and
  through a symlinked directory it resolves against the main checkout: the branch builds
  main's shared code, with no error. To prove it, add a file under the worktree's shared
  package and `ls` it through the consumer's `node_modules`.

Sharing the store itself corrupts nothing - it is keyed by name and exact version, so each
branch's versions sit side by side. The silent misbuild is the whole risk.

### Undo a link

```bash
find . -maxdepth 3 -name node_modules -not -path ./node_modules -exec rm -rf {} +  # per-package links, if any
rm node_modules && bun install
```

Remove the root link with plain `rm`: a recursive delete through it empties the main
checkout's tree.

## Expensive build output: link

Link what is gitignored, slow to rebuild and not shared by its own tool: a cargo target dir, a
downloaded asset cache, a model checkpoint, `vendor/`.

```bash
ln -sfT "$main/<dir>" <dir>
```

`-T` refuses when `<dir>` is a real directory; `-sfn` would quietly create the link inside it.

Cargo hides its target dir when a tracked `.cargo/config.toml` points it outside the repo:

```toml
[build]
target-dir = "../.cache/my-cargo-target"
```

That resolves per checkout, beside the worktree, so `git status --ignored` never lists it and
the worktree recompiles the whole dependency tree (tens of minutes and gigabytes for a Tauri
app). Link the resolved directory, from inside the worktree, while nothing is compiling:

```bash
mkdir -p ../.cache && rm -rf ../.cache/my-cargo-target
ln -sT "$main/../.cache/my-cargo-target" ../.cache/my-cargo-target
```

Local crates are keyed by path, so both checkouts' builds coexist in one target dir; cargo's
lock on it makes them run one at a time.

A `.venv` stays per worktree: its scripts and `pyvenv.cfg` carry absolute paths, so a linked
one runs the main checkout's interpreter prefix. Recreate it and let pip's wheel cache share
the downloads.

## Caches under a linked node_modules

A linked flat `node_modules` shares the tool caches under it, each run invalidating the
other's. Give Vite its own: `cacheDir: '.vite'` in `vite.config.ts`, gitignored. Under bun or
pnpm `node_modules/.vite` already belongs to the worktree.

## Several dev servers: tag the tab with the branch

Every worktree serves the same app, so the browser fills with identical tabs. A serve-only
Vite plugin tags the title with the branch and never reaches a build:

```ts
// vite.config.ts
import { execSync } from 'node:child_process'
import { defineConfig, type Plugin } from 'vite'

const branchTitle: Plugin = {
  name: 'branch-title',
  apply: 'serve',
  transformIndexHtml: (html) =>
    html.replace(/<title>(.*?)<\/title>/, (_, title) => {
      const branch = execSync('git branch --show-current', { encoding: 'utf8' }).trim()
      return `<title>${title} [${branch}]</title>`
    }),
}

export default defineConfig({ plugins: [branchTitle] })
```

`git branch --show-current` reads each worktree's own HEAD, and `transformIndexHtml` runs per
HTML entry.
