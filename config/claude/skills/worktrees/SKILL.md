---
name: worktrees
description: Git worktrees made by herdr. Use when a fresh worktree fails to run, build or test (missing node_modules, a cold build cache), or when asked to merge, land or finish a worktree branch.
---

# Worktrees

herdr creates each worktree at `~/.herdr/worktrees/<repo>/<branch>` and opens a workspace (a
space) for it. The main checkout stays on its own branch and is always the first entry of
`git worktree list`:

```bash
main=$(git worktree list --porcelain | head -1 | sed 's/^worktree //')
```

Read the file for the job before starting it:

- [setup.md](setup.md) - a fresh worktree is missing its gitignored dependencies or build
  cache: install them, or link the main checkout's where no tool shares them.
- [merge.md](merge.md) - merge a worktree branch into the main checkout, then remove its
  panes, checkout, branch and space.
