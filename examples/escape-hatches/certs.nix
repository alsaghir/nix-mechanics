{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.myConfig.certs;

  # Interpolate path values so repo PEMs are copied into the Nix store.
  baseBundle = pkgs.runCommand "ca-bundle.crt" { } ''
    cat ${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt ${
      lib.concatMapStringsSep " " (f: "${f}") cfg.extraCertificateFiles
    } > $out
  '';

  rebuild = pkgs.writeShellApplication {
    name = "ca-bundle-rebuild";
    runtimeInputs = [ pkgs.coreutils ];
    text = ''
      bundle=${lib.escapeShellArg cfg.bundlePath}
      mkdir -p "$(dirname "$bundle")"
      tmp="$(mktemp "$bundle.XXXXXX")"
      cat ${baseBundle} > "$tmp"
      runtime=(${lib.escapeShellArgs cfg.runtimeCertificateFiles})
      for f in "''${runtime[@]}"; do
        if [ -s "$f" ]; then cat "$f" >> "$tmp"; fi
      done
      chmod 0644 "$tmp"
      mv -f "$tmp" "$bundle"
    '';
  };
in
{
  options.myConfig.certs = {
    enable = lib.mkEnableOption "layered immutable + runtime CA bundle";

    extraCertificateFiles = lib.mkOption {
      type = lib.types.listOf lib.types.path;
      default = [ ];
      description = "Repo PEM files appended to the immutable base bundle.";
    };

    runtimeCertificateFiles = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "Mutable PEM paths outside the store appended when present.";
    };

    bundlePath = lib.mkOption {
      type = lib.types.str;
      default = "${config.xdg.stateHome}/ca-bundle.pem";
      defaultText = lib.literalExpression ''"''${config.xdg.stateHome}/ca-bundle.pem"'';
      description = "Derived CA bundle path referenced by TLS environment variables.";
    };
  };

  config = lib.mkIf cfg.enable {
    home.packages = [ rebuild ];

    home.sessionVariables = lib.genAttrs [
      "SSL_CERT_FILE"
      "NIX_SSL_CERT_FILE"
      "CURL_CA_BUNDLE"
      "GIT_SSL_CAINFO"
      "NODE_EXTRA_CA_CERTS"
    ] (_: cfg.bundlePath);

    home.activation.caBundle = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      run ${lib.getExe rebuild}
    '';
  };
}
