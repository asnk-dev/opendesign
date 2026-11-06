# Agent Rules

## Project

This repository packages the upstream
[nexu-io/open-design](https://github.com/nexu-io/open-design) Electron desktop
client for NixOS. It contains no application source; upstream is fetched by
tag in `package.nix`.

- `package.nix` builds the pnpm workspace offline and assembles the Electron
  app the way upstream `tools/pack/src/linux.ts` does.
- `module-common.nix` defines the shared `programs.open-design` options;
  `nixos-module.nix` and `home-manager-module.nix` install its
  `finalPackage`. `tests/module-check.nix` and
  `tests/home-manager-check.nix` evaluate them.
- `patches/` holds Nix-specific upstream patches. Keep each one minimal and
  named `nix-<purpose>.patch`.
- When bumping upstream, update `version`, `src.hash`, and `pnpmDeps.hash`
  together. Check `engines`/`packageManager` in upstream `package.json` and the
  Electron major in `apps/desktop/package.json` against the nixpkgs attributes
  used in `package.nix`.
- Validate with `just check` (or `nix flake check`) and smoke-test with
  `just run` before handing off.

## Parallel Work and Git Worktrees

- Give every sub-agent a concrete scope and exclusive file ownership. Keep
  dependent work sequential and never let multiple writers edit the same path.
- Use a dedicated branch and Git worktree for each parallel writer
  once the shared baseline is committed and clean.
- Before that baseline exists, parallelize read-only analysis or assign writers
  disjoint paths in the primary worktree; never let two agents edit one file.
- Workers do not stage, commit, merge, cherry-pick, or open human-review rounds.
- The lead reconciles every worktree, the canonical ledgers, and the final diff
  before asking for review.
- Preserve unrelated user changes and identify the branch, worktree, files, and
  checks in every handoff.

## Human Review and Git Authorization

All changes must be reviewed by a human before delivery.

- Never run `git add`, `git commit`, `git push`, `git merge`, `git cherry-pick`,
  or a history-rewriting command on your own initiative. Preserve files the user
  already staged, but do not stage new agent-authored changes without approval.
  Flakes only see tracked files; evaluate untracked work with `path:.` (for
  example `nix build path:.#open-design`) instead of staging it.
- After editing, present the changed behavior, validation, risks, and unresolved
  checklist items. A completed implementation is not permission to commit.
- Never perform irreversible or destructive operations outside the requested
  scope without explicit human confirmation.

After explicit approval, commits must be signed off and follow:
`type(scope): subject`.

- Use `git commit -s` so the `Signed-off-by:` trailer is present.
- Use a lowercase imperative subject with no trailing period and a meaningful
  scope such as `package`, `module`, `patches`, `flake`, `ci`, `docs`,
  `agents`, or `tooling`.
- Never add a `Co-authored-by:` trailer.
