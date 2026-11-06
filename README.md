# opendesign

This flake packages the [OpenDesign](https://github.com/nexu-io/open-design)
Electron desktop client (`nexu-io/open-design`, tag `open-design-v0.27.0`)
for `x86_64-linux` and `aarch64-linux`. Upstream publishes no Linux release
asset for 0.27.0 and retired its own Nix flake, so this package builds the
client from source.

## Run or build

```console
nix build --accept-flake-config .#open-design
nix run --accept-flake-config .
```

The flake's `nixConfig` adds the `od.cachix.org` and `cache.asnk.io`
binary caches. The `Build and cache` Forgejo workflow
(`.forgejo/workflows/cache.yaml`) builds `x86_64-linux` on every push to
`main`. It uploads to Cachix with the `CACHIX_AUTH_TOKEN` repository secret,
and to niks3 (`amber.asnk.io`, served as `cache.asnk.io`) through Forgejo
OIDC.

## NixOS

```nix
{
  inputs.opendesign.url = "git+https://forge.asnk.io/sugar/opendesign";

  outputs = { nixpkgs, opendesign, ... }: {
    nixosConfigurations.my-host = nixpkgs.lib.nixosSystem {
      system = "x86_64-linux";
      modules = [
        opendesign.nixosModules.default
        ({ pkgs, ... }: {
          programs.open-design = {
            enable = true;
            # Optional: agent CLIs and tools OpenDesign should find on PATH.
            extraPackages = [ pkgs.git ];
            # Optional: provider hosts that resolve to private IPs.
            allowedInternalHosts = [ "pica" ];
          };
        })
      ];
    };
  };
}
```

## Home Manager

```nix
{
  inputs.opendesign.url = "git+https://forge.asnk.io/sugar/opendesign";

  outputs = { home-manager, nixpkgs, opendesign, ... }: {
    homeConfigurations.me = home-manager.lib.homeManagerConfiguration {
      pkgs = nixpkgs.legacyPackages.x86_64-linux;
      modules = [
        opendesign.homeModules.default
        ({ pkgs, ... }: {
          programs.open-design = {
            enable = true;
            extraPackages = [ pkgs.git ];
          };
        })
      ];
    };
  };
}
```

Both modules take the same `programs.open-design` options. The NixOS module
installs into `environment.systemPackages`; the Home Manager module installs
into `home.packages`. `programs.open-design.finalPackage` is the installed
package, wrapped with the options below.

- `extraPackages` is prepended to the client's PATH, for agent CLIs and tools.
- `allowedInternalHosts` is exported as `OD_ALLOWED_INTERNAL_HOSTS`. OpenDesign
  rejects provider base URLs that resolve to private addresses (LAN,
  Tailscale) with "Access forbidden. Verify your account, region, or
  organization." List the exact hostname or IP used in the base URL; CIDR
  ranges are ignored. Loopback is always allowed.

`overlays.default` adds `pkgs.open-design`.

## Build

`package.nix` follows upstream `tools-pack linux build --to dir --portable`
without network access:

- The pnpm workspace is installed from `fetchPnpmDeps` and built with
  upstream's `WORKSPACE_BUILD_COMMANDS` (Next.js in server mode).
- Upstream assembles the app with an unlocked `npm install`. This package uses
  `pnpm deploy` from the locked store instead, with a hoisted `node_modules`.
- `better-sqlite3` and `node-pty` are compiled against Node 24. The daemon and
  web sidecars run under `resources/open-design/bin/node`, a copy of
  `nodejs-slim_24`, not under Electron.
- The resource tree (skills, design systems, templates, plugins, DSH runtime)
  comes from upstream's own `copyBundledResourceTrees` and
  `packBundledDshRuntime`.
- The prebuilt Vela CLI and its OpenCode companion from
  `@powerformer/vela-cli` are copied with upstream's
  `copyOptionalVelaCliBinary` into `resources/open-design/bin` and patched
  with `autoPatchelf`. They back the first-party AMR provider and its sign-in.
  OpenCode is a Bun single-file executable and is excluded from stripping.
- The app runs on nixpkgs Electron. The generated `main.cjs` points
  `process.resourcesPath` at `share/open-design/resources`, where
  electron-builder would have put `extraResources`.

## Differences from upstream builds

- Electron 43 instead of upstream's 41.3.0: nixpkgs marks 41 and 42 EOL.
- No PostHog key, telemetry relay, or Vela/AMR web URLs. Official builds embed
  these from CI secrets, so team and cloud features that need them stay
  dormant, as in any fork build.
- No auto-updater. Upstream does not support package-launcher updates on Linux.
- Web sources and browser sourcemaps are left out of the deployed
  `@open-design/web` package. With `src/` present, `next.config.ts` tries to
  hash workspace files that a packaged install does not contain, and the web
  sidecar fails to start.

## Runtime

- State is stored in `~/.config/Open Design/namespaces/release-stable-linux/`.
- OpenDesign drives coding-agent CLIs (`claude`, `codex`, `opencode`, ...) it
  finds on `PATH`. It also searches `~/.nix-profile/bin`,
  `/run/current-system/sw/bin`, and the default Nix profile.
- The `od://` URL scheme is registered through the desktop entry.

## Updating

Bump `appVersion` in `package.nix`, then refresh `src.hash` and
`pnpmDeps.hash`. Compare upstream `package.json` (`engines`,
`packageManager`) and the Electron version in `apps/desktop/package.json`
with the nixpkgs attributes used in `package.nix`.
