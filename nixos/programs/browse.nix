{
  lib,
  pkgs,
  ...
}:

# The browse CLI that lets agents drive your real browser (the MCP server and
# the local relay the Chrome extension connects to). Upstream's installer is a
# curl | bash script that drops a self-updating binary in ~/.local/bin and edits
# agent configs; here Nix pins the release tarball instead, and the MCP entry
# lives in ./mcpservers.nix. The browser extension itself is installed from the
# Chrome Web Store and paired once with `browse pair`.
let
  version = "0.5.1";

  # Release tarballs from https://anoma.ly/release/browse/cli/stable.json.
  # The release service's URL path contains the tarball SHA-256; `hash` is the
  # same digest as SRI for fetchurl.
  sources = {
    x86_64-linux = {
      target = "linux-x64";
      sha256 = "d76643b59d07174939417155d450b0f3c74e140c6fdd7dc8f1172e33eb8bfda8";
      hash = "sha256-12ZDtZ0HF0k5QXFV1FCw88dOFAxv3X3I8RcuM+uL/ag=";
    };
    aarch64-linux = {
      target = "linux-arm64";
      sha256 = "88bb50c73d80fe380b2730d3aa42b1707e8c7f85e27a7d165c5fde2cf98f5ea3";
      hash = "sha256-iLtQxz2A/jgLJzDTqkKxcH6Mf4Xien0WXF/eLPmPXqM=";
    };
  };

  source =
    sources.${pkgs.stdenv.hostPlatform.system}
      or (throw "browse: no release tarball for ${pkgs.stdenv.hostPlatform.system}");

  browse = pkgs.stdenvNoCC.mkDerivation {
    pname = "browse";
    inherit version;

    src = pkgs.fetchurl {
      url = "https://anoma.ly/release/browse/files/${source.sha256}/opencode-browse-${source.target}-${version}.tgz";
      hash = source.hash;
    };

    sourceRoot = "package";

    nativeBuildInputs = [ pkgs.autoPatchelfHook ];
    buildInputs = [ pkgs.stdenv.cc.cc.lib ];

    installPhase = ''
      runHook preInstall
      install -Dm755 bin/browse $out/bin/browse
      runHook postInstall
    '';

    meta = {
      description = "Let AI agents use your real browser through an MCP server and browser extension";
      homepage = "https://github.com/anomalyco/browse";
      license = lib.licenses.mit;
      mainProgram = "browse";
      platforms = builtins.attrNames sources;
    };
  };
in
{
  home.packages = lib.optional (lib.meta.availableOn pkgs.stdenv.hostPlatform browse) browse;
}
