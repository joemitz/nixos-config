# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Repository Overview

This is a NixOS configuration repository using flakes and home-manager. The system is configured for user `joemitz` on hostname `nixos` running KDE Plasma 6 on x86_64-linux (AMD CPU, NVIDIA RTX 3070 GPU). Claude Code is installed via a flake input from `github:sadjow/claude-code-nix`.

## Core Architecture

**Repository Structure**:
```
nixos-config/
├── flake.nix                   # Main flake entry point
├── .sops.yaml                  # Sops configuration
├── system/
│   ├── index.nix               # Main entry point (imports all modules)
│   ├── hardware-configuration.nix  # Hardware-specific configuration (auto-generated)
│   ├── boot.nix                # Boot loader, kernel, impermanence rollback
│   ├── hardware.nix            # NVIDIA GPU, Bluetooth, firmware, filesystem mounts
│   ├── networking.nix          # Networking, firewall, SSH, Tailscale
│   ├── desktop.nix             # KDE Plasma, SDDM, audio, printing
│   ├── users.nix               # User accounts, timezone, locale, security
│   ├── secrets.nix             # Sops-nix secrets management
│   ├── services.nix            # Docker, ADB, NFS, NH, Nix settings
│   ├── persistence.nix         # Impermanence configuration (3 subvolumes)
│   └── snapper.nix             # Snapper snapshots configuration
├── home/
│   ├── index.nix               # Main entry point (imports all modules)
│   ├── packages.nix            # Home packages (apps, tools, custom packages)
│   ├── git.nix                 # Git configuration with aliases
│   ├── ssh.nix                 # SSH configuration
│   ├── direnv.nix              # Direnv with nix-direnv integration
│   ├── bash.nix                # Bash aliases, env vars, nhs alias
│   ├── tmux.nix                # Tmux configuration and keybindings
│   ├── alacritty.nix           # Terminal theme and colors
│   ├── firefox.nix             # Firefox browser
│   ├── desktop-entries.nix     # XDG desktop entries (guvcview, tiny4linux)
│   └── autostart.nix           # XDG autostart entries (teams-for-linux)
├── cachix/
│   ├── default.nix            # Auto-imports all cachix configs
│   └── claude-code.nix        # Claude Code binary cache
├── secrets/
│   ├── secrets.yaml           # Encrypted secrets (committed)
│   └── secrets-template.yaml  # Template (not committed)
└── pkgs/
    ├── tiny4linux.nix         # Custom OBSBOT Tiny2 camera package
    ├── devbox.nix             # Custom devbox package (tracks upstream releases)
    └── claude-desktop.nix     # Claude Desktop Linux beta, repackaged from Anthropic's apt repo
```

**Flake Structure**:
- `flake.nix`: Main entry point defining inputs (nixpkgs stable, nixpkgs-unstable, home-manager, claude-code, sops-nix, tiny4linux, claude-desktop-packages, impermanence, pinned nixpkgs for tiny4linux) and outputs
  - `nixpkgs-unstable`: Tracking nixos-unstable channel for packages only available in unstable
  - `claude-desktop-packages`: Non-flake input pointing at Anthropic's apt `binary-amd64/Packages` index. Its locked hash determines which Claude Desktop version gets built (see Custom Packages)
- `system/index.nix`: Main system configuration entry point (imports all system modules)
- `system/*.nix`: Modular system configuration split by concern (boot, hardware, networking, desktop, users, secrets, services, persistence, snapper)
- `home/index.nix`: Main home-manager entry point (imports all home modules)
- `home/*.nix`: Modular home configuration split by program (packages, git, ssh, direnv, bash, tmux, alacritty, firefox, desktop-entries)
- `system/hardware-configuration.nix`: Hardware-specific configuration with Btrfs subvolumes (generated, not typically edited manually)
- `pkgs/tiny4linux.nix`: Custom package for OBSBOT Tiny2 camera controller
- `pkgs/devbox.nix`: Custom package tracking devbox upstream releases (nixpkgs lags behind, including breaking changes)
- `cachix/`: Binary cache configurations (claude-code). Auto-import system uses cleanup of unused parameters for code hygiene.
- `secrets/`: Encrypted secrets managed by sops-nix

**Key Design Decisions**:
- Uses `nixos-26.05` stable channel with regular updates to nixpkgs inputs
- home-manager integrated as a NixOS module (not standalone)
- Experimental features enabled: `nix-command` and `flakes`
- Unfree packages allowed via `NIXPKGS_ALLOW_UNFREE=1` environment variable for imperative nix commands (nix-shell, nix-env, etc.)
- **Full system impermanence**: Root and home filesystems roll back to pristine state on every boot
- Important state persisted via three subvolumes: `/persist-root`, `/persist-dotfiles`, `/persist-userfiles`
- NH (Nix Helper) configured as modern replacement for nixos-rebuild
- Git hooks disabled globally (`core.hooksPath = "/dev/null"`)
- Auto-commits configuration changes after successful rebuilds via `nhs` alias
- Btrfs filesystem with compression (zstd) and snapshots via Snapper
- LTS kernel (6.6) pinned; originally for AMD GPU bugs in newer kernels
- Binary caches configured: cache.nixos.org, claude-code.cachix.org
- Pinned and unstable nixpkgs inputs for specific use cases:
  - `nixpkgs-tiny4linux`: Pinned to 2c3e5ec (avoid Rust updates)
  - `nixpkgs-unstable`: Tracks nixos-unstable for packages only available in unstable

## Building and Deploying

**Rebuild with auto-commit and push** (use the `nhs` bash alias):
```bash
nhs
```
This alias:
1. Switches to the config directory
2. Runs `deadnix -e .` to remove unused code (arguments, variables, let bindings)
3. Runs `statix fix .` to fix style issues (empty patterns, manual inherits, etc.)
4. Runs `nix flake update claude-desktop-packages` to pick up the latest Claude Desktop release (a failed fetch keeps the locked version and only prints a warning)
5. Runs `nh os switch`
6. On success: invokes Claude Haiku to analyze git diff, update CLAUDE.md, and generate commit message
6. Reads commit message from temporary file in config directory
7. Cleans up temporary commit message file
8. Stages all changes with `git add -A`
9. Commits changes with generation number and generated message
10. Pushes to git remote
11. Checks if kernel or systemd changed using `nvd diff` and recommends reboot if needed
12. Returns to original directory

**Stage for next boot with auto-commit and push** (use the `nhb` bash alias):
```bash
nhb
```
This alias:
1. Switches to the config directory
2. Runs `deadnix -e .` to remove unused code (arguments, variables, let bindings)
3. Runs `statix fix .` to fix style issues (empty patterns, manual inherits, etc.)
4. Runs `nh os boot` (stages configuration for next boot, doesn't switch immediately)
5. On success: auto-commits changes with generation number and timestamp
6. Pushes to git remote
7. Returns to original directory

**IMPORTANT: Claude Code must NEVER run nhs, nhb, nh os switch or nh os boot automatically**:
- Claude should make configuration changes and then stop
- The user will run `nhs` or `nhb` manually to rebuild and commit
- Do NOT attempt to run `bash -ic "nhs"`, `bash -ic "nhb"`, or any rebuild commands automatically
- Only run rebuild commands if explicitly requested by the user

**Update flake inputs**:
```bash
nix flake update
```

**Check flake**:
```bash
nix flake check
```

**Show flake info**:
```bash
nix flake show
```

**Dry build to check configuration** (without applying changes):
```bash
# Using nix build (preferred for flakes)
nix build .#nixosConfigurations.nixos.config.system.build.toplevel --dry-run

# Using nixos-rebuild (alternative)
sudo nixos-rebuild dry-build --flake .#nixos
```

**Important**: Do NOT use `nh os build` for dry builds - it may require user permissions. Use `nix build` or `nixos-rebuild` instead.

## NH (Nix Helper) Configuration

NH is configured in services.nix with:
- **Automatic garbage collection enabled** - runs weekly via `nh.clean`, keeps generations from the last 30 days (`--keep-since 30d`)
- Enabled 2026-09-21 after `/boot` (1GB EFI System Partition) filled up completely with old kernel/initrd pairs from ~20 accumulated generations, breaking `nhs`/`nixos-rebuild boot`
- Flake path: `/home/joemitz/nixos-config`
- Download buffer size: 512 MiB for faster downloads

The activation script ensures proper file ownership to allow NH to update flake.lock without permission errors.

## Configuration Layout

**System Configuration** (modular structure in system/):
- **boot.nix**: systemd-boot with EFI, kernel 6.6 LTS (pkgs.linuxPackages_6_6), root rollback via systemd initrd service. Subvolume deletion uses bash built-ins instead of grep/cut (unavailable in initrd), ensuring reliable impermanence boot rollback
- **hardware.nix**: NVIDIA RTX 3070 (open kernel modules, modesetting, power management), hardware acceleration, Bluetooth with power-on-boot enabled, firmware updates
- **desktop.nix**: KDE Plasma 6 with SDDM (Wayland enabled, breeze theme, Opal wallpaper background, NumLock enabled), PipeWire audio, printing with CUPS browsing disabled (browsing=false, cups-browsed service disabled to prevent duplicate printers) and Avahi for mDNS (.local hostname resolution and printer discovery), kde-rounded-corners, native Wayland support for Electron apps (NIXOS_OZONE_WL), XDG Desktop Portal for screen sharing
- **networking.nix**: NetworkManager, Wake-on-LAN on enp6s0, Tailscale VPN, firewall disabled (all ports open), OpenSSH (port 22, password auth enabled)
- **users.nix**: User accounts (joemitz with groups: networkmanager, wheel, docker, kvm, input; root), timezone (America/Los_Angeles), locale, polkit, passwordless sudo. Input group membership enables dotool keystroke injection for Handy dictation on Wayland
- **secrets.nix**: Complete sops-nix configuration for encrypted secrets management
- **services.nix**: Docker, NFS client, nix-ld (for Android SDK tools), 1Password CLI and GUI (with polkit), Bluetooth autopower service (powers on adapter after boot to workaround CSR dongle timeout), uinput kernel module and udev rules for dotool (enables keystroke injection for Handy dictation on Wayland/KWin), v4l2loopback virtual camera module (`/dev/video10`, see Hardware & Kernel), udev rule disabling USB wakeup for the Apple Magic Keyboard (05ac:029f) so it can't wake the machine from suspend, NH (Nix Helper), Nix settings (experimental features, trusted-users for signing and remote builds)
- **persistence.nix**: Impermanence configuration - root and home wipe on boot, state persisted to three subvolumes
- **snapper.nix**: Snapper configuration for Btrfs snapshots of persistence subvolumes (joemitz allowed user)
- **Filesystem**: Btrfs with subvolumes (@, @nix, @blank, @persist-root, @persist-dotfiles, @persist-userfiles) and zstd compression

**User Configuration** (modular structure in home/):
- **packages.nix**: All user packages organized by category - AWS (awscli2, awslogs), Android (android-studio, android-tools, jdk17, dotslash), Dev (watchman, claude-code, claude-desktop (pkgs/claude-desktop.nix), opencode from unstable, gh, github-copilot-cli, vscodium, nodejs_24, python3 (withPackages: pip, requests), devbox, jq, postman from unstable), Nix tools (nixd, nixpkgs-fmt, nixf, statix, deadnix, sops, nvd), Dictation (handy from unstable, dotool), Media (audacity, tidal-hifi, vlc), Meetings (tiny4linux, zoom-us, guvcview, facecam-bridge script, facecam-ctl script), Productivity (google-chrome, teams-for-linux, slack, gimp, thunderbird, bitwarden-desktop from unstable), Remote Desktop (remmina, parsec-bin), Terminal (btop, eza). Uses pinned nixpkgs input for tiny4linux built from nixpkgs-tiny4linux (to avoid unnecessary rebuilds on Rust updates). VSCodium is customized via overrideAttrs to blank out the letterpress logo SVG in empty editor groups (dark, light, hcDark, hcLight variants). Module header cleaned to include only required parameters (removed unused `config`). Note: tmux enabled via programs.tmux in tmux.nix, not listed here
- **git.nix**: Git with gitFull package, user config, useful aliases (co, st, br, hi, lb, ma, type, dump, pu, ad, ch, cp), editor set to nano, LFS support, libsecret credential helper (KDE Wallet)
- **ssh.nix**: SSH configuration with macbook host (192.168.0.232) and nixos-server host (192.168.0.115), modernized to use settings format
- **direnv.nix**: direnv with bash integration and nix-direnv support
- **bash.nix**: Shell aliases (ls→eza, top→btop, code→codium, c→claude, zzz→suspend, adb-reset→adb kill-server && adb start-server), nhs alias (rebuild+commit+push), nhb alias (stage for boot+commit+push), session variables (NODE_ENV, DEVICE_IP, HUSKY, NIXPKGS_ALLOW_UNFREE, ANDROID_HOME), Android SDK paths, secrets sourcing, tmux auto-attach
- **tmux.nix**: Tmux with custom keybindings (h/v for splits, n for new window, w/x for kill, Ctrl+K to clear, Ctrl+_ for Shift-Tab), mouse support, status bar
- **alacritty.nix**: Terminal with moonfly theme, JetBrainsMono Nerd Font, pure black background (#000000), and a Shift+Enter binding that sends ESC+CR (same as Alt+Enter) so Claude Code inserts a newline
- **firefox.nix**: Firefox browser enabled with explicit config path (.mozilla/firefox)
- **nixd.nix**: Nixd language server configuration with nixpkgs, NixOS, and home-manager IDE features (autocomplete, diagnostics, go-to-definition, formatting)
- **desktop-entries.nix**: XDG desktop entries for guvcview (opens the converted `/dev/video10` as YUYV 1920x1080 with `--capture=read`, not the raw Facecam), facecam-ctl ("Facecam Controls"), tiny4linux-gui, and VSCodium (with Wayland support flags); NumLock enabled in KDE Plasma via kcminputrc configuration
- **autostart.nix**: XDG autostart entries for application autostart (teams-for-linux configured as hidden with autostart disabled)

## Working with Packages

**Adding New Packages (IMPORTANT)**:

Before adding a package to `home/packages.nix` or system configuration, **ALWAYS verify the package name exists**:

1. **Search nixpkgs** to confirm the exact package name:
   ```bash
   nix-env -qaP | grep -i <package-name>
   ```

   Examples:
   ```bash
   nix-env -qaP | grep -i firefox
   nix-env -qaP | grep -i mail      # Search for mail-related packages
   nix-env -qaP | grep -i audacity  # Find audio editor
   ```

   **Why this method?**
   - Much faster than `nix search` (doesn't freeze)
   - Shows package attribute path (e.g., `nixos.audacity`)
   - Shows version number
   - Returns results in seconds instead of minutes

2. **Check package attribute path** - some packages are nested:
   - Wrong: `pkgs.merkuro` ❌
   - Correct: `pkgs.kdePackages.merkuro` ✅
   - Examples of nested packages:
     - `pkgs.kdePackages.*` - KDE applications
     - `pkgs.gnome.*` - GNOME applications
     - `pkgs.nodePackages.*` - Node.js packages
     - `pkgs.python3Packages.*` - Python packages

   Search within specific attribute namespace:
   ```bash
   nix-env -qaP | grep -i "kdePackages.*merkuro"
   ```

3. **Web search** if unsure:
   - Search: "nixos [package-name]" or "nixpkgs [package-name]"
   - Check https://search.nixos.org/packages
   - Check https://mynixos.com

**Common Mistakes**:
- Assuming package name matches upstream project name
- Not checking if package is in a nested attribute set
- Adding packages that don't exist in nixpkgs stable (may only be in unstable)
- Using `nix search` (slow and may freeze)

**Example Workflow**:
```bash
# User wants to install "foobar"
nix-env -qaP | grep -i foobar

# If not found, search variations:
nix-env -qaP | grep -i foo-bar
nix-env -qaP | grep -i foo

# Check online if still not found
```

**Checking Persistence After Installing New Software (CRITICAL)**:

After installing new packages/applications, **ALWAYS check if new directories need to be persisted**. This system uses full impermanence - root and home are wiped on every boot.

1. **Run the application and configure it** - let it create its data directories

2. **Find where it stores data**:
   ```bash
   find ~/.config ~/.local/share ~/.cache -type d -mtime -1 -iname "*appname*"
   ```

3. **Check if already covered by existing persistence**:
   - `.config`, `.local/share`, `.local/state`, `.cache` are broadly persisted
   - See `system/persistence.nix` for full list

4. **If new top-level directories are created** (e.g., `~/.newapp`):
   - Add them to `system/persistence.nix` in the appropriate section
   - See "Full System Impermanence" section below for details on persistence configuration

5. **Test after reboot** to ensure important data persists

**Common locations already persisted:**
- `.config` - Application configs including KDE Plasma
- `.local/share` - Application data, KDE data, keyrings
- `.local/state` - Application state
- `.cache` - Application caches
- `.ssh` - SSH keys and known_hosts
- `.mozilla` - Firefox profiles and data
- `.vscode-oss` - VSCodium settings and extensions

## Git Workflow

Git is configured with several useful aliases:
- `git co`: Quick commit (`git commit -m`)
- `git st`: Status
- `git br`: Branch
- `git hi`: Pretty log with graph and colors
- `git type`: Show object type (`cat-file -t`)
- `git dump`: Show object content (`cat-file -p`)
- `git pu`: Push
- `git ad`: Add
- `git ch`: Checkout
- `git cp`: Commit with message and push (`git commit -m "$1" && git push`)
- `git lb`: Show last 10 branch checkouts with colors
- `git ma`: Show last 30 merge commits with colors

Auto-setup-remote is enabled for pushing new branches. Git LFS is configured. Credential helper uses libsecret (KDE Wallet).

## Important Notes

- System state version: 26.05 (do not change without reading documentation)
- Home state version: 26.05
- Unfree packages are allowed system-wide
- The configuration auto-commits successfully applied changes to track system generations
- All .nix files and flake.lock have ownership fixed on activation to allow NH updates
- Using 6.6 LTS kernel (originally to avoid an AMD GPU bug in 6.12.10+, see https://bbs.archlinux.org/viewtopic.php?id=303556; kept for now while on NVIDIA)
- NVIDIA driver (open kernel modules) set as the video driver; the old amdgpu early-load initrd module was removed
- KVM module (kvm-amd) enabled for virtualization
- AMD CPU microcode updates enabled
- Module function parameters: Modules using no parameters use `_:` instead of `{ ... }:` for clarity. Only explicitly required parameters are included in module headers.

## Hardware & Kernel

**NVIDIA GPU Configuration** (replaced the AMD RX 6600 XT, 2026-11-27):
- GPU: NVIDIA RTX 3070 (Ampere). Video driver set to "nvidia" with the open kernel modules (`hardware.nvidia.open = true`)
- Modesetting enabled (`hardware.nvidia.modesetting.enable = true`)
- `hardware.nvidia.powerManagement.enable = true`: saves VRAM across suspend/resume
- Hardware acceleration enabled (32-bit support included)
- The old AMD-only settings were removed: the amdgpu initrd module and the `amdgpu.*` kernel parameters (runpm, gpu_recovery, dc_mst_support, dcdebugmask)
- Vulkan ICD for the NVIDIA GPU is at `/run/opengl-driver/share/vulkan/icd.d/nvidia_icd.json`

**Kernel**: 6.6 LTS (linuxPackages_6_6). Plan: revisit moving to linuxPackages_6_18 once the NVIDIA setup is stable (noted in boot.nix)

**Elgato Facecam virtual camera** (services.nix, packages.nix):
- The Facecam only outputs raw UYVY, which Chromium/Electron apps (Teams, Chrome) can't use
- `v4l2loopback` (kernel module from `config.boot.kernelPackages`, `devices=1 video_nr=10`, `exclusive_caps=1`) provides a virtual camera at `/dev/video10` labelled "Facecam (converted)"
- `facecam-bridge` (home/packages.nix) runs ffmpeg to convert the Facecam's UYVY 1920x1080@30 capture node into YUYV on `/dev/video10`. It runs as the `facecam-bridge` systemd user service (`systemd.user.services`, started with the session, `Restart=always`, 5s retry), so it holds the camera open for the whole session. The capture node is found by name (`Facecam` without `converted`, index 0) rather than a fixed `/dev/videoN`, and it retries until the camera is plugged in. Check with `systemctl --user status facecam-bridge`
- The guvcview launcher (desktop-entries.nix) opens `/dev/video10` directly, so it works while the bridge is running. It passes `--capture=read` because v4l2loopback exposes only 2 mmap buffers and guvcview asks for 3
- `facecam-ctl` (home/packages.nix, source in `pkgs/facecam-ctl.py`) is a tkinter slider GUI for the Facecam's UVC controls (brightness, contrast, zoom, etc.). It targets the real capture node (index 0, not the loopback copy) through `v4l2-ctl`, discovers controls from the device, and works while the bridge or Teams is streaming. Launch from the "Facecam Controls" desktop entry
- Select "Facecam (converted)" as the camera in the app. The module is built against the 6.6 LTS kernel, so it must be rebuilt if the kernel changes

**Swap**:
- 15.1 GiB swap partition on NVMe (/dev/nvme0n1p3, label: nixos-swap)
- Configured in hardware-configuration.nix: `/dev/disk/by-label/nixos-swap`
- Swap backs the GPU VRAM save during suspend (was amdgpu-specific; now handled by NVIDIA `powerManagement`)
- Suspend/resume: Fully working (ShapeCorners suspend/resume workaround removed, fixed in Plasma 6.6)

**Filesystem**:
- Root filesystem: Btrfs with subvolumes (@, @nix, @blank, @persist-root, @persist-dotfiles, @persist-userfiles)
- Mount options: compress=zstd, noatime, space_cache=v2 (on root), space_cache (on /nix)
- Root (@) subvolume: Rolls back to pristine @blank snapshot on every boot (stateless root)
- All persistence subvolumes: neededForBoot = true
- /persist-root: System state (NetworkManager, Docker, SSH keys, logs, etc.)
- /persist-dotfiles: User configs and application data (.config, .local, .ssh, .claude, etc.)
- /persist-userfiles: User documents and projects (nixos-config, anova, Documents, Downloads, etc.)
- All home files not explicitly persisted are wiped on reboot (stateless home)

**Snapper Snapshots**:
- Configured for persist-root, persist-dotfiles, and persist-userfiles
- Only snapshots persistent data (root and home are stateless, no point in snapshotting)
- User joemitz is allowed to manage snapshots
- Timeline creation and cleanup enabled for all configs
- All three configs have the same retention policy:
  - Hourly snapshots: 48 (2 days)
  - Daily snapshots: 7
  - Weekly snapshots: 4
  - Monthly snapshots: 12
  - Yearly snapshots: 2

## Development Environment

**Android Development**:
- Android Studio and android-tools installed
- ADB enabled system-wide
- nix-ld enabled for running Android SDK dynamically linked executables (AAPT2, CMake, Ninja, NDK tools) with graphics support (libgbm)
- nix-ld also includes libraries needed by the Android emulator CLI (libpulseaudio, libpng, zlib, util-linux, libxi, libxkbfile, libice, libsm, libbsd, libglvnd) so its Qt xcb plugin and audio/image deps resolve
- `android-emulator` wrapper (home/packages.nix) launches the SDK emulator with `-gpu host -no-audio`, points `VK_ICD_FILENAMES` at the NVIDIA ICD (`/run/opengl-driver/share/vulkan/icd.d/nvidia_icd.json`, overridable via env) and adds libglvnd's GLX to `LD_LIBRARY_PATH`, because the emulator's bundled Vulkan loader can't find the system ICDs on NixOS. (Was Mesa RADV for the AMD GPU.) Usage: `android-emulator -avd <name> [flags]`
- Environment variables configured in home.nix:
  - ANDROID_HOME: $HOME/Android/Sdk
  - PATH includes emulator and platform-tools
  - ANDROID_RELEASE_KEY_ALIAS="release-key"
  - ANDROID_KEYSTORE_ALIAS="Anova"

**Docker**: Enabled with user in docker group

**Node.js**: Version 24 installed

**Nix Development Tools**:
- **nixd**: Nix language server providing IDE features (autocomplete, diagnostics, go-to-definition, formatting)
  - Configuration: `~/.config/nixd/config.json` (managed by home-manager)
  - Configured to use flake at `/home/joemitz/nixos-config`
  - Provides completion for nixpkgs, NixOS options, and home-manager options
- **deadnix**: Auto-fix tool for removing unused Nix code
  - Automatically runs via `deadnix -e .` when using `nhs` or `nhb` aliases
  - Removes: unused lambda arguments, unused let bindings, unused variables
  - Manual usage: `deadnix /path/to/dir` (check only), `deadnix -e /path/to/dir` (auto-fix)
  - Options: `-l` (skip lambda args), `-_` (skip underscore-prefixed bindings)
- **statix**: Linter with auto-fix for Nix code style issues
  - Automatically runs via `statix fix .` when using `nhs` or `nhb` aliases (after deadnix)
  - Fixes: empty patterns (converts `{ ... }:` to `_:`), redundant bindings, empty let blocks, manual inherits, and other style issues
  - Manual usage: `statix check /path/to/dir` (check only), `statix fix /path/to/dir` (auto-fix)
  - Dry-run: `statix fix --dry-run /path/to/dir` (preview changes without modifying files)
  - List all checks: `statix list`
- **nixf-tidy**: Command-line linter for Nix files (diagnostic only, no auto-fix)
  - Checks for unused arguments, unnecessary `rec` keywords, and other code issues
  - Outputs JSON array of diagnostics
  - Usage: `nixf-tidy --variable-lookup < file.nix`
  - Scan all config files: `for file in /home/joemitz/nixos-config/{system,home}/*.nix /home/joemitz/nixos-config/flake.nix /home/joemitz/nixos-config/pkgs/*.nix /home/joemitz/nixos-config/cachix/*.nix; do if [ -f "$file" ]; then result=$(nixf-tidy --variable-lookup < "$file" 2>&1); if [ "$result" != "[]" ]; then echo "=== $file ==="; echo "$result"; fi; fi; done`
  - Empty output `[]` means no errors found
- **nixpkgs-fmt**: Nix code formatter used by nixd
- **nvd**: NixOS diff tool showing changes between configurations
  - Used by nhs alias to detect kernel/systemd changes and recommend reboot if needed
  - Provides detailed diff output via `nvd diff /run/booted-system /run/current-system`

**Additional Environment Variables**:
- NODE_ENV=development
- DEVICE_IP=192.168.0.249
- PHONE_ID=RFCWC0Q2F6R (Android device identifier)
- HUSKY=0 (disables git hooks)
- NIXPKGS_ALLOW_UNFREE=1 (allows unfree packages in nix-shell, nix-env, and other imperative nix commands)
- ELECTRON_OZONE_PLATFORM_HINT=wayland (enables Wayland for Electron apps on KDE Plasma)
- ANDROID_HOME=$HOME/Android/Sdk

## Secrets Management

This configuration uses [sops-nix](https://github.com/Mic92/sops-nix) to manage secrets securely.

**Files**:
- `secrets/secrets.yaml` - Encrypted secrets (safe to commit to git)
- `.sops.yaml` - sops configuration in root (safe to commit)
- `secrets/secrets-template.yaml` - Unencrypted template (NOT committed, in .gitignore)
- `/persist-dotfiles/home/joemitz/.config/sops/age/keys.txt` - Your age private key (NEVER commit! Back this up securely!)
- `~/.config/secrets.env` - Generated file sourced by bash (auto-created on rebuild)

**How It Works**:
1. Secrets stored encrypted in `secrets/secrets.yaml` using age encryption
2. On system activation, sops-nix decrypts and creates `~/.config/secrets.env`
3. Bash automatically sources this file, making secrets available as environment variables

**Editing Secrets**:
```bash
nix-shell -p sops --run "sops secrets/secrets.yaml"
```

**Updating a Single Secret Non-Interactively**:

Keys in `secrets.yaml` use **lowercase snake_case** (e.g., `npm_token`, not `NPM_TOKEN`). Always verify the exact key name first, then use `--set`:
```bash
# Check exact key names
nix-shell -p sops --run "sops --decrypt secrets/secrets.yaml" | grep -v '^sops:' | grep '^[a-zA-Z]' | cut -d: -f1

# Update a key (use the exact lowercase name from above)
nix-shell -p sops --run "sops --set '[\"npm_token\"] \"<value>\"' secrets/secrets.yaml"
```

**WARNING**: `sops --set` silently creates a new key if the key name doesn't match — always verify the key name before using `--set`, or use the interactive editor instead.

**Adding New Secrets**:
1. Edit encrypted file: `nix-shell -p sops --run "sops secrets/secrets.yaml"`
2. Update `system/secrets.nix`: Add to `sops.secrets` and `sops.templates."secrets.env".content`
3. Rebuild: `nhs`

**Managed Secrets**:
- API Keys: NPM_TOKEN, OPENAI_API_KEY, CIRCLECI_TOKEN (ANTHROPIC_API_KEY was removed from sops; `nhs` runs `claude -p` with `env -u ANTHROPIC_API_KEY` so it uses the subscription login)
- Android: ANDROID_RELEASE_KEYSTORE_PASSWORD, ANDROID_RELEASE_KEY_PASSWORD, ANDROID_KEYSTORE_PASSWORD
- Production: APC_WSS_ADMIN_BEARER_TOKEN, APC_WSS_FIREBASE_ADMIN_CONFIG, APC_WSS_A3_PG_PASSWORD

**Generated Environment Variables**:
The secrets.env template includes both secrets and non-secret constants:
- Android aliases: ANDROID_RELEASE_KEY_ALIAS="release-key", ANDROID_KEYSTORE_ALIAS="Anova"
- Google KMS: APC_WSS_GOOGLE_KMS_A3_SECRET_KEYRING, APC_WSS_GOOGLE_KMS_A3_SECRET_KEY_NAME
- PostgreSQL: APC_WSS_A3_PG_HOST, APC_WSS_A3_PG_PORT, APC_WSS_A3_PG_USER, APC_WSS_A3_PG_DATABASE

**Security**:
- ✅ Commit: `secrets/secrets.yaml`, `.sops.yaml`
- ❌ Never commit: `~/.config/sops/age/keys.txt`, `secrets/secrets-template.yaml`
- Always back up your age private key securely
- Secrets only decrypted locally during system activation

**Troubleshooting**:
- Secrets not loading? Check `~/.config/secrets.env` exists, rebuild with `nhs`, start new bash session
- Can't decrypt? Verify age key exists and public key in `.sops.yaml` matches
- Rotate key: Generate new with `age-keygen`, update `.sops.yaml`, run `sops updatekeys secrets.yaml`

## Custom Packages

**Tiny4Linux** (pkgs/tiny4linux.nix):
- Linux controller for OBSBOT Tiny2 camera
- Version: 2.2.1 from github:OpenFoxes/Tiny4Linux
- Built from Rust source with GUI and CLI features
- Desktop entry created for easy access
- Launch: `tiny4linux-gui` or from application menu
- Build notes:
  - Uses `fetchCargoVendor` with preBuild hook to patch fetch-cargo-vendor-util (adds User-Agent header for crates.io compatibility)
  - Both GUI and CLI binaries wrapped with `WGPU_BACKEND=vulkan` for graphics backend support
  - Library paths: wayland, libxkbcommon, libGL, vulkan-loader

**Claude Desktop** (pkgs/claude-desktop.nix):
- Official Claude Desktop Linux beta, repackaged from `https://downloads.claude.ai/claude-desktop/apt/stable` (adapted from github:poeck/claude-desktop-nix-flake, whose auto-updater is broken)
- Installed via `home/packages.nix` (built from stable `pkgs.callPackage`, NOT pkgs-unstable: its libs must use the same glibc as the system or browser login silently fails with a GLIBC_2.43 error), launched as `claude-desktop`
- The wrapper must NOT export `LD_LIBRARY_PATH`: it leaks into every child process (kde-open, firefox, git) and breaks them with library version mismatches, so "Continue with Google" silently does nothing. Runtime libs go into each binary's RPATH via `runtimeDependencies` instead. Don't re-add `--prefix LD_LIBRARY_PATH` to `gappsWrapperArgs`
- No hardcoded version or hash: the derivation parses the apt `Packages` index (`claude-desktop-packages` flake input) and builds the newest `claude-desktop` entry. `nhs` refreshes that input on every rebuild; to update manually, run `nix flake update claude-desktop-packages`
- Patches the bundled VM code (firmware, virtiofsd paths) to point at nix store paths. If the build fails with "Could not identify Claude Desktop VM code chunk" or "failed to patch ..." after an upstream release, the patch regexes in `pkgs/claude-desktop.nix` need updating
- Also patches the app's hardcoded PATH allowlist (spawned processes such as kde-open) to add `/etc/profiles/per-user/$USER/bin`. Without it, "Continue with Google" fails with "Could not find the program 'firefox'" because the home-manager profile is missing from PATH. The build fails with "Could not find Claude Desktop PATH allowlist to patch" if upstream changes that allowlist

**Devbox** (pkgs/devbox.nix):
- Instant, easy, predictable shells and containers
- Version: 0.18.3 (tracks upstream GitHub releases, not nixpkgs)
- Reason for custom package: nixpkgs lags behind upstream releases; devbox 0.18.0+ removed the Jetify Cloud browser-login flow (devbox auth/cache/secrets) that broke when Jetify's login page went down
- Binary package downloaded directly from github.com/jetify-com/devbox releases for latest upstream updates

## Terminal & Shell

**Tmux Configuration**:
- Auto-attach to "main" session on bash login
- Mouse support enabled
- Custom split keybindings: `h` (horizontal), `v` (vertical)
- Window management: `n` (new), `w` (kill window), `x` (kill pane)
- Pane movement with arrow keys
- Ctrl+K to clear console
- Ctrl+_ mapped to Shift-Tab
- Status bar enabled with session name

**Alacritty Terminal**:
- Theme: moonfly
- Font: JetBrainsMono Nerd Font (Regular, Bold, Italic), size 12.0
- Background: pure black (#000000)
- Custom magenta colors (#d79600 normal, #ffbf5f bright)
- Shift+Enter sends `\u001b\r` (ESC+CR, same as Alt+Enter) so Claude Code inserts a newline instead of submitting

**Bash Configuration**:
- Sources ~/.alias if exists
- Auto-sources ~/.config/secrets.env
- Auto-attaches to tmux "main" session on login (unless already in tmux)
- Custom prompt: Shows current directory and git branch (if in a repo): `dir(branch)$` (dir in blue, branch in yellow)
- PATH includes `$HOME/.local/bin` for native Claude Code installation and other local binaries
- Shell aliases: `ls`→`eza`, `top`→`btop`, `code`→`codium`, `c`→`claude`, `nano`→`micro`, `zzz`→`systemctl suspend`, `needsrestart`→`_check_needs_restart`
- Helper function `_check_needs_restart`: Checks if running system is out of sync with active generation by comparing kernel/systemd packages in nvd diff output (column 3). Returns reboot recommendation or status message.
- `nhs` alias: Full rebuild + auto-commit + push workflow (invokes Claude Haiku via `env -u ANTHROPIC_API_KEY claude -p` to generate commit message and update CLAUDE.md with important changes only)
- `nhb` alias: Stage for boot + auto-commit + push workflow

## Network & Remote Access

**SSH Configuration**:
- Macbook host: 192.168.0.232 (user: joemitz)
- NixOS server host: 192.168.0.115 (user: joemitz) - configured with bash shell, SSH keep-alive (60s interval, 3 retries), and TTY allocation

**OpenSSH Server**:
- Port: 22 (TCP)
- Password authentication: enabled

**Tailscale VPN**:
- Enabled for secure remote access
- Firewall disabled - all ports open

**NFS Client**:
- rpcbind enabled for NFS support

**Wake-on-LAN**:
- Enabled on interface enp6s0

**Firewall**:
- Disabled - all ports open, no filtering

## Full System Impermanence

This system uses **full impermanence** - both root and home filesystems are wiped and restored to a clean state on every boot. This provides a truly stateless, reproducible system where only explicitly declared state persists.

**How it works**:
1. During boot, after devices are available but before root is mounted
2. The system mounts the Btrfs root volume
3. Recursively deletes all nested subvolumes under @ (root)
4. Deletes the @ subvolume itself
5. Creates a fresh @ subvolume from the @blank snapshot
6. Continues normal boot process

**What persists**:
- `/nix` - Mounted from @nix subvolume (Nix store, always persistent)
- `/persist-root` - Mounted from @persist-root subvolume, contains system state:
  - System state: logs, NetworkManager connections, Docker data, Bluetooth pairings
  - Service state: Tailscale, CUPS, SDDM, systemd timers
  - SSH host keys and machine-id
- `/persist-dotfiles` - Mounted from @persist-dotfiles subvolume, contains user configs:
  - Application configs: .config, .local, .ssh, .claude, .aws, .parsec
  - Development caches: .gradle, .npm, .cargo, .compose-cache, .android
  - Development settings: .react-native-cli, .java
  - Browser data: .mozilla, .thunderbird, .cache
  - Application data: .zoom, .vscode-oss, .var (flatpak)
  - Visual customization: .icons, .pki
- `/persist-userfiles` - Mounted from @persist-userfiles subvolume, contains user data:
  - Projects: nixos-config, anova
  - User directories: Documents, Downloads, Pictures, Videos, Music, Desktop
  - Development tools: Android SDK, Postman collections
  - Miscellaneous: misc directory
  - Root-level CLAUDE.md file

**What gets wiped on every boot**:
- Entire root filesystem (/) except /nix and persistence mounts
- Entire home directory (~) except explicitly persisted files/directories
- Any temporary files, system logs not in /persist-root
- Any user files not in /persist-dotfiles or /persist-userfiles

**Benefits**:
- Truly clean slate on every boot - no accumulated cruft anywhere
- Reproducible system and home state
- Forces explicit declaration of what should persist
- Makes it obvious what state is truly necessary
- Easy rollback from any issue - just reboot
- KDE Plasma settings, SSH keys, and dev tools persist correctly

**Impermanence Configuration**:
- Uses the impermanence NixOS module
- Three separate persistence points for organized state management
- hideMounts enabled to keep persistence mounts hidden from file browsers
- Directories and files explicitly listed for persistence in system/persistence.nix

### Adding Persistence to Existing Directories (CRITICAL)

**⚠️ WARNING**: When adding impermanence configuration to a directory that already contains data, the bind mount will **shadow/hide** the existing files, making them inaccessible. This is a common pitfall that can cause apparent data loss.

**How Bind Mounts Work**:
- When impermanence creates a bind mount from `/persist-*/path` to `~/path`, it mounts the persistent storage location OVER the target
- Any files that already existed at `~/path` become hidden underneath the mount
- Hidden files are NOT accessible and will be permanently deleted on next reboot (when root is wiped)

**Correct Workflow for Adding Persistence to Existing Data**:

1. **BEFORE adding to persistence.nix**: Manually copy existing data to persistent storage
   ```bash
   # Example: Adding persistence for ~/.thunderbird
   sudo cp -a ~/.thunderbird /persist-dotfiles/home/joemitz/
   sudo chown -R joemitz:users /persist-dotfiles/home/joemitz/.thunderbird
   ```

2. **Add the directory to `system/persistence.nix`**:
   ```nix
   environment.persistence."/persist-dotfiles" = {
     users.joemitz = {
       directories = [
         ".thunderbird"  # Now safe to add
         # ... other dirs
       ];
     };
   };
   ```

3. **Rebuild and verify**:
   ```bash
   nhs  # or sudo nixos-rebuild switch
   ```

**Recovery Procedure (If You Forgot to Migrate First)**:

If you already added persistence and your data disappeared:

1. **Stop any applications using the directory** (e.g., `pkill -f thunderbird`)

2. **Unmount the bind mount to reveal hidden data**:
   ```bash
   sudo umount ~/.thunderbird
   ```

3. **Check if original data exists underneath**:
   ```bash
   ls -la ~/.thunderbird/
   du -sh ~/.thunderbird/  # Check size
   ```

4. **If data exists, migrate it to persistent storage**:
   ```bash
   # Remove empty persistent directory
   sudo rm -rf /persist-dotfiles/home/joemitz/.thunderbird

   # Copy original data to persistent storage
   sudo cp -a ~/.thunderbird /persist-dotfiles/home/joemitz/
   sudo chown -R joemitz:users /persist-dotfiles/home/joemitz/.thunderbird

   # Remount bind mount
   sudo mount --bind /persist-dotfiles/home/joemitz/.thunderbird ~/.thunderbird
   ```

5. **Verify data is accessible and correct**:
   ```bash
   ls -la ~/.thunderbird/
   # Start application and verify settings are restored
   ```

**Important Notes**:
- The impermanence module does NOT automatically migrate existing data
- Hidden files underneath bind mounts will NOT survive a reboot
- Always verify data is in persistent storage before rebooting: `ls -la /persist-dotfiles/home/joemitz/<directory>`
- Lesson learned from Thunderbird incident (Jan 22, 2026): 2 email accounts were hidden by bind mount and nearly lost

**References**:
- [GitHub Issue #169 - Handle bind mount of directory that already has content](https://github.com/nix-community/impermanence/issues/169)
- [NixOS Wiki - Impermanence](https://nixos.wiki/wiki/Impermanence)

## Backup System

**Kopia Backup Configuration**:
- Service: `kopia-server` runs local Kopia backup server on http://0.0.0.0:51515 (no authentication)
- Configuration: Insecure mode enabled (--insecure), no TLS, no password (--without-password), CSRF token checks disabled (--disable-csrf-token-checks)
- Note: Kopia server runs without authentication - use only on trusted networks
- Firewall: TCP port 51515 open for network access (in addition to SSH port 22)

**Backup Status**:
- Borg backup service has been removed
- System relies on Snapper snapshots for local point-in-time recovery
- Manual backup tools (Kopia) available for offsite backup if needed
- Kopia server accessible on port 51515 (firewall disabled)

## MCP-NixOS Server

[mcp-nixos](https://github.com/utensils/mcp-nixos) is an MCP server that gives Claude Code real-time access to NixOS ecosystem data, preventing hallucinations about package names, option names, and configuration syntax.

**What it provides**:
- 130K+ NixOS packages with metadata and version history
- 23K+ NixOS system configuration options
- 5K+ Home Manager options
- Flake discovery via FlakeHub, Nix function search via Noogle
- Package version history with nixpkgs commit hashes (via NixHub)

**Installation** (already configured in `~/.claude/settings.json`):
```json
{
  "mcpServers": {
    "nixos": {
      "command": "nix",
      "args": ["run", "github:utensils/mcp-nixos", "--"]
    }
  }
}
```
Uses `nix run` so no separate install is needed — Nix downloads and caches it on first use.

**Tools exposed to Claude**:
- `nix` — unified query tool: search packages, browse NixOS/Home Manager/nix-darwin options, look up flakes and Nix functions, check binary cache status. Supports all channels (nixos-unstable, nixos-24.11, etc.)
- `nix_versions` — version history tool: retrieve historical package versions and the nixpkgs commit hash for a specific version (useful for pinning)

**When to use it**:
Always use the `nix` MCP tool proactively whenever it would provide helpful information — do not rely on training data for NixOS/nixpkgs facts that may be stale or hallucinated. This includes:
- Verifying exact package attribute paths before adding to `home/packages.nix` (faster than `nix-env -qaP`)
- Looking up correct NixOS or Home Manager option names and their types/defaults
- Finding the right nixpkgs commit to pin for a specific package version
- Checking whether a package exists in stable vs unstable
- Any time you're unsure about a package name, option path, or configuration syntax

**Example queries**:
```
# Find exact package name
nix search packages "firefox" channel:nixos-unstable

# Check a NixOS option
nix search options "services.tailscale"

# Check a Home Manager option
nix search home-manager "programs.tmux"

# Get version history for a package
nix_versions package:"nodejs" channel:nixos-unstable
```
