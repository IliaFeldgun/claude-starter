---
name: sign-commits
description: Hand the user the commands that rebase, sign with their YubiKey and push a finished branch from their Mac, and resolve the conflicts when that rebase aborts. Use whenever a branch is ready to push, or the user says "sign", "re-sign", "how do I push this", "the rebase conflicted" or "it aborted".
---

# sign-commits

Commits made in this container are unsigned, and only the user's Mac has the YubiKey. The user signs once, when the branch is final, not on every commit.

## Hand over

First remove your worktree for the branch: git refuses to rebase a branch that is checked out in one. Then give the user these two blocks, to run from the repo's folder on the Mac, with the real branch name in place of `BRANCH` and the PR's target in place of `main`:

```bash
git -C . fetch origin && git -C . rebase -f -S origin/main BRANCH || git -C . rebase --abort
```

After it says "Successfully rebased":

```bash
git -C . push --force-with-lease -u origin BRANCH
```

Tell them that they may have to tap once per commit, that uncommitted edits block the rebase, and that it leaves them on `BRANCH`. `-f` is required: without it an up-to-date branch is not signed.

For a stack, use the top branch and add `--update-refs`, then push every branch in the stack.

## When it aborts

The abort put the branch back as it was. Read the error: only a `CONFLICT` is yours to resolve. A signing error means the YubiKey or its agent, and uncommitted edits are the user's to commit.

1. Fetch, then create a worktree on a temporary branch from `BRANCH`, because the user's checkout may be on `BRANCH`.
2. Rebase the temporary branch onto `origin/main`, resolve the conflicts and run the tests. Leave the commits unsigned.
3. Move `BRANCH` to the result: `git -C <repo> reset --keep <temporary branch>` if it is checked out there, otherwise `git -C <repo> branch -f BRANCH <temporary branch>`. If `reset --keep` refuses, stop and tell the user which uncommitted edits are in the way.
4. Remove the worktree and the temporary branch, summarize how each conflict was resolved, and hand over the same two blocks again.
