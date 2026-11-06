{
  lib,
  stdenv,
  autoPatchelfHook,
  copyDesktopItems,
  electron_43-bin,
  fetchFromGitHub,
  fetchPnpmDeps,
  jq,
  makeDesktopItem,
  makeWrapper,
  nodejs_24,
  nodejs-slim_24,
  pnpm_10,
  pnpmConfigHook,
  python3,
}:

let
  # Upstream pins Electron 41.3.0 in apps/desktop/package.json; nixpkgs marks
  # 41 and 42 EOL, so use the oldest supported major.
  electron = electron_43-bin;
  nodejs = nodejs_24;
  pnpm = pnpm_10.override { nodejs-slim = nodejs-slim_24; };
  # tools-pack derives this from the release channel and platform.
  namespace = "release-stable-linux";
  packagedConfig = {
    appVersion = "0.27.0";
    inherit namespace;
    nodeCommandRelative = "open-design/bin/node";
  };
in
stdenv.mkDerivation (finalAttrs: {
  pname = "open-design";
  version = packagedConfig.appVersion;

  src = fetchFromGitHub {
    owner = "nexu-io";
    repo = "open-design";
    tag = "open-design-v${finalAttrs.version}";
    hash = "sha256-KmfgKCKkikoLr3TA/rW9tLAA9YII17AjYZdCx2E9IMw=";
  };

  pnpmDeps = fetchPnpmDeps {
    inherit (finalAttrs) pname version src;
    inherit pnpm;
    fetcherVersion = 4;
    hash = "sha256-DYzYxEGH1/05yiDs+GAc+NTzboMqSusmh0cHlvFtPUE=";
  };

  nativeBuildInputs = [
    autoPatchelfHook
    copyDesktopItems
    jq
    makeWrapper
    nodejs
    pnpm
    pnpmConfigHook
    python3
  ];

  # Prebuilt sharp/libvips and onnxruntime shared objects and the bundled Vela
  # CLI; runtime shebangs resolve to the same Node as resources/open-design/bin/node.
  buildInputs = [
    (lib.getLib stdenv.cc.cc)
    nodejs-slim_24
  ];

  # The bundled Node copy is already linked against the store; only patch the
  # prebuilt addons and the Vela CLI with its OpenCode companion.
  dontAutoPatchelf = true;
  postFixup = ''
    autoPatchelf \
      "$out/share/open-design/resources/app/node_modules" \
      "$out/share/open-design/resources/open-design/bin/vela" \
      "$out/share/open-design/resources/open-design/bin/libexec"
  '';

  # OpenCode is a Bun single-file executable; strip corrupts it.
  stripExclude = [ "opencode" ];

  env = {
    ELECTRON_SKIP_BINARY_DOWNLOAD = 1;
    NEXT_TELEMETRY_DISABLED = 1;
  };

  disallowedReferences = [
    nodejs
    pnpm
    python3
  ];

  buildPhase = ''
    runHook preBuild

    # Mirrors WORKSPACE_BUILD_COMMANDS in tools/pack/src/workspace-build.ts.
    OD_WEB_OUTPUT_MODE=server OD_WEB_TYPECHECK=external \
      NODE_OPTIONS=--max-old-space-size=4096 \
      sh -euc '
        pnpm --filter "@open-design/dsh-runtime..." --workspace-concurrency=1 --if-present run build
        pnpm --filter "@open-design/packaged^..." --workspace-concurrency=1 --if-present run build
        pnpm --filter @open-design/web run build:sidecar
        pnpm --filter @open-design/packaged run build
      '

    # tools-pack assembles the app with an unlocked `npm install`; deploy the
    # same closure from the offline store instead.
    pnpm --filter @open-design/packaged deploy \
      --prod --offline --ignore-scripts \
      --config.inject-workspace-packages=true \
      --config.node-linker=hoisted \
      app

    # Without web sources next.config.ts skips fingerprinting workspace files
    # the packaged server does not have. Like tools-pack, never ship browser
    # sourcemaps.
    rm -r app/node_modules/@open-design/web/src
    find app/node_modules/@open-design/web/.next -name '*.map' -delete

    # The sidecars run under Node 24, not Electron, so native addons target
    # the Node ABI. Keep only the loadable addons; the gyp intermediates
    # reference the build toolchain.
    #
    # Node >= 24.19 headers make node::ObjectWrap register environment cleanup
    # hooks, but the 24.x runtime lacks the hook registry that lets removal run
    # outside a Node context, so a Statement finalized by GC aborts the daemon
    # (nodejs/node#65446). Build against headers with the <= 24.18 ObjectWrap.
    mkdir nodedir
    cp -rL --no-preserve=mode ${nodejs}/include nodedir/include
    substituteInPlace nodedir/include/node/node_object_wrap.h \
      --replace-fail 'AddEnvironmentCleanupHook(v8::Isolate::GetCurrent(), CleanupHook, this);' "" \
      --replace-fail 'RemoveEnvironmentCleanupHook(v8::Isolate::GetCurrent(), CleanupHook, this);' ""
    export npm_config_nodedir="$PWD/nodedir"
    for addon in better-sqlite3 node-pty; do
      pushd "app/node_modules/$addon"
      ${nodejs}/lib/node_modules/npm/bin/node-gyp-bin/node-gyp rebuild --release
      find build -mindepth 1 -maxdepth 1 ! -name Release -exec rm -rf {} +
      find build/Release -mindepth 1 -maxdepth 1 ! -name '*.node' -exec rm -rf {} +
      find . -name '*.target.mk' -delete
      popd
    done
    rm -r \
      app/node_modules/better-sqlite3/build/Release/test_extension.node \
      app/node_modules/better-sqlite3/deps \
      app/node_modules/node-pty/prebuilds

    # Drop prebuilt binaries for other platforms.
    find app/node_modules/onnxruntime-node/bin/napi-v3 -mindepth 1 -maxdepth 1 ! -name linux -exec rm -rf {} +
    find app/node_modules/onnxruntime-node/bin/napi-v3/linux -mindepth 1 -maxdepth 1 \
      ! -name "$(node -p process.arch)" -exec rm -rf {} +

    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall

    resources="$out/share/open-design/resources"
    mkdir -p "$out/bin" "$resources"

    # Electron app root, as written by writeAssembledApp in tools-pack.
    jq '.name = "open-design-packaged-app"
      | .productName = "Open Design"
      | .main = "./main.cjs"' \
      app/package.json > app/package.json.new
    mv app/package.json.new app/package.json
    cp apps/desktop/dist/main/preload.cjs app/preload.cjs
    # Electron reports its own store path as resourcesPath; point it at the
    # extraResources tree next to the app, where electron-builder puts it.
    # The property is read-only but configurable.
    cat > app/main.cjs <<'EOF'
    Object.defineProperty(process, "resourcesPath", {
      value: require("node:path").dirname(__dirname),
      enumerable: true,
      configurable: true,
    });
    import("./dist/index.mjs").catch((error) => {
      console.error("packaged entry failed", error);
      process.exit(1);
    });
    EOF
    mv app "$resources/app"

    # extraResources, as written by copyResourceTree and copyOptionalVelaCliBinary
    # in tools-pack. Nested pnpm calls use npm_execpath; without it they fall
    # back to corepack. The Vela CLI backs the first-party AMR provider and its
    # sign-in; strict validation runs it, which the unpatched binary cannot.
    npm_execpath="$(command -v pnpm)" OD_NIX_RESOURCE_ROOT="$resources/open-design" \
      pnpm exec tsx --eval '
      import { copyBundledResourceTrees, packBundledDshRuntime } from "./tools/pack/src/resources/index.ts";
      import { copyOptionalVelaCliBinary } from "./tools/pack/src/vela-cli.ts";
      const roots = { workspaceRoot: process.cwd(), resourceRoot: process.env.OD_NIX_RESOURCE_ROOT };
      (async () => {
        await copyBundledResourceTrees(roots);
        await packBundledDshRuntime(roots);
        await copyOptionalVelaCliBinary({ platform: "linux", resourceRoot: roots.resourceRoot });
      })().catch((error) => {
        console.error(error);
        process.exit(1);
      });
    '
    test -x "$resources/open-design/bin/vela"
    test -x "$resources/open-design/bin/libexec/opencode/opencode"
    # A copy, not a symlink: the daemon trusts resources under the directory
    # its execPath sits in (resolveProcessResourcesPath in daemon-paths.ts).
    install -Dm755 ${lib.getExe nodejs-slim_24} "$resources/open-design/bin/node"
    echo ${lib.escapeShellArg (builtins.toJSON packagedConfig)} > "$resources/open-design-config.json"
    cp apps/desktop/vendor/dom-to-pptx/dom-to-pptx.bundle.js.gz "$resources/"

    makeWrapper ${lib.getExe electron} "$out/bin/open-design" \
      --inherit-argv0 \
      --unset ELECTRON_RUN_AS_NODE \
      --set ELECTRON_FORCE_IS_PACKAGED 1 \
      --add-flags "$resources/app" \
      --add-flags "\''${NIXOS_OZONE_WL:+\''${WAYLAND_DISPLAY:+--ozone-platform-hint=auto --enable-features=WaylandWindowDecorations --enable-wayland-ime=true}}"

    install -Dm644 tools/pack/resources/linux/icon.png \
      "$out/share/icons/hicolor/512x512/apps/open-design.png"

    runHook postInstall
  '';

  desktopItems = [
    (makeDesktopItem {
      name = "open-design";
      desktopName = "Open Design";
      genericName = "Open Design";
      comment = "Local-first AI design workspace";
      exec = "open-design %U";
      icon = "open-design";
      startupWMClass = "Open Design";
      categories = [
        "Development"
        "Utility"
      ];
      mimeTypes = [ "x-scheme-handler/od" ];
    })
  ];

  passthru = {
    inherit electron nodejs namespace;
  };

  meta = {
    description = "Local-first AI design workspace driven by your coding agent";
    homepage = "https://github.com/nexu-io/open-design";
    license = lib.licenses.asl20;
    mainProgram = "open-design";
    platforms = [
      "x86_64-linux"
      "aarch64-linux"
    ];
  };
})
