# Binary caches and single-command CI

This page assumes [Closures](../concepts/closures.md), [Your system as a flake](../nixos/system-as-a-flake.md), and [Managing secrets with sops-nix](../scaling/secrets.md).

Every NixOS machine can build derivations from source, or download prebuilt store paths (**substitution**) from a binary cache. Because `https://cache.nixos.org` already serves upstream `nixpkgs`, your own private S3 or Backblaze B2 cache only needs to hold what upstream cannot build: custom overlays, patched packages, and generated host configurations.

## 1. How binary caches work

A Nix binary cache is a plain static file tree with three kinds of objects:

- `nix-cache-info`: cache metadata (`StoreDir`, `WantMassQuery`, and default `Priority`).
- `<32-char-hash>.narinfo`: path metadata (`StorePath`, `URL`, `NarHash`, `NarSize`, `References`, and `Sig`).
- `nar/<hash>.nar.zst` (or `.nar.xz`): the serialized, compressed store path contents.

When Nix evaluates a derivation and computes its output store path `/nix/store/<hash>-<name>`, it queries configured `substituters` in priority order (lowest number first). If a cache returns a `.narinfo` whose `Sig` verifies against `trusted-public-keys`, Nix downloads and unpacks the NAR instead of running the builder locally.

### Generating a signing key pair

Create an Ed25519 signing key pair once on your workstation:

```sh
nix shell nixpkgs#nix -c nix key generate-secret --key-name my-cache-1 > secret-key
nix shell nixpkgs#nix -c nix key convert-secret-to-public < secret-key
```

The command prints a public key such as `my-cache-1:EXAMPLEPUBLICKEY=`. Commit **only** the public key to your flake; keep the private key encrypted in `sops` (for CI and manual uploads only — client hosts never need the signing private key).

### Substituters, priority, and `nix-daemon` credentials

Keep bucket settings in one file so NixOS hosts (readers) and CI (writer) share a single source of truth.

`lib/binary-cache.nix`:

```nix
let
  bucket = "my-nix-cache";
  endpoint = "s3.example.invalid";
  region = "us-east-005";
in
{
  inherit bucket endpoint region;
  url = "s3://${bucket}?endpoint=${endpoint}&region=${region}";
  # Public half of the signing key (private half stays encrypted in sops).
  publicKey = "my-cache-1:EXAMPLEPUBLICKEY=";
}
```

Then wire that cache into every NixOS host with `priority=60` and pass read-only S3/B2 credentials to `nix-daemon`:

`nixos/core/binary-cache.nix`:

```nix
{ config, ... }:
let
  cache = import ../../lib/binary-cache.nix;
in
{
  nix.settings = {
    # cache.nixos.org has priority 40; priority 60 queries upstream first so
    # private bucket requests stay limited to custom overlays and host configs.
    substituters = [ "${cache.url}&priority=60" ];
    trusted-public-keys = [ cache.publicKey ];
  };

  sops.secrets = {
    cache_key_id.sopsFile = ./binary-cache.yaml;
    cache_secret_key.sopsFile = ./binary-cache.yaml;
  };

  sops.templates."nix-daemon-cache.env" = {
    content = ''
      AWS_ACCESS_KEY_ID=${config.sops.placeholder.cache_key_id}
      AWS_SECRET_ACCESS_KEY=${config.sops.placeholder.cache_secret_key}
    '';
    restartUnits = [ "nix-daemon.service" ];
  };

  # "-" keeps the EnvironmentFile optional so nix-daemon boots on first install
  # before the host's SSH key is added to .sops.yaml.
  systemd.services.nix-daemon.serviceConfig.EnvironmentFile = "-${
    config.sops.templates."nix-daemon-cache.env".path
  }";
}
```

- **Why `&priority=60`:** `https://cache.nixos.org` defaults to priority `40`. Setting your bucket to `60` tells Nix to check `cache.nixos.org` first and only hit your bucket when upstream returns `404`, keeping S3/B2 API requests minimal.
- **Why `EnvironmentFile = "-..."`:** On a freshly installed host (or inside a NixOS VM test), the rendered `.env` file does not exist until the host key is added to `.sops.yaml`. See [First-boot safety for systemd services](../scaling/secrets.md#first-boot-safety-for-systemd-services).

> [!NOTE]
> Use separate bucket credentials for hosts and CI: a **read-only** key in `nixos/core/binary-cache.yaml` (shared with every host) and a **read-write** key plus `cache_signing_key` in `.github/secrets.yaml` (encrypted only to CI and your workstation). If a host lacks bucket credentials, the private substituter fails and Nix falls back to building locally.

### On a machine that isn't NixOS

There is no `nix.settings` for the system there, and the daemon ignores a cache
or key that an ordinary user adds in `~/.config/nix/nix.conf`. Add both as root,
to `/etc/nix/nix.conf` (with Determinate Nix, to `/etc/nix/nix.custom.conf`):

```ini
extra-substituters = s3://my-nix-cache?endpoint=s3.example.invalid&region=us-east-005&priority=60
extra-trusted-public-keys = my-cache-1:EXAMPLEPUBLICKEY=
```

Then run `sudo systemctl restart nix-daemon`. The daemon does the downloading,
so it also needs the bucket credentials: `sudo systemctl edit nix-daemon` and
set the same `EnvironmentFile` as above.

To let each user decide instead, write `extra-trusted-substituters` in place of
`extra-substituters`: users then turn the cache on with `extra-substituters` in
their own `nix.conf`. Don't add yourself to `trusted-users` for this; it is
[equivalent to root access](%%nix-manual-trusted-users%%).

## 2. The CI upload pipeline

Instead of pushing every store path in a system closure — which would re-upload gigabytes of `glibc`, `systemd`, and `nixpkgs` packages already hosted on `cache.nixos.org` — the pipeline builds all outputs, inspects their closures, filters out sources and upstream paths, signs only the missing derivations, and uploads in crash-safe order:

```mermaid
flowchart LR
    A["nix run .#ci"] --> B["Discover all nixosConfigurations<br/>and homeConfigurations"]
    B --> C["nix build --no-link<br/>--print-out-paths"]
    C --> D["Inspect closure<br/>(nix path-info --recursive --json)"]
    D --> E["Filter out ca != null<br/>and cache.nixos.org 200s"]
    E --> F["Sign missing paths into<br/>local cache with stub .narinfos"]
    F --> G["Upload nar/ first,<br/>then .narinfo + nix-cache-info"]
    G --> H["Hosts substitute on<br/>nh os switch"]
```

## 3. Single-command CI (`apps.<system>.ci`)

Package the entire pipeline with `pkgs.writeShellApplication` and expose it as `apps.<system>.ci`. Because GitHub Actions and your workstation run the exact same command, you can update `flake.lock`, verify every host, and populate the cache locally if GitHub is down or CI runners are slow:

```sh
nix run .#ci                   # check + build every host and user@host (upload nothing)
nix run .#ci -- --push         # ... then upload missing closure paths to the cache
nix run .#ci -- --update-lock  # update flake.lock, check, build, upload, and push main
```

`ci/default.nix`:

```nix
{
  writeShellApplication,
  coreutils,
  curl,
  findutils,
  git,
  gnused,
  jq,
  rclone,
  sops,
}:
let
  cache = import ../lib/binary-cache.nix;
in
writeShellApplication {
  name = "ci";
  # nix is intentionally omitted here so the script uses the caller's daemon/store.
  runtimeInputs = [
    coreutils
    curl
    findutils
    git
    gnused
    jq
    rclone
    sops
  ];
  text = ''
    usage() {
      echo "usage: nix run .#ci [-- --push | --update-lock]"
    }

    push=false
    update_lock=false
    for arg in "$@"; do
      case "$arg" in
        --push) push=true ;;
        --update-lock) update_lock=true; push=true ;;
        -h | --help) usage; exit 0 ;;
        *) usage >&2; exit 2 ;;
      esac
    done

    cd "$(git rev-parse --show-toplevel)"

    if $update_lock; then
      # Keep the lock update commit clean so the uploaded build matches HEAD.
      if [ -n "$(git status --porcelain)" ]; then
        echo "ci: working tree is not clean" >&2
        exit 1
      fi
      nix flake update --commit-lock-file
    fi

    nix flake check

    # Discover every NixOS host and Home Manager profile dynamically.
    targets=()
    for host in $(nix eval --json .#nixosConfigurations --apply builtins.attrNames | jq -r '.[]'); do
      targets+=(".#nixosConfigurations.$host.config.system.build.toplevel")
    done
    for home in $(nix eval --json .#homeConfigurations --apply builtins.attrNames | jq -r '.[]'); do
      targets+=(".#homeConfigurations.\"$home\".activationPackage")
    done
    outputs=$(nix build --no-link --print-out-paths "''${targets[@]}")

    $push || exit 0

    # Filter out content-addressed paths (fetched sources/tarballs) and upstream hits.
    closure=$(xargs nix path-info --recursive --json --json-format 1 <<<"$outputs")
    mapfile -t candidates < <(jq -r 'to_entries[] | select(.value.ca == null) | .key' <<<"$closure")
    # shellcheck disable=SC2016 # $1 belongs to the inner sh
    missing=$(printf '%s\n' "''${candidates[@]}" | xargs -P 32 -n 1 sh -c '
      hash=$(basename "$1" | cut -d- -f1)
      code=$(curl -s -o /dev/null -w "%{http_code}" --retry 3 "https://cache.nixos.org/$hash.narinfo")
      case "$code" in
        200) ;;
        404) echo "$1" ;;
        *) echo "ci: cache.nixos.org answered $code for $1" >&2; exit 255 ;;
      esac' _)
    mapfile -t upload < <(sort <<<"$missing" | sed '/^$/d')
    echo "ci: uploading ''${#upload[@]} of ''${#candidates[@]} closure paths"

    if [ "''${#upload[@]}" -gt 0 ]; then
      secrets=$(sops decrypt --output-type json .github/secrets.yaml)
      work=$(umask 077 && mktemp -d)
      trap 'rm -rf "$work"' EXIT
      jq -j .cache_signing_key <<<"$secrets" >"$work/key"
      AWS_ACCESS_KEY_ID=$(jq -r .cache_key_id <<<"$secrets")
      AWS_SECRET_ACCESS_KEY=$(jq -r .cache_secret_key <<<"$secrets")
      export AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY
      export RCLONE_CONFIG_CACHE_TYPE=s3 RCLONE_CONFIG_CACHE_PROVIDER=Other \
        RCLONE_CONFIG_CACHE_ENV_AUTH=true RCLONE_CONFIG_CACHE_NO_CHECK_BUCKET=true \
        RCLONE_CONFIG_CACHE_ENDPOINT=${cache.endpoint} RCLONE_CONFIG_CACHE_REGION=${cache.region}
      bucket=cache:${cache.bucket}

      # Resume cleanly by skipping paths whose .narinfo is already in the bucket.
      have=$(rclone lsf --files-only --include '*.narinfo' "$bucket")
      mapfile -t upload < <(printf '%s\n' "''${upload[@]}" |
        grep -v -F -f <(sed -n 's|^\(.*\)\.narinfo$|/nix/store/\1-|p' <<<"$have") || true)
      echo "ci: ''${#upload[@]} paths are not in the bucket yet"
    fi

    if [ "''${#upload[@]}" -gt 0 ]; then
      # Seed stub .narinfo files for upstream references so nix copy --no-recursive
      # signs only our missing paths without uploading glibc and friends.
      mkdir "$work/cache"
      # shellcheck disable=SC2016 # $ARGS is jq's
      jq -r '
        ($ARGS.positional | map({(.): true}) | add) as $up
        | to_entries[] | select($up[.key] | not)
        | [(.key | ltrimstr("/nix/store/") | .[0:32]), .key, .value.narHash, .value.narSize]
        | @tsv' --args "''${upload[@]}" <<<"$closure" |
        while IFS=$'\t' read -r hash path narHash narSize; do
          printf 'StorePath: %s\nURL: stub\nNarHash: %s\nNarSize: %s\n' \
            "$path" "$narHash" "$narSize" >"$work/cache/$hash.narinfo"
        done
      nix copy --no-recursive \
        --to "file://$work/cache?compression=zstd&secret-key=$work/key" "''${upload[@]}"

      # Upload NARs before .narinfo files so a host never sees a dangling .narinfo.
      rclone copy --ignore-existing --transfers 4 "$work/cache/nar" "$bucket/nar"
      {
        echo nix-cache-info
        for p in "''${upload[@]}"; do
          echo "$(basename "$p" | cut -c1-32).narinfo"
        done
      } >"$work/files"
      rclone copy --ignore-existing --transfers 4 --files-from "$work/files" \
        "$work/cache" "$bucket"
    fi

    if $update_lock; then
      git push origin HEAD:main
    fi
  '';
}
```

Expose the script from `flake.nix` and call the same command from GitHub Actions:

{{#tabs }}
{{#tab name="flake.nix" }}

```nix
{
  outputs =
    { nixpkgs, ... }:
    let
      systems = [ "x86_64-linux" ];
      forAllSystems = f: nixpkgs.lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});
    in
    {
      apps = forAllSystems (pkgs: {
        ci = {
          type = "app";
          program = nixpkgs.lib.getExe (pkgs.callPackage ./ci { });
        };
      });
    };
}
```

{{#endtab }}
{{#tab name=".github/workflows/build.yml" }}

```yaml
name: Build and cache

on:
  push:
    branches: [main]
  pull_request:
  schedule:
    - cron: "0 6 * * 6" # weekly flake.lock update
  workflow_dispatch:
    inputs:
      update-lock:
        type: boolean
        default: false

jobs:
  ci:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v7
      - uses: cachix/install-nix-action@v32
      - name: Run CI
        env:
          SOPS_AGE_KEY: ${{ secrets.SOPS_AGE_KEY }}
        run: |
          if [ "${{ github.event_name }}" = "schedule" ] || [ "${{ inputs.update-lock }}" = "true" ]; then
            nix run .#ci -- --update-lock
          elif [ "${{ github.event_name }}" = "push" ] && [ "${{ github.ref }}" = "refs/heads/main" ]; then
            nix run .#ci -- --push
          else
            nix run .#ci
          fi
```

{{#endtab }}
{{#endtabs }}

- **Dynamic target discovery:** `nix eval --json .#nixosConfigurations --apply builtins.attrNames | jq -r '.[]'` (and the same for `homeConfigurations`) enumerates every host and `user@host` automatically. Adding a new machine to your flake requires zero edits to CI.
- **Lock updates only after green builds:** With `--update-lock`, `flake.lock` is updated, verified, built, and cached *before* `git push origin HEAD:main`. Any host running `git pull && nh os switch` downloads prebuilt binaries immediately.

## 4. Three subtle binary-cache mechanics

### Filtering out sources and upstream paths

`nix path-info --recursive --json --json-format 1` pins the JSON schema to a map from store path to metadata (`ca`, `narHash`, `narSize`, `references`). It needs Nix 2.33 or newer.

- **Drop fixed-output derivations (`ca != null`):** Source tarballs (`fetchFromGitHub`, `fetchurl`, crate vendoring) are content-addressed (`ca != null`). Hosts substituting the compiled output never need the source tarball unless they rebuild locally, so `select(.value.ca == null)` skips them.
- **Probe `cache.nixos.org` in parallel:** Calling `nix path-info --store https://cache.nixos.org` once per path is slow on closures of thousands of paths. Running `curl` over 32 workers (`xargs -P 32`) checks `<32-char-hash>.narinfo` in seconds: HTTP `200` skips, `404` queues for upload, and any unexpected status aborts the run instead of uploading upstream paths on a transient network error.

### The stub `.narinfo` trick for `nix copy --no-recursive`

A Nix binary cache enforces referential integrity: `nix copy` refuses to write a store path unless every path in its `references` already exists in the destination cache. Even with `--no-recursive`, copying a custom package into an empty `file://$work/cache` fails unless `glibc`, `bash`, and every other runtime dependency already exist there.

Seeding `file://$work/cache` with minimal stub `.narinfo` files (`StorePath`, `URL: stub`, `NarHash`, `NarSize`) for every closure path that already lives on `cache.nixos.org` satisfies `nix copy --no-recursive` without copying upstream dependencies:

1. `nix copy --no-recursive --to "file://$work/cache?compression=zstd&secret-key=$work/key" "${upload[@]}"` checks references against the stubs, compresses only `"${upload[@]}"` into `nar/`, and writes real signed `.narinfo` files for them.
2. Because we explicitly list only `nix-cache-info` and the `.narinfo` filenames from `"${upload[@]}"` in `--files-from "$work/files"`, the temporary stub `.narinfo` files never leave `$work/cache`.

### Atomic upload order and resume

Upload `nar/` first, then upload `*.narinfo` and `nix-cache-info`:

- **Why order matters:** Clients discover store paths through `.narinfo`, which points to `nar/<hash>.nar.zst`. Uploading `nar/` first guarantees that if a CI run is interrupted mid-upload, no host ever sees a `.narinfo` whose NAR file does not exist yet.
- **Why re-running resumes:** Before signing, the script lists `*.narinfo` already in the bucket with `rclone lsf` and removes them from `upload`. Combined with `rclone copy --ignore-existing`, interrupted runs pick up where they left off. Keeping `--transfers 4` avoids `503 SlowDown` throttling on providers such as Backblaze B2.

## 5. Debugging and verification

- **Inspect active substituters and keys:**

  ```sh
  nix config show substituters
  nix config show trusted-public-keys
  ```

- **Check whether a cache holds a store path:**

  ```sh
  nix path-info --store 'https://cache.nixos.org' /nix/store/…
  curl -I https://cache.nixos.org/<32-char-hash>.narinfo
  ```

  Replace `https://cache.nixos.org` with your `s3://my-nix-cache?endpoint=…&region=…` URL to query your private bucket directly (with `AWS_ACCESS_KEY_ID` and `AWS_SECRET_ACCESS_KEY` exported).

- **Avoid stale negative lookups:** By default Nix caches `404` `.narinfo` responses locally for `3600` seconds (`narinfo-cache-negative-ttl`), so a path uploaded seconds ago can still appear missing. Set `nix.settings.narinfo-cache-negative-ttl = 0;` on hosts (or clear `~/.cache/nix/binary-cache-v*.sqlite*` and `/root/.cache/nix/binary-cache-v*.sqlite*`) so new CI uploads are seen immediately.

- **Verify signatures manually:**

  ```sh
  nix store verify --trusted-public-keys "my-cache-1:EXAMPLEPUBLICKEY=" /nix/store/…
  ```

## Cheat sheet

```plaintext
generate signing secret key    nix key generate-secret --key-name NAME > secret-key
derive signing public key      nix key convert-secret-to-public < secret-key
set cache priority             nix.settings.substituters = [ "s3://BUCKET?endpoint=…&region=…&priority=60" ];
disable negative lookup cache  nix.settings.narinfo-cache-negative-ttl = 0;
show active substituters       nix config show substituters
show trusted public keys       nix config show trusted-public-keys
check path in remote cache     nix path-info --store 'https://cache.nixos.org' /nix/store/…
run CI locally (no upload)     nix run .#ci
build and upload to cache      nix run .#ci -- --push
update lock, build, and push   nix run .#ci -- --update-lock
```

## Learn more

- [`nix.settings.substituters`](%%nixos-option-substituters%%): NixOS module option for configuring substituters and priorities.
- [`nix copy`](%%nix-manual-copy%%): manual reference for copying and signing store paths between caches.
- [`nix path-info`](%%nix-manual-path-info%%): querying closure metadata, `--json-format`, and remote store paths.
- [rclone](%%rclone%%): S3-compatible sync and upload flags used to push NARs and `.narinfo` files.
- [sops-nix](%%sops-nix%%): managing bucket credentials and signing keys safely outside `/nix/store`.

## Next

- [Declarative disks and remote install](disks-and-install.md): partition disks declaratively and install NixOS onto a fresh host over SSH.
