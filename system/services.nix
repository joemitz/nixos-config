{ config, pkgs, ... }:

{
  # Allow unfree packages
  nixpkgs.config.allowUnfree = true;

  # Enable nix-ld for running dynamically linked executables (Android SDK tools, Electron)
  programs.nix-ld = {
    enable = true;
    libraries = with pkgs; [
      glib gtk3 gdk-pixbuf dbus
      nss nspr
      atk at-spi2-atk at-spi2-core
      cups libdrm
      cairo pango
      xorg.libX11 xorg.libXcomposite xorg.libXdamage xorg.libXext
      xorg.libXfixes xorg.libXrandr xorg.libxcb
      libxkbcommon expat
      alsa-lib udev
      mesa libgbm
      # Android emulator (CLI): audio, image, Qt xcb plugin deps
      libpulseaudio libpng zlib util-linux.lib
      libxi libxkbfile libice libsm libbsd libglvnd
    ];
  };

  # Enable 1Password CLI and GUI
  programs._1password.enable = true;
  programs._1password-gui = {
    enable = true;
    # Allow unlocking with system password (requires polkit)
    polkitPolicyOwners = [ "joemitz" ];
  };

  # Enable NFS client support
  services.rpcbind.enable = true;

  # Grant the "input" group access to /dev/uinput so dotool (used by Handy for
  # dictation) can inject keystrokes on Wayland/KWin, which lacks the
  # virtual-keyboard protocol wtype depends on.
  boot.kernelModules = [ "uinput" "v4l2loopback" ];

  # Virtual camera (/dev/video10) used by `facecam-bridge`. The Elgato Facecam
  # only outputs raw UYVY, which Chromium/Electron (Teams, Chrome) can't use, so
  # the bridge converts it to YUYV on this loopback device.
  boot.extraModulePackages = [ config.boot.kernelPackages.v4l2loopback ];
  boot.extraModprobeConfig = ''
    options v4l2loopback devices=1 video_nr=10 card_label="Facecam (converted)" exclusive_caps=1
  '';
  services.udev.extraRules = ''
    KERNEL=="uinput", SUBSYSTEM=="misc", TAG+="uaccess", OPTIONS+="static_node=uinput", GROUP="input", MODE="0660"

    # Don't let the Apple Magic Keyboard (USB) wake the machine from suspend
    ACTION=="add|change", SUBSYSTEM=="usb", ATTR{idVendor}=="05ac", ATTR{idProduct}=="029f", ATTR{power/wakeup}="disabled"
  '';

  # Enable Docker
  virtualisation.docker.enable = true;

  # NH (Nix Helper) - modern replacement for nixos-rebuild
  programs.nh = {
    enable = true;
    flake = "/home/joemitz/nixos-config";
    clean = {
      enable = true;  # Auto-clean weekly, keep last 30 days (prevents /boot from filling up)
      dates = "weekly";
      extraArgs = "--keep-since 30d";
    };
  };

  # Fix ownership of NixOS configuration files
  # Ensures nh can update flake.lock without permission errors
  system.activationScripts.fix-nixos-config-permissions = ''
    chown -R joemitz:users /home/joemitz/nixos-config/*.nix /home/joemitz/nixos-config/flake.lock 2>/dev/null || true
  '';

  # Power on Bluetooth adapter at boot.
  # The CSR clone dongle (0a12:0001) times out during HCI_OP_RESET on init,
  # leaving the adapter DOWN when bluetoothd's AutoEnable runs. A short delay
  # lets the adapter settle before we explicitly power it on.
  systemd.services.bluetooth-autopower = {
    description = "Power on Bluetooth adapter after boot";
    after = [ "bluetooth.service" ];
    wantedBy = [ "multi-user.target" ];
    serviceConfig = {
      Type = "oneshot";
      ExecStartPre = "${pkgs.coreutils}/bin/sleep 5";
      ExecStart = "${pkgs.bluez}/bin/bluetoothctl power on";
      RemainAfterExit = true;
    };
  };

  # Nix settings
  nix.settings = {
    experimental-features = [ "nix-command" "flakes" ];
    download-buffer-size = 536870912; # 512 MiB
    trusted-users = [ "root" "joemitz" ];
  };
}
