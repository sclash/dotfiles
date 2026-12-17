{ pkgs }: pkgs.stdenvNoCC.mkDerivation rec {
  pname = "openresearch-cli"; version = "0.2.32";
  src = pkgs.fetchurl {
    url = "https://github.com/alphaXiv/OpenResearch/releases/download/v${version}/openresearch-cli-x86_64-unknown-linux-musl.tar.gz";
    sha256 = "sha256-ficVFr1ji/qriwGm/43sCRNX+uB6MY1VmdyKH0D6228=";
    # sha256 = pkgs.lib.fakeSha256;
  };
  dontUnpack = false;
  installPhase = ''install -Dm755 orx $out/bin/orx'';
  # The release tarball above is an x86_64 binary.
  meta.platforms = [ "x86_64-linux" ];
}
