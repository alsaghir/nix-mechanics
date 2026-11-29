# mdBook preprocessor that replaces every %%key%% in the chapters with its
# value from refs.nix. An unknown key fails the build.
{ pkgs }:
let
  refs = pkgs.writeText "refs.json" (builtins.toJSON (import ./refs.nix));
in
pkgs.writeShellApplication {
  name = "mdbook-refs";
  runtimeInputs = [ pkgs.jq ];
  text = ''
    # mdBook asks first whether a renderer is supported; every one is.
    if [ "''${1:-}" = supports ]; then
      exit 0
    fi

    # stdin is [context, book]; stdout must be the book.
    jq --slurpfile refs ${refs} '
      $refs[0] as $refs
      | .[1]
      | walk(
          if type == "object" and (.content | type) == "string" then
            (.source_path // .path) as $page
            | .content |= gsub("%%(?<key>[a-z0-9-]+)%%";
                $refs[.key] // error("unknown ref %%\(.key)%% in \($page)"))
          else
            .
          end
        )
    '
  '';
}
