{ pkgs, pkgs-unstable, claude-code, claude-desktop-packages, tiny4linux, pkgs-tiny4linux, ... }:

let
  # Blank out the "letterpress" logo shown in an empty editor group (no tabs
  # open) so the pane is just its background color instead of the VSCodium logo.
  vscodium = pkgs.vscodium.overrideAttrs (oldAttrs: {
    postInstall = (oldAttrs.postInstall or "") + ''
      for variant in dark light hcDark hcLight; do
        f="$out/lib/vscode/resources/app/out/media/letterpress-$variant.svg"
        chmod +w "$f"
        echo '<svg xmlns="http://www.w3.org/2000/svg"></svg>' > "$f"
      done
    '';
  });

  # Android emulator with host GPU rendering on NixOS. The SDK's emulator ships
  # its own Vulkan loader, which can't find the system's ICDs, and needs libglvnd's
  # libGL for its GLX probe. Usage: android-emulator -avd <name> [emulator flags]
  # (VK_ICD_FILENAMES can be overridden for a different GPU.)
  android-emulator = pkgs.writeShellScriptBin "android-emulator" ''
    export VK_ICD_FILENAMES="''${VK_ICD_FILENAMES:-/run/opengl-driver/share/vulkan/icd.d/nvidia_icd.json}"
    export LD_LIBRARY_PATH="${pkgs.libglvnd}/lib:/run/opengl-driver/lib''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
    exec "$HOME/Android/Sdk/emulator/emulator" -gpu host -no-audio "$@"
  '';

  # Elgato Facecam only outputs raw UYVY, which Chromium/Electron can't use.
  # This converts it to YUYV on the v4l2loopback device /dev/video10 ("Facecam
  # (converted)"). Run it during a call, Ctrl+C to stop (it holds the camera open).
  facecam-bridge = pkgs.writeShellScriptBin "facecam-bridge" ''
    exec ${pkgs.ffmpeg}/bin/ffmpeg -hide_banner -loglevel warning \
      -f v4l2 -input_format uyvy422 -video_size 1920x1080 -framerate 30 -i /dev/video1 \
      -pix_fmt yuyv422 -f v4l2 /dev/video10
  '';

  # Slider GUI for the Elgato Facecam's controls (brightness, contrast, zoom, ...).
  # Targets the real camera node, so it works while facecam-bridge / Teams stream.
  facecam-ctl = pkgs.writeShellScriptBin "facecam-ctl" ''
    export V4L2_CTL=${pkgs.v4l-utils}/bin/v4l2-ctl
    exec ${pkgs.python3.withPackages (ps: [ ps.tkinter ])}/bin/python3 ${../pkgs/facecam-ctl.py} "$@"
  '';
in
{
  home.packages = [

    # AWS
    pkgs.awscli2
    pkgs.awslogs

    # Android
    pkgs.android-studio
    pkgs.android-tools
    pkgs.jdk17
    android-emulator
    facecam-bridge
    facecam-ctl
    pkgs.dotslash

    # Dev
    pkgs.watchman
    claude-code.packages.x86_64-linux.default
    (pkgs.callPackage ../pkgs/claude-desktop.nix { packagesFile = claude-desktop-packages; })
    pkgs-unstable.opencode
    pkgs.nerd-fonts.jetbrains-mono
    pkgs.gh
    pkgs.github-copilot-cli
    vscodium
    pkgs.nodejs_24
    (pkgs.python3.withPackages (ps: [
      ps.pip
      ps.requests
    ]))
    (pkgs.callPackage ../pkgs/devbox.nix { })
    pkgs.jq
    pkgs-unstable.postman

    # Nix
    pkgs.nixd
    pkgs.nixpkgs-fmt
    pkgs.nixf
    pkgs.statix
    pkgs.deadnix
    pkgs.sops
    pkgs.nvd

    # Media
    pkgs.audacity
    pkgs.tidal-hifi
    pkgs.vlc

    # Dictation
    pkgs-unstable.handy
    pkgs.dotool

    # Meetings
    (pkgs-tiny4linux.callPackage ../pkgs/tiny4linux.nix { src = tiny4linux; })
    pkgs.zoom-us
    pkgs.guvcview

    # Productivity
    pkgs.google-chrome
    pkgs.teams-for-linux
    pkgs.slack
    pkgs.gimp
    pkgs.thunderbird

    # Remote Desktop
    pkgs.remmina
    pkgs.parsec-bin

    # Terminal
    pkgs.btop
    pkgs.eza
  ];
}
