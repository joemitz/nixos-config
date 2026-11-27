{ pkgs, ... }:

{
  # Bootloader
  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;

  # Kept on 6.6 LTS (originally pinned for an AMD GPU bug in 6.12.10+, see
  # https://bbs.archlinux.org/viewtopic.php?id=303556). Switched to NVIDIA RTX 3070;
  # revisit moving to linuxPackages_6_18 once the NVIDIA setup is stable.
  boot.kernelPackages = pkgs.linuxPackages_6_6;

  # Root impermanence: Rollback root subvolume to pristine state on boot.
  # Runs as a systemd initrd service (required for NixOS 26.05+ where systemd initrd is default).
  # Must run after device discovery (initrd-root-device.target) and before root is mounted (sysroot.mount).
  boot.initrd.systemd.enable = true;
  boot.initrd.systemd.services.rollback = {
    description = "Roll back root subvolume to blank snapshot";
    wantedBy = [ "initrd.target" ];
    after = [ "initrd-root-device.target" ];
    before = [ "sysroot.mount" ];
    unitConfig.DefaultDependencies = "no";
    serviceConfig.Type = "oneshot";
    script = ''
      set -e
      mkdir -p /mnt
      mount -t btrfs -o subvolid=5 /dev/disk/by-label/nixos /mnt

      # Delete nested subvolumes using bash built-ins (grep/cut unavailable in systemd initrd)
      while subvols=$(btrfs subvolume list -o /mnt/@) && [ -n "$subvols" ]; do
        while IFS= read -r line; do
          subvol=''${line##* }
          echo "deleting /$subvol subvolume..."
          btrfs subvolume delete "/mnt/$subvol" || true
        done <<< "$subvols"
      done

      echo "deleting /@ subvolume..."
      btrfs subvolume delete /mnt/@
      echo "restoring blank /@ subvolume..."
      btrfs subvolume snapshot /mnt/@blank /mnt/@
      umount /mnt
    '';
  };
}
