# Managing secrets with sops-nix

This page assumes [Writing modules](modules.md) and flakes.

Everything you put into a NixOS or Home Manager configuration is evaluated into
the Nix store. That is great for reproducibility and terrible for passwords, API
tokens, and private keys. `sops-nix` keeps secrets **encrypted in Git** and
decrypts them **only at activation time** on the target machine, outside
`/nix/store`.

## 1. Why plain Nix options leak secrets

When Nix evaluates an option like `environment.etc."app.env".text` or builds a
derivation with `pkgs.writeText`, it writes the literal string into `/nix/store`.
Every file in `/nix/store` is **world-readable** (`0444` for files, `0555` for
directories) so every local user and process on the machine can read it.

Even worse, that store path is:

- Committed into your Git history if written inline in a `.nix` file.
- Referenced by derivations and logs (`nix derivation show`).
- Uploaded in plaintext if you push builds to a binary cache.

Never pass raw secrets through Nix module options directly. Keep only
**ciphertext** in the repo and **runtime paths** in your `.nix` files.

## 2. How `sops-nix` avoids the Nix store

[sops](%%sops%%) encrypts the **values** of a YAML or JSON file (leaving keys
readable for `git diff`) to a list of [age](%%age%%) public keys. [sops-nix](%%sops-nix%%)
wires decryption into NixOS and Home Manager activation:

```mermaid
flowchart LR
    P["Plaintext secret<br/>(edited in $EDITOR)"] -->|"sops encrypts to<br/>age public keys"| C["Ciphertext YAML<br/>(committed to Git)"]
    C -->|"flake evaluation<br/>copies ciphertext"| S["/nix/store/...-secrets.yaml<br/>(still encrypted, world-readable)"]
    S -->|"activation decrypts<br/>with host/user private key"| R["Runtime file in tmpfs<br/>(/run/secrets/... or $XDG_RUNTIME_DIR)<br/>mode 0400 / 0600"]
```

Your Nix configuration never sees the plaintext. It only passes two safe things
into `/nix/store`:

1. The encrypted `.yaml` file (useless without a recipient's private key).
2. A reference to the future runtime path (like `/run/secrets/api_key`) or a
   deterministic placeholder string that `sops-nix` replaces during activation.

### Wiring `sops-nix` into your flake

Add `sops-nix` as a flake input and import its NixOS or Home Manager module:

```nix
{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    { nixpkgs, sops-nix, ... }:
    {
      nixosConfigurations.my-server = nixpkgs.lib.nixosSystem {
        system = "x86_64-linux";
        modules = [
          sops-nix.nixosModules.sops
          ./hosts/my-server
        ];
      };
    };
}
```

For Home Manager, import `sops-nix.homeManagerModules.sops` inside your user
profile's `imports`.

## 3. Keys and recipients (`.sops.yaml`)

Each machine and user keeps its own private decryption key **on that machine
only**. You only commit the `age1…` **public keys** to `.sops.yaml` at the root
of your flake.

{{#tabs }}
{{#tab name="User secrets (age key)" }}

For Home Manager secrets (or a workstation without an SSH host key), generate an
`age` key pair **on the target machine**:

```sh
mkdir -p ~/.config/sops/age
nix shell nixpkgs#age -c age-keygen -o ~/.config/sops/age/keys.txt
```

`age-keygen` creates `keys.txt` with mode `0600` and prints the public key
(`# public key: age1…`). Never copy `keys.txt` into Git; copy only that
`age1…` string into `.sops.yaml`.

Point Home Manager at the key file:

```nix
{ config, ... }:
{
  sops.age.keyFile = "${config.home.homeDirectory}/.config/sops/age/keys.txt";
}
```

> [!NOTE]
> If a NixOS desktop does not run OpenSSH (so it has no SSH host key), you can
> point NixOS `sops.age.keyFile` at the primary user's `keys.txt` too. Because
> NixOS activates secrets early at boot, also set
> `fileSystems."/home".neededForBoot = true;` if `/home` is a separate mount.

{{#endtab }}
{{#tab name="Host secrets (SSH host key)" }}

On a NixOS host with `services.openssh.enable = true`, there is nothing extra to
generate or store. Derive the `age` public key **on that host** from its
existing Ed25519 SSH host key:

```sh
nix shell nixpkgs#ssh-to-age -c ssh-to-age < /etc/ssh/ssh_host_ed25519_key.pub
```

Add the printed `age1…` string to `.sops.yaml`. At activation time, NixOS
`sops-nix` automatically reads `/etc/ssh/ssh_host_ed25519_key` (via
`sops.age.sshKeyPaths`) and converts it in memory to decrypt system secrets.

{{#endtab }}
{{#endtabs }}

### Defining `creation_rules` in `.sops.yaml`

List every recipient under `keys:` with YAML anchors, then map file paths to
recipients with `creation_rules:`. **`sops` uses the first matching rule**, so
put specific paths before catch-all rules:

```yaml
keys:
  - &alice_laptop age1examplelaptoppublickey000000000000000000000000000000000000
  - &alice_server age1exampleserveruserkey000000000000000000000000000000000000
  - &host_server age1examplehostsshderivedkey000000000000000000000000000000000
  - &ci_runner age1examplecipublickey0000000000000000000000000000000000000000

creation_rules:
  # Shared NixOS binary cache credentials: every host + workstation that edits
  - path_regex: nixos/core/binary-cache\.yaml$
    key_groups:
      - age:
          - *alice_laptop
          - *host_server

  # User secrets shared across Alice's machines
  - path_regex: users/alice/github\.yaml$
    key_groups:
      - age:
          - *alice_laptop
          - *alice_server

  # Host-specific system secrets: the host decrypts, laptop edits
  - path_regex: hosts/my-server/.*\.yaml$
    key_groups:
      - age:
          - *alice_laptop
          - *host_server
```

### Creating, editing, and adding machines

Run `sops` on your workstation (which holds `&alice_laptop` in
`~/.config/sops/age/keys.txt`):

```sh
# Create or edit an encrypted file in $EDITOR (encrypts automatically on save)
nix shell nixpkgs#sops -c sops hosts/my-server/secrets.yaml

# After adding a new recipient to .sops.yaml, re-encrypt matching files
nix shell nixpkgs#sops -c sops updatekeys nixos/core/binary-cache.yaml
```

> [!WARNING]
> Track new `.yaml` secret files with `git add` before evaluating your flake.
> Just like `.nix` files, untracked secret files are invisible to flakes.

## 4. Using secrets in NixOS and Home Manager

### Raw secret files (`sops.secrets`)

Declare each key you want decrypted under `sops.secrets.<name>`, then pass
`config.sops.secrets.<name>.path` to whatever service or config needs to read
it at runtime:

- **Defaults:** `key` defaults to `<name>` (set `key` only when the YAML key
  differs), `mode` defaults to `"0400"`, and `sopsFile` defaults to
  `config.sops.defaultSopsFile`.
- **NixOS default path:** `/run/secrets/<name>` (a root-owned `tmpfs` mount).
- **Home Manager default path:** `~/.config/sops-nix/secrets/<name>` (a symlink
  into `$XDG_RUNTIME_DIR/secrets.d`, which is also `tmpfs`).

For files that a tool expects at a fixed location — like `~/.ssh/id_ed25519` —
override `path` and `mode`. In Home Manager, make sure the parent directory
exists with private permissions **before** `sops-nix` writes into it using
`lib.hm.dag.entryBefore [ "sops-nix" ]` (see [Activation order in
home-manager](modules.md#5-activation-order-in-home-manager)):

```nix
{ config, lib, ... }:
let
  sshDir = "${config.home.homeDirectory}/.ssh";
in
{
  sops.secrets = {
    ssh_private_key = {
      sopsFile = ./ssh.yaml;
      path = "${sshDir}/id_ed25519";
      mode = "0600";
    };
    ssh_public_key = {
      sopsFile = ./ssh.yaml;
      path = "${sshDir}/id_ed25519.pub";
      mode = "0644";
    };
  };

  # Ensure ~/.ssh exists with 0700 before sops-nix writes keys into it.
  home.activation.ensureSshDir = lib.hm.dag.entryBefore [ "sops-nix" ] ''
    $DRY_RUN_CMD mkdir -p $VERBOSE_ARG "${sshDir}"
    $DRY_RUN_CMD chmod 0700 "${sshDir}"
  '';
}
```

### Rendering config and `.env` files (`sops.templates`)

Many programs want a single rendered config file or `KEY=value` environment file
instead of one file per secret. `sops.templates.<name>` solves this without
exposing plaintext during evaluation:

- Reference `config.sops.placeholder.<secretName>` inside `content`.
- At evaluation time, `sops.placeholder.<name>` evaluates to a harmless hash
  string (`<SOPS:<sha256>:PLACEHOLDER>`), so the template file in `/nix/store`
  contains no secret data.
- At activation time, `sops-nix` substitutes the decrypted values into
  `/run/secrets/rendered/<name>` on NixOS (or
  `~/.config/sops-nix/secrets/rendered/<name>` in Home Manager).
- Set `restartUnits` (NixOS) so systemd restarts affected services when a
  secret changes.

Use `lib.genAttrs` when several keys live in the same `sopsFile`, so you do not
repeat `sopsFile = …;` for every entry:

```nix
{ config, lib, ... }:
let
  apiKeys = [
    "service_a_key"
    "service_b_key"
  ];
in
{
  sops = {
    secrets = lib.genAttrs apiKeys (_: {
      sopsFile = ./api-keys.yaml;
    });

    # Renders KEY_NAME=value lines at activation time; placeholder keeps store clean.
    templates."api.env".content = lib.concatMapStrings (
      key: "${lib.toUpper key}=${config.sops.placeholder.${key}}\n"
    ) apiKeys;
  };

  home.sessionVariables.API_ENV_FILE = config.sops.templates."api.env".path;
}
```

### First-boot safety for systemd services

Suppose `nix-daemon` uses an `EnvironmentFile` from `sops.templates` to read
private binary-cache credentials:

```nix
{ config, ... }:
{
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

  # Prefix "-" makes the EnvironmentFile optional so nix-daemon still starts on
  # first boot (or in VM tests) before the host key is added to .sops.yaml.
  systemd.services.nix-daemon.serviceConfig.EnvironmentFile = "-${
    config.sops.templates."nix-daemon-cache.env".path
  }";
}
```

Without the leading `-`, systemd refuses to start `nix-daemon` if the rendered
file does not exist yet — which would lock you out of rebuilding on a freshly
installed machine before you add its SSH host key to `.sops.yaml` and run
`sops updatekeys`. With `-`, the daemon boots normally and picks up the
credentials as soon as `sops updatekeys` + switch finishes.

## 5. Private flake inputs and public-repo safety

### Authenticating `git` and private `git+https://` inputs

Putting an `access-tokens` line in `nix.conf` leaks the token into `/nix/store`.
Instead, keep a fine-grained GitHub token in `sops.secrets` and serve it
through a Git credential helper in Home Manager:

```nix
{ config, ... }:
{
  sops.secrets.github_token.sopsFile = ./github.yaml;

  # Disable gh's helper so only this sops-backed helper answers for github.com.
  programs.gh.gitCredentialHelper.enable = false;

  programs.git.settings = {
    # Leading "" clears any earlier helpers before defining ours.
    credential."https://github.com".helper = [
      ""
      "!f() { test \"$1\" = get && printf 'username=x-access-token\\npassword=%s\\n' \"$(cat ${
        config.sops.secrets.github_token.path
      })\"; }; f"
    ];
    url."https://github.com/".insteadOf = [
      "git@github.com:"
      "ssh://git@github.com/"
    ];
  };
}
```

Because Nix fetches `git+https://github.com/...` flake inputs through the
`git` CLI, both normal `git` commands and Nix flake updates authenticate with
the decrypted token — and `/nix/store` only ever sees the path string inside
`~/.config/git/config`.

> [!NOTE]
> On a brand-new machine, the very first `home-manager switch` runs *before*
> the credential helper exists. If your flake already references a private
> `git+https://` input, provide a temporary credential (for example
> `nix shell nixpkgs#gh -c sh -c 'gh auth login && gh auth setup-git'`) for
> that initial switch, then log out and drop the temporary helper afterward.

### Keeping a public Nix repo clean with an encrypted denylist

If your NixOS flake repository is public, you can guard against accidentally
committing personal usernames, internal hostnames, or host details by storing a
private denylist in `ci/public-terms.yaml` (encrypted with `sops`) and checking
both file contents and file paths with a flake app:

```nix
{
  writeShellApplication,
  git,
  gnugrep,
  gnused,
  sops,
}:
writeShellApplication {
  name = "public-terms";
  runtimeInputs = [
    git
    gnugrep
    gnused
    sops
  ];
  text = ''
    cd "$(git rev-parse --show-toplevel)"

    terms=$(mktemp)
    trap 'rm -f "$terms"' EXIT
    sops decrypt --extract '["terms"]' ci/public-terms.yaml | sed '/^[[:space:]]*$/d' >"$terms"
    [ -s "$terms" ] || { echo "public-terms: empty denylist" >&2; exit 1; }

    # Exclude sops-encrypted files (their random ciphertext can match words by chance).
    excludes=()
    sops_files=$(git --no-pager grep --untracked -l -E '^sops:' -- '*.yaml' '*.yml' '*.json' || [ $? = 1 ])
    while IFS= read -r f; do
      [ -n "$f" ] && excludes+=(":(exclude)$f")
    done <<<"$sops_files"

    # Check contents and paths; grep exits 0 on match, 1 on none, >1 on error.
    found=0
    check() {
      local status=0
      "$@" || status=$?
      case $status in
        0) found=1 ;;
        1) ;;
        *) exit "$status" ;;
      esac
    }

    all_paths=$(git ls-files --cached --others --exclude-standard)
    check git --no-pager grep --untracked -n -I -i -w -F -f "$terms" -- . "''${excludes[@]}"
    check grep -i -w -F -f "$terms" <<<"$all_paths"
    [ "$found" = 0 ]
  '';
}
```

Wire that app into a `.githooks/pre-push` script (enabled per clone with
`git config core.hooksPath .githooks`) and run it in CI so neither tracked
files, paths, nor commit messages carry denylisted terms.

## 6. Debugging and verification

- **Inspect safely without printing secrets:** In `nix eval` or `nix repl`,
  evaluating `config.sops.secrets.<name>.path` prints the runtime path (such as
  `"/run/secrets/api_key"`), and evaluating `config.sops.placeholder.<name>`
  prints `"<SOPS:<sha256>:PLACEHOLDER>"`. Neither ever prints or touches the
  decrypted value.
- **When activation fails with decryption errors:** If a machine activates a
  configuration before its key can decrypt a `.yaml` file, `sops-nix` fails
  decryption (reporting that no key could decrypt the data key). To fix it:
  1. Grab the machine's `age1…` public key (`ssh-to-age` for NixOS host keys,
     or the `# public key:` line from `keys.txt` for user keys).
  2. Add it to `.sops.yaml` under `keys:` and the matching `creation_rules`.
  3. On a workstation that already has decryption access, run
     `sops updatekeys <file>.yaml`.
  4. Commit, push, pull on the target machine, and switch again.
- **VM tests (`pkgs.testers.runNixOSTest`):** A QEMU VM test does not possess
  the real host's `/etc/ssh/ssh_host_ed25519_key`, so `sops-nix` cannot decrypt
  host-bound secrets inside the VM. Services wired with an optional
  `EnvironmentFile = "-..."` (like `nix-daemon` above) still boot cleanly in
  tests; features that hard-require decrypted secrets (such as TLS keys or
  encrypted credentials) simply stay down in the VM unless you test with
  non-secret fixtures.

## Cheat sheet

```plaintext
generate user age key          age-keygen -o ~/.config/sops/age/keys.txt
host SSH key as age recipient  ssh-to-age < /etc/ssh/ssh_host_ed25519_key.pub
create / edit sops file        sops path/to/secrets.yaml
re-encrypt after .sops.yaml    sops updatekeys path/to/secrets.yaml
declare secret                 sops.secrets.NAME = { sopsFile = ./s.yaml; mode = "0400"; };
reference decrypted path       config.sops.secrets.NAME.path
declare rendered template      sops.templates."app.env".content = "KEY=${config.sops.placeholder.NAME}\n";
restart service on change      sops.templates."app.env".restartUnits = [ "my-svc.service" ];
optional systemd env file      systemd.services.SVC.serviceConfig.EnvironmentFile = "-${config.sops.templates."app.env".path}";
prep ~/.ssh before sops-nix    home.activation.ensureSshDir = lib.hm.dag.entryBefore [ "sops-nix" ] ''…'';
```

## Learn more

- [sops](%%sops%%): the underlying file encryption tool and `.sops.yaml` rule
  format.
- [sops-nix](%%sops-nix%%): NixOS and Home Manager module options, templates,
  and troubleshooting.
- [age](%%age%%): modern file encryption format used for recipient keys.
- Home Manager [Activation](%%hm-manual-activation%%): how activation scripts and
  DAG ordering work.

## Next

- [Garbage collection and GC roots](../workflows/gc-roots.md): clean up old
  generations and understand what keeps store paths alive.
