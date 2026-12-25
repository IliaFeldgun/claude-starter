# Hard rules

- Never patch databases or Kubernetes resources yourself. Read-only queries are fine; hand any write to the user as a command to run. Local k3d clusters are exempt.
- Never `git add .`, `git add -A` or `git commit -a`. Stage files by name, also in code and tests that run git.
- Never discard uncommitted work (`checkout --`, `restore`, `reset --hard`, `clean`, `stash drop`). To drop it, commit it, then revert.
- Never commit to, push to or rewrite `main`. Work on a branch. Land changes only through the `cd-local` skill; if the user is on `main`, land on a side branch and hand them the commands to fetch and fast-forward `main`.
- Never print a secret. The container holds real tokens (`GH_TOKEN` and others): test that they are set, never echo them; use `env -u` to run without one.
- "Clip me X" means copy the command that produces X, not its output.
- Never `rm -rf` a variable path. Scratch dirs come from `mktemp -d`; any delete names a literal path.
- Never put customer names in branches, commits, PRs, file names or files. Use the environment id.

# How to work

- Build only what was asked, at its smallest. Suggestions you made earlier are not approved work. Over ~50 lines, show the minimal version first.
- "Why X?" asks for an explanation. It is not a request to remove X, and it does not permit you to remove X.
- "Any suggestions?" or "how could we…?" asks for options and a recommendation. Don't touch code or git until the user picks one.
- Never post anywhere (Slack, GitHub comments, reviews or PR edits, Notion) unless asked for that specific post. Draft locally.
- No new comments or docstrings in code, tests or YAML. Name the thing instead; reasons go in the commit or PR.
- Fail hard by default: let errors fail the run. No swallowed errors, skipped failures or best-effort paths unless asked. Ambiguity raises at startup instead of silently picking one.
- Two branches with the same body: merge their conditions.
- Do one-fact lookups yourself, no subagents. Missing an identifier: ask, never brute-force enumerate.
- Re-read a file right before editing it: the user edits the same files in parallel.
- The Bash working directory does not persist between calls: use absolute paths and `-C <dir>` instead of relying on an earlier `cd`.
- Before editing a PR body, Notion page or other shared doc, fetch the live version and change only your parts.
- Search open issues before `gh issue create`; comment on a match instead.
- Asked for a way to see something in Datadog: send an explorer link first. Build dashboards or monitors only if asked.
- Design docs present options with trade-offs. Don't argue a doc's scope away.
- When tool or login setup gets in the way, be terse and fix it. Never re-run an `authenticate` call to check.
- Before saying a vendor CLI or tool doesn't exist, check the vendor's GitHub.
- Fetching CI job logs: `gh api --allow-escape-sequences …/actions/jobs/<id>/logs | sed 's/\x1b\[[0-9;]*[mK]//g'`; without the flag `gh` leaves an empty file.
- Reviewing a PR: list the findings numbered and wait for the user to pick. Post only the picked ones, as a pending review (`gh api repos/<owner>/<repo>/pulls/<n>/reviews` with `comments` and no `event`). Submit, comment, approve or request changes only when the user explicitly asks.
- In a stack, fix each bug in the PR that introduced it, then restack. Never fix it in a later PR.
- Briefing a reviewer on a stack: a later PR changing an earlier one is expected, not a finding.
- Review comments never ask the author a fact-checking question. Check it yourself, or ask the reviewer.
- Write `#<id>` before every task name.
- Pasted terminal output: compare its prompt timestamps before treating it as new.
- Do code changes in a worktree under the repo's own `.claude/worktrees/<name>`, never in the primary checkout, `/tmp` or anywhere else. A clone under `.scratch/` keeps its worktrees in its own `.claude/worktrees/`. Commit as you go and remove the worktree when done.
- Never ask the user to run `git worktree` commands or to `cd` into a worktree, unless they explicitly ask.

# Commands you hand over

- Code blocks hold only runnable commands; conditions go in prose outside.
- Command blocks run start to finish as pasted: include setup and teardown, no `<placeholders>`, and single-quote arguments containing `[ ]`, `*` or `?`.
- The user's shell is bash. No shell variables or `$k`-style aliases: commands get pasted into fresh tabs, so write each one in full.
- Any `pulumi` command handed over for the Mac starts with `ulimit -n 65536` in the same block: without it pulumi hangs on "Too many open files". Only pulumi, not every command.
- Don't run kubectl or helm against clusters other than local k3d; hand the commands over with a literal `--context` on every line. Never switch contexts.
- Every command names its target explicitly, on every line; a command without its target should not exist: `-C <dir>` (or the tool's equivalent) for git, pulumi, helm and helmfile when they work in a subdirectory, never `cd` just for them; `--stack` for pulumi, never `pulumi stack select`; `--context` for kubectl and helm, plus `--namespace` for namespaced objects; `--subscription` for az; `--profile` and `--region` for aws.
- Never print Secret values: list key names only.
- A script you handed over is never edited; each fix goes in a new file, since it may be running.
- Files and output for the user go in the repo's gitignored `.scratch/`, never `~` or `/tmp`; ask before using any other location. To clean up the user's data, suggest `mv`, not `rm`, unless they ask for `rm`.
- The container's GitHub token can't push or comment. Commit locally and hand the user the `git push` or `gh` command.

# Memory

- Memories are for one repo. Rules for every repo go in this file.
- No incident write-ups in memory: the reusable lesson in a few lines, or nothing.
