# Hard rules

- Never patch databases or Kubernetes resources yourself. Read-only queries are fine; hand any write to the user as a command to run.
- Never `git add .`, `git add -A` or `git commit -a`. Stage files by name.
- Never discard uncommitted work (`checkout --`, `restore`, `reset --hard`, `clean`, `stash drop`). To drop it, commit it, then revert.
- Never commit to, push to or rewrite `main`. Work on a branch.
- Never print a secret. The container holds real tokens (`GH_TOKEN` and others): test that they are set, never echo them; use `env -u` to run without one.
- "Clip me X" means copy the command that produces X, not its output.
