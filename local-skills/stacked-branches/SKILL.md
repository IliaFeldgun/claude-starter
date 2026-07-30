---
name: stacked-branches
description: Build and maintain a stack of dependent branches (each one a small PR on top of the last) using cherry-pick for every single commit — never rebase. Triggers when the user says "stacked branches", "stack this", "split this branch into PRs", "make a stack", "restack", "branch on top of my branch", "stacked PRs", or otherwise wants a chain of dependent branches created, split, or re-based onto a moved parent.
---

# stacked-branches

A **stack** is an ordered chain of branches where each is based on the tip of the one below it, so each becomes a small, reviewable PR:

```
main ──▶ st/1-schema ──▶ st/2-api ──▶ st/3-ui
```

Every operation in this skill — building the stack, adding to it, rebuilding it after a lower branch changes — is done by **cherry-picking one commit at a time**.

## The one hard rule: cherry-pick, never rebase

**Do not run `git rebase` in any form.** Not `git rebase <base>`, not `git rebase -i`, not `git rebase --onto`, not `git pull --rebase`, not `-c pull.rebase=true`, and not tooling that rebases under the hood (`gt`/Graphite restack, `git machete traverse`, `git absorb`, `git-branchless move`). If the user explicitly asks for a rebase, say that this skill replays commit-by-commit instead and do that.

Why: a rebase replays an opaque range in one shot. When it stops on conflict number three of nine, there is no reliable way to see which commit you are on, what is already applied, or what is left — and a mistaken `--continue`/`--abort` silently loses work. Cherry-pick makes every step explicit: one named sha, one apply, one verifiable result. You always know exactly where you are, and a bad pick costs you one commit, not the whole operation.

## Always write the manifest first

Rebuilding a stack **destroys the branch refs you need to read commits from**. Before touching anything, record the shas and make backup refs so the objects survive:

```bash
base=main                                  # or origin/main — the stack's base
stack=(st/1-schema st/2-api st/3-ui)       # bottom → top, in order

parent=$base
for b in "${stack[@]}"; do
  echo "== $b (on $parent)"
  git log --reverse --format='%H %s' "$parent..$b"   # commits owned by this branch
  git branch -f "backup/$b" "$b"                     # keeps objects alive
  parent=$b
done
```

Save that output to a file in the scratchpad and work from it. The shas in the manifest stay valid for cherry-picking even after you move the branch refs — that is the whole trick.

If you don't already know the stack's branch order, ask the user or derive it (`git log --oneline --graph --decorate` across the candidate branches); never guess it.

## Recipe A — split one branch into a stack

You have `feature` with N commits on top of `main` and want them grouped into PRs.

1. List them oldest-first and decide the grouping (confirm the grouping with the user if it isn't obvious):
   ```bash
   git log --reverse --format='%H %s' main..feature
   ```
2. Create each branch off the previous tip and cherry-pick its commits, **one command per commit**:
   ```bash
   git checkout -b st/1-schema main
   git cherry-pick <sha1>
   git cherry-pick <sha2>

   git checkout -b st/2-api st/1-schema
   git cherry-pick <sha3>
   ```
   Do not batch a range (`git cherry-pick A..B`) — a conflict mid-range puts you in the same blind state as a rebase.
3. Verify (see below). Leave `feature` untouched until the stack is verified; it is your backup.

## Recipe B — add a branch on top

```bash
git checkout -b st/4-docs st/3-ui      # branch off the current top
# ...work, commit normally...
```
No cherry-pick needed — new work commits directly. Cherry-pick is for *moving* commits.

## Recipe C — restack after a lower branch changes

The common case: you amended, added to, or squashed something in `st/1-schema`, so everything above it is stale.

Working bottom → top, for each branch above the one that changed:

```bash
# manifest said: st/2-api owned <shaA> <shaB>
git checkout -B st/2-api st/1-schema   # -B moves the ref to the new parent tip
git cherry-pick <shaA>
git cherry-pick <shaB>
```

Repeat for `st/3-ui` on top of the new `st/2-api`, and so on. Always use the shas from the manifest, never `$parent..$branch` computed after you started moving refs.

Same flow when the base moved (`main` advanced): rebuild the bottom branch off the new `main` first, then each one above it.

## Conflicts

```bash
git cherry-pick <sha>          # stops with CONFLICT
# resolve the files, combining both intents
git add <files>
git cherry-pick --continue     # GIT_EDITOR=true to keep the original message
```

- `git cherry-pick --abort` undoes **only that one pick** and leaves the branch at the last good commit — cheap and safe. That is the point of doing it this way.
- If the commit's change is already present in the new parent, git reports the result is empty: `git cherry-pick --skip`. Only use `--allow-empty` if the empty commit is deliberately meaningful.
- After resolving, confirm `grep -c '^<<<<<<<' <file>` is `0` and re-run the project's checks — the merged result is code neither side reviewed.
- Do not pass `-x`; the "(cherry picked from ...)" trailer is noise inside a stack.

## Verify when you're done

```bash
git diff backup/st/3-ui st/3-ui        # expect empty if the content should be unchanged
```

An empty diff at the top of the stack means the rebuild preserved the tree. If it isn't empty, explain to the user exactly why (a conflict resolution changed something, a commit was skipped) — never hand over a stack you haven't diffed.

Also check each branch is where you think it is:
```bash
git log --oneline --graph --decorate main st/1-schema st/2-api st/3-ui
```

## Stay local

This skill builds and maintains the stack **locally only**. Do not `git push`, do not force-push, do not open or retarget PRs — even though rebuilt branches would need a force push to publish. Stop when the stack is built and verified, and leave publishing to the user.

## Gotchas

- **Never rebuild a branch someone else has checked out**, without confirming first — cherry-picking rewrites the shas out from under them.
- Delete backup refs (`git branch -D backup/...`) only after the user confirms the stack is good; they are the only way back.
- When the bottom of the stack merges into `main`, don't restack the rest onto the merged commit blindly — check whether `main` already contains each commit (`git cherry main st/2-api` shows `-` for ones already upstream) and skip those.
- This skill lives in `local-skills/`, so it's baked into the image: edits here need `claude --update` to take effect.
