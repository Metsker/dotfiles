# Merge a worktree

Merge from the main checkout. git refuses to check out a branch a worktree already holds, so
the main checkout stays on the target branch throughout.

## Merge

1. In the worktree, commit everything (`writing-commit-messages` skill).
2. Still in the worktree, `git rebase <target>`, so conflicts get resolved where the broken
   state is isolated.
3. Review with `git diff <target>...<branch>` (three dots: against the merge base).
4. From the main checkout, `git merge --ff-only <branch>`. It refuses, rather than make a
   surprise merge commit, when the rebase was skipped or incomplete.

Clean up next, in the same turn.

## Clean up

Every merge ends with cleanup, unless the user asked to keep the worktree or plans more work
on the branch. Cleanup is four parts, all of them yours: the panes, the checkout, the branch,
the space. Closing the space ends the pane this session may run in, and it is still part of the
job: the merge has landed, and what is left is an empty room. Print the report, then close, in
the same turn - the report is what makes closing unasked safe.

`herdr worktree list` prints `path`, `branch` and `open_workspace_id` for every worktree of the
repo, which is every value below. Run from the main checkout, in order:

1. Close every pane of the worktree's space except this one, so no process outlives the
   checkout (why below). When this session lives in another space, nothing matches `$self`
   and every pane closes:

   ```bash
   self=$(herdr pane current | jq -r .result.pane.pane_id)
   herdr pane list --workspace <id> |
     jq -r --arg self "$self" '.result.panes[] | select(.pane_id != $self) | .pane_id' |
     xargs -r -n1 herdr pane close
   ```

2. Report, then remove the checkout, delete the branch and close the space as one chained call:

   ```bash
   git worktree remove --force <path> && git branch -d <branch> && herdr workspace close <id>
   ```

   One call, because a session started in the worktree has the checkout as its project
   directory: once it is gone, a hook that needs it can refuse every later call (context-mode
   answers `NO_GIT_DIR`), so a separate close never runs. `-d` refuses an unmerged branch, and
   the `&&` then keeps the space open.

Variants:

- Keep the branch: `herdr worktree remove --workspace <id> --force` removes panes, checkout
  and space in one command, and the panes die before any branch delete could run.
- Keep the files: `herdr workspace close <id>` alone; reopen later with
  `herdr worktree open --cwd <repo> --branch <branch>`.
- A worktree directory deleted by hand: `git worktree prune`.

### Why the panes go first

A process still running in the space writes into the path `git worktree remove` just
deleted. Vite resolves its cache dir per config load: with `package.json` gone it falls back
from `node_modules/.vite` to `<root>/.vite` and `mkdir -p`s the whole worktree path. Tiled
drops a `.tiled-session` on exit. The directory comes back holding only cache, unknown to git.

To find such leftovers (a live worktree always has a `.git` file, and `-not -name '.*'` spares
shared caches like `<repo>/.cache` from setup.md):

```bash
find ~/.herdr/worktrees -mindepth 2 -maxdepth 2 -type d -not -name '.*' '!' -exec test -e {}/.git ';' -print
```

Check the list, then swap `-print` for `-exec rm -rf {} +`. The path is outside the project, so
auto mode stops for approval: ask for it.

## After a merge in the dotfiles repo

- A `config/nvim` bump arrives as a gitlink only: run `git submodule update --init` in the main
  checkout.
- Nothing from a worktree reaches the system before the merge: `nh os switch` builds
  `NH_FLAKE` (`~/dotfiles`) from any directory, and every `~/.config` link points into the main
  checkout. A merged `.nix` or `scripts/` change still needs `nh os switch`.
