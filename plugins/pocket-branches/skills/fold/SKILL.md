---
name: fold
description: >
  Folds related commits on the current branch down to at most 3, keeping distinct reviewable
  steps separate, by proposing cherry-pick commands and running them once the user approves.
  Use for "fold commits", "squash before review" or "too many fixups".
allowed-tools: Read, Bash(git log:*), Bash(git show:*), Bash(git diff:*), Bash(git rev-parse:*), Bash(git for-each-ref:*), Bash(git rev-list:*), Bash(git config --get:*), Bash(git status:*), Bash(bash *pocket-branches.sh count)
---

Fold the current branch down to at most `<target>` commits (from `count`) by folding fixups and same-intent commits into the commit they belong to.

First read `<base dir>/../../references/read-and-group.md`, where `<base dir>` is the "Base directory for this skill" shown when this skill loaded, and follow its steps in order, then the sections below.

## Fold

If the groups are independent and folding only fixups and same-intent commits cannot reach `<target>`, say so and suggest `/pocket-branches:split` instead of folding unrelated work together.

## Finish

1. Move the branch to the result with `git switch -C <branch>`. `git reset --hard <undo point>` on `<branch>` undoes it.
2. Run `count` again and report it.
3. If `git rev-parse --abbrev-ref --symbolic-full-name @{upstream}` succeeds, tell the user the branch now differs from its remote and the force push (`git push --force-with-lease`) is theirs to run.
