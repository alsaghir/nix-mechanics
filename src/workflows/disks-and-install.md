# Declarative disks and remote install

This page assumes [Multi-host and multi-user flakes](../scaling/multi-host.md)
and [Managing secrets with sops-nix](../scaling/secrets.md).

Formatting partitions by hand from a live USB leaves your disk layout outside
Git and makes every reinstall a manual chore. [disko](%%disko%%) declares your
partition table, filesystems, and Btrfs subvolumes in Nix, and
[nixos-anywhere](%%nixos-anywhere%%) turns that declaration into a repeatable
single-command remote install over SSH.

## 1. The provisioning sequence

Two machines participate in a remote install: your **workstation** (which holds
your Git checkout, evaluates the flake, and already has `sops` edit access) and
the **target** (booted from the NixOS minimal ISO, then rebooted into the new
system).

```mermaid
sequenceDiagram
    participant W as Workstation
    participant T as Target (ISO to NixOS)
    Note over T: Boot NixOS minimal ISO, set root password, note IP
    W->>T: ssh nixos-generate-config --no-filesystems & ls /dev/disk/by-id/
    T-->>W: hardware-configuration.nix + stable disk ID
    Note over W: Add host + disko.nix to flake, git add -A, nix eval ...drvPath
    W->>T: nixos-anywhere --flake .#my-server root@IP
    Note over T: Formats disk (disko), installs NixOS, reboots
    W->>T: ssh -t root@my-server passwd alice
    Note over T: ssh-to-age + age-keygen -> add public keys to .sops.yaml
    Note over W: sops updatekeys + git push
    Note over T: git pull + nh os switch + nh home switch
```

Wire `disko` into your flake as an input with `inputs.nixpkgs.follows = "nixpkgs"`,
and import `disko.nixosModules.disko` in the host's module list:

```nix
# Pattern: wiring disko into flake.nix
{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    { nixpkgs, disko, ... }:
    {
      nixosConfigurations.my-server = nixpkgs.lib.nixosSystem {
        system = "x86_64-linux";
        modules = [
          disko.nixosModules.disko
          ./hosts/my-server
        ];
      };
    };
}
```

## 2. Declarative disks with `disko`

A host's `disko.nix` serves **two distinct roles** across the machine's life:

1. **Once, during installation:** `nixos-anywhere` builds and runs the format
   script derived from `disko.devices`, wiping the target disk, creating the
   GPT table and partitions, formatting filesystems/subvolumes, and mounting
   them under `/mnt`.
2. **On every `nixos-rebuild switch` afterward:** NixOS evaluates `disko.nix`
   purely to generate `fileSystems` (and bootloader device options such as
   `boot.loader.grub.devices`). It **never** touches or reformats the disk on a
   rebuild.

Choose the partition layout that matches the target's firmware:

{{#tabs }}
{{#tab name="UEFI (systemd-boot + Btrfs)" }}

```nix
# hosts/my-laptop/disko.nix
# UEFI firmware: EF00 ESP at /boot + Btrfs root with subvolumes and swapfile.
let
  btrfsOpts = [
    "compress=zstd"
    "noatime"
    "discard=async"
  ];
in
{
  disko.devices.disk.main = {
    type = "disk";
    device = "/dev/disk/by-id/nvme-EXAMPLE_DISK";
    content = {
      type = "gpt";
      partitions = {
        ESP = {
          size = "1G";
          type = "EF00";
          content = {
            type = "filesystem";
            format = "vfat";
            mountpoint = "/boot";
            mountOptions = [
              "fmask=0077"
              "dmask=0077"
            ];
          };
        };
        root = {
          size = "100%";
          content = {
            type = "btrfs";
            extraArgs = [
              "-f"
              "-L"
              "nixroot"
            ];
            subvolumes = {
              "@" = {
                mountpoint = "/";
                mountOptions = btrfsOpts;
              };
              "@home" = {
                mountpoint = "/home";
                mountOptions = btrfsOpts;
              };
              "@nix" = {
                mountpoint = "/nix";
                mountOptions = btrfsOpts;
              };
              "@var_log" = {
                mountpoint = "/var/log";
                mountOptions = btrfsOpts;
              };
              # Btrfs swapfiles must not be compressed.
              "@swap" = {
                mountpoint = "/swap";
                mountOptions = [
                  "compress=none"
                  "noatime"
                  "discard=async"
                ];
                swap.swapfile.size = "8G";
              };
            };
          };
        };
      };
    };
  };
}
```

- **`fmask=0077` and `dmask=0077`:** keep `/boot` (which holds kernels,
  initrds, and loader configuration) readable and writable only by `root`.
- **`@`, `@home`, `@nix`, `@var_log`:** separate subvolumes on one Btrfs pool
  let you snapshot `/home` independently of `/nix` without pre-splitting disk
  capacity.
- **`@swap` with `compress=none`:** Btrfs rejects compressed swapfiles, so
  `@swap` disables compression while the rest of the filesystem keeps
  `compress=zstd`.

> [!NOTE]
> **Describing an already-installed machine:** if you adopt `disko` on a
> workstation you installed earlier without wiping it, pin each existing
> partition's `PARTUUID` (from `lsblk -o NAME,PARTUUID`) with
> `uuid = "00000000-0000-0000-0000-000000000001";` and match the existing
> partition bounds (for example `end = "-4G";` on `root` before a trailing
> `size = "100%";` `ESP`). `disko` then mounts via `/dev/disk/by-partuuid/…` and
> recreates the exact same IDs if you ever reinstall.

{{#endtab }}
{{#tab name="Legacy BIOS (grub-bios on GPT)" }}

```nix
# hosts/my-server/disko.nix
# Legacy BIOS/CSM boot from GPT: 1 MiB EF02 holds GRUB's core image and makes
# disko set boot.loader.grub.devices to this disk automatically.
let
  btrfsOpts = [
    "compress=zstd"
    "noatime"
    "discard=async"
  ];
in
{
  disko.devices.disk.main = {
    type = "disk";
    device = "/dev/disk/by-id/ata-EXAMPLE_SSD";
    content = {
      type = "gpt";
      partitions = {
        bios = {
          size = "1M";
          type = "EF02";
        };
        root = {
          size = "100%";
          content = {
            type = "btrfs";
            extraArgs = [
              "-f"
              "-L"
              "nixroot"
            ];
            subvolumes = {
              "@" = {
                mountpoint = "/";
                mountOptions = btrfsOpts;
              };
              "@home" = {
                mountpoint = "/home";
                mountOptions = btrfsOpts;
              };
              "@nix" = {
                mountpoint = "/nix";
                mountOptions = btrfsOpts;
              };
              "@var_log" = {
                mountpoint = "/var/log";
                mountOptions = btrfsOpts;
              };
            };
          };
        };
      };
    };
  };
}
```

- **`EF02` BIOS boot partition:** on older boards whose UEFI firmware cannot boot
  Linux reliably, booting in Legacy/CSM mode from GPT requires a 1 MiB `EF02`
  partition for GRUB's core image.
- **Automatic `boot.loader.grub.devices`:** `disko` detects the `EF02`
  partition and populates `boot.loader.grub.devices` for you, so you do not
  hardcode `/dev/sda` in two places.

{{#endtab }}
{{#endtabs }}

### Picking the bootloader per host

Pair those two layouts with one shared boot module (`nixos/core/boot.nix`) so
each host declares `"systemd-boot"` or `"grub-bios"` in one option:

```nix
# nixos/core/boot.nix
{ config, lib, ... }:
let
  cfg = config.myConfig.core.boot;
in
{
  options.myConfig.core.boot.loader = lib.mkOption {
    type = lib.types.enum [
      "systemd-boot"
      "grub-bios"
    ];
    default = "systemd-boot";
    description = ''
      systemd-boot: UEFI firmware (needs an EF00 ESP mounted at /boot).
      grub-bios: legacy BIOS/CSM boot from GPT (needs a 1M EF02 partition in
      the host's disko layout so disko sets boot.loader.grub.devices).
    '';
  };

  config = lib.mkMerge [
    (lib.mkIf (cfg.loader == "systemd-boot") {
      boot.loader.systemd-boot = {
        enable = true;
        configurationLimit = 8;
      };
      boot.loader.efi.canTouchEfiVariables = true;
    })
    (lib.mkIf (cfg.loader == "grub-bios") {
      boot.loader.grub = {
        enable = true;
        configurationLimit = 8;
      };
    })
  ];
}
```

`configurationLimit = 8;` caps the number of boot entries so `/boot` does not
fill up over time.

> [!WARNING]
> **Never run the `disko` CLI or format script on a live machine** you do not
> want wiped — `disko` formats every drive listed under `disko.devices`. For
> the same reason, **keep secondary data drives out of `disko.nix`** so a
> future OS reinstall never touches your bulk storage.

### Secondary data drives (`storage.nix`)

Declare bulk storage drives in a separate `storage.nix` mounted by filesystem
label instead of `disko.nix`:

```nix
# hosts/my-server/storage.nix
# One Btrfs filesystem per data drive, mounted by label and kept out of disko.
let
  dataDisk = label: {
    device = "/dev/disk/by-label/${label}";
    fsType = "btrfs";
    options = [
      "noatime"
      "compress=zstd"
      "nofail"
    ];
  };
in
{
  fileSystems = {
    "/srv/media" = dataDisk "media";
    "/srv/data" = dataDisk "data";
  };

  # Re-read every block periodically against its checksum; bit rot shows up in the journal.
  services.btrfs.autoScrub = {
    enable = true;
    fileSystems = [
      "/"
      "/srv/media"
      "/srv/data"
    ];
  };
}
```

- **`nofail`:** if a data drive is unplugged or fails, systemd logs the failed
  mount and finishes booting so the server remains reachable over SSH.
- **`services.btrfs.autoScrub`:** periodically verifies every stored block
  against its Btrfs checksum so silent corruption surfaces in the journal.

## 3. Remote install with `nixos-anywhere`

### Step 1: Boot the NixOS minimal ISO

Download the [NixOS minimal ISO](%%nixos-download-iso%%), write it to a USB
drive (see [Booting from USB](%%nixos-manual-boot-usb%%)), and boot the target
machine. Set a temporary root password and check the target's IP address:

```sh
# On the target (live ISO):
sudo passwd root
ip -4 a
```

### Step 2: Gather hardware config and disk ID over SSH

From your workstation, pull the generated hardware modules and inspect the
target's persistent disk symlinks:

```sh
ssh root@<ip> nixos-generate-config --no-filesystems --show-hardware-config > hosts/my-server/hardware-configuration.nix
ssh root@<ip> ls -l /dev/disk/by-id/
```

- **Why `--no-filesystems` matters:** `disko.nix` owns `fileSystems` and
  `swapDevices`. Without `--no-filesystems`, `nixos-generate-config` writes the
  live ISO's or old OS's `fileSystems` into `hardware-configuration.nix`,
  causing duplicate-option conflicts (or stale UUIDs after `disko` formats the
  disk).
- **Why `/dev/disk/by-id/`:** kernel names like `/dev/sda` or `/dev/nvme0n1`
  depend on probe order and can shift when you plug in another drive. Pick the
  whole-disk symlink (not `-part1`) matching your target OS drive.

### Step 3: Evaluate locally before touching the disk

Add `hosts/my-server/default.nix` (importing `./hardware-configuration.nix`,
`./disko.nix`, and `./storage.nix`, and setting `myConfig.core.boot.loader`),
track the new files with Git, and evaluate the full system derivation locally
first:

```sh
git add -A
nix eval --raw .#nixosConfigurations.my-server.config.system.build.toplevel.drvPath
```

Flakes only see Git-tracked files, so `git add -A` is mandatory. Checking
`drvPath` locally catches syntax errors, missing module imports, and option
conflicts in seconds before `nixos-anywhere` wipes anything.

### Step 4: Partition, install, and reboot

Run `nixos-anywhere` from your workstation:

```sh
nix run github:nix-community/nixos-anywhere -- --flake .#my-server root@<ip>
```

`nixos-anywhere` pivots the target into a RAM-backed kexec environment, executes
the `disko` script to partition and format the disk, builds and copies the
`.#my-server` system closure, installs the bootloader, and reboots straight into
your new NixOS installation.

### Step 5: First login and `sops` key bootstrap

Once the target boots into the installed system (with SSH enabled and your
workstation's SSH key authorized):

1. **Set the user password** over SSH (`-t` gives `passwd` a terminal, so it
   can hide what you type):

   ```sh
   ssh -t root@my-server.local passwd alice
   ```

2. **Generate and read the target's `age` keys** on `my-server` (private halves
   stay on the target and are never committed):

   ```sh
   # Host key (system secrets; derived from the existing SSH host key):
   nix shell nixpkgs#ssh-to-age -c ssh-to-age < /etc/ssh/ssh_host_ed25519_key.pub

   # User key (Home Manager secrets):
   mkdir -p ~/.config/sops/age
   nix shell nixpkgs#age -c age-keygen -o ~/.config/sops/age/keys.txt
   ```

3. **Authorize the new keys on your workstation:** add both printed `age1…`
   public keys to `.sops.yaml`, re-encrypt matching secret files, and push:

   ```sh
   nix shell nixpkgs#sops -c sops updatekeys hosts/my-server/secrets.yaml
   git add .sops.yaml hosts/my-server/secrets.yaml
   git commit -m "chore(secrets): add my-server age keys"
   git push
   ```

4. **Pull and switch on `my-server`:** fetch the re-encrypted secrets and
   activate both NixOS and Home Manager with [nh](%%nh%%):

   ```sh
   git pull
   nix shell nixpkgs#nh -c nh os switch .
   nix shell nixpkgs#nh -c nh home switch .
   ```

See [Managing secrets with sops-nix](../scaling/secrets.md) for structuring
`.sops.yaml` `creation_rules`, keeping `EnvironmentFile = "-..."` optional on
first boot, and authenticating private `git+https://` flake inputs before your
credential helper exists.

## Cheat sheet

```plaintext
generate hardware config (no mounts)  ssh root@IP nixos-generate-config --no-filesystems --show-hardware-config > hardware-configuration.nix
list persistent disk IDs              ssh root@IP ls -l /dev/disk/by-id/
verify flake eval before wiping       git add -A && nix eval --raw .#nixosConfigurations.HOST.config.system.build.toplevel.drvPath
remote partition + install + reboot   nix run github:nix-community/nixos-anywhere -- --flake .#HOST root@IP
set user password on new host         ssh -t root@HOST.local passwd USER
host SSH key as age recipient         ssh-to-age < /etc/ssh/ssh_host_ed25519_key.pub
generate user age key on host         age-keygen -o ~/.config/sops/age/keys.txt
re-encrypt secrets for new host       sops updatekeys path/to/secrets.yaml
first activation on target            nix shell nixpkgs#nh -c nh os switch . && nix shell nixpkgs#nh -c nh home switch .
```

## Learn more

- [disko](%%disko%%): declarative disk partitioning and formatting modules for
  NixOS.
- [nixos-anywhere](%%nixos-anywhere%%): remote NixOS installation over SSH with
  `disko` and kexec.
- [sops-nix](%%sops-nix%%): activation-time secret decryption using host SSH
  keys and `age`.
- NixOS manual — [Installing](%%nixos-manual-installing%%): manual partitioning,
  filesystems, and `nixos-install` concepts underlying automated installs.

## Next

- [Command → evaluation map](../reference/command-map.md): one-page lookup of
  which files, outputs, and build stages every Nix command touches.
