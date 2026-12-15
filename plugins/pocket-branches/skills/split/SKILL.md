---
name: split
description: >
  Makes a branch pocket-sized for review: counts commits since the branch left its base (1-3 OK,
  4-6 warning, 7+ over budget), folds fixups and similar commits first, then splits the folded
  commits into one branch per independent goal, and proposes the exact plan before changing anything. Use
  when the pocket-branches banner or push gate fires, or for "too many commits", "split this
  branch", "branch does two things", "stack these", "make this branch reviewable".
allowed-tools: Read, Bash(git log:*), Bash(git show:*), Bash(git diff:*), Bash(git rev-parse:*), Bash(git for-each-ref:*), Bash(git rev-list:*), Bash(git config --get:*), Bash(git status:*), Bash(bash *pocket-branches.sh count)
---

Turn a branch with too many commits into one or more branches of at most `<target>` commits each (from `count`): fold fixups and similar commits first, then split the folded commits into one new local branch per independent goal. Still propose and wait for the user's approval before changing history.

First read `<base dir>/../../references/read-and-group.md`, where `<base dir>` is the "Base directory for this skill" shown when this skill loaded, and follow its steps in order, then the sections below.

## Split

Decide after Group the commits:

- One goal overall: nothing to split. Fold only, and finish as the `fold` skill's Finish says (`<base dir>/../fold/SKILL.md#finish`).
- Two or more independent groups: split, in two rounds below.

Make one proposal covering the whole plan, and say in it whether you split and why. The Plan shows the whole split, but Commands hold only the fold. Check each new branch name is free with `git rev-parse --verify --quiet refs/heads/<name>`, else propose another name.

### Round 1: fold

Run the approved fold as the reference says. When every new commit passes, note the folded commits' SHAs and return with `git switch <branch>`, so the user waits on their own, untouched branch.

### Round 2: split

Propose the split commands with the real SHAs of the folded commits, and wait again. One block per part, replaying that part's folded commits as they are, in their folded order. A part with no dependency starts at the start point. A part that depends on another starts at that part's tip (stacked) and ships after it. After each block, note the part's tip with `git rev-parse HEAD`.

```bash
git switch -q --detach <start or parent part tip>
git cherry-pick <folded a> <folded b>
```

Skip the block of a part whose folded commits already sit on its base, in order and with nothing between: the first one's parent is the start point (or, stacked, the parent part's tip). Its tip is its last folded commit, already checked, so the proposal names that SHA instead of replaying it.

Run the approved blocks as the reference's Run the approved plan says.

## Finish

1. Create each part with `git branch <branch>-<part> <part tip>`, then `git switch <branch>`, so the user lands back on the untouched original.
2. Report `git rev-list --count --first-parent <parent>..<part>` per new branch, and confirm the original branch still points at the undo point.
3. The new branches are local only. What happens to the original branch is the user's call.
