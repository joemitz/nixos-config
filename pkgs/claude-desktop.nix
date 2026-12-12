# Official Claude Desktop Linux beta, repackaged from Anthropic's apt repo
# (https://downloads.claude.ai/claude-desktop/apt/stable). Adapted from
# github:poeck/claude-desktop-nix-flake, whose auto-updater is broken.
#
# The version and hash are not hardcoded: `packagesFile` is the apt
# `binary-amd64/Packages` metadata, pinned as a non-flake input in flake.nix.
# `nix flake update claude-desktop-packages` re-fetches it and this derivation
# picks the newest entry, so the app follows Anthropic's releases.
#
# Do NOT export LD_LIBRARY_PATH from the wrapper: it leaks into every process
# the app spawns (xdg-open -> kde-open -> firefox) and breaks them with library
# version mismatches, so "Continue with Google" silently does nothing. Libraries
# go in the binaries' RPATH via runtimeDependencies instead. Build with stable
# nixpkgs (pkgs) so libs match the system glibc.
{
  lib,
  packagesFile,
  stdenv,
  fetchurl,
  dpkg,
  asar,
  autoPatchelfHook,
  makeWrapper,
  wrapGAppsHook3,
  alsa-lib,
  at-spi2-core,
  cairo,
  cups,
  dbus,
  expat,
  fontconfig,
  freetype,
  gdk-pixbuf,
  glib,
  gtk3,
  libayatana-appindicator,
  libcap_ng,
  libdrm,
  libgbm,
  libGL,
  libnotify,
  libpulseaudio,
  libsecret,
  libseccomp,
  libuuid,
  libva,
  libxkbcommon,
  libx11,
  libxscrnsaver,
  libxcomposite,
  libxcursor,
  libxdamage,
  libxext,
  libxfixes,
  libxi,
  libxrandr,
  libxrender,
  libxtst,
  libxcb,
  mesa,
  nspr,
  nss,
  OVMF,
  pango,
  pipewire,
  perl,
  qemu,
  systemd,
  trash-cli,
  vulkan-loader,
  wayland,
  xdg-utils,
}:

let
  debArch = "amd64";

  # Parse the apt metadata into { version, sha256 } and take the newest entry.
  field = name: block:
    let m = builtins.match ".*(^|\n)${name}: ([^\n]+).*" block;
    in if m == null then null else builtins.elemAt m 1;
  entries = builtins.filter (e: e.version != null && e.sha256 != null && e.package == "claude-desktop") (
    map
      (block: {
        package = field "Package" block;
        version = field "Version" block;
        sha256 = field "SHA256" block;
      })
      (lib.splitString "\n\n" (builtins.readFile packagesFile))
  );
  latest = builtins.foldl'
    (a: b: if lib.versionOlder a.version b.version then b else a)
    (builtins.head entries)
    entries;

  firmwareCodePath = "${OVMF.fd}/FV/OVMF_CODE.fd";

  runtimeLibs = [
    alsa-lib
    at-spi2-core
    cairo
    cups
    dbus
    expat
    fontconfig
    freetype
    gdk-pixbuf
    glib
    gtk3
    libayatana-appindicator
    libcap_ng
    libdrm
    libgbm
    libGL
    libnotify
    libpulseaudio
    libsecret
    libseccomp
    libuuid
    libva
    libxkbcommon
    mesa
    nspr
    nss
    pango
    pipewire
    stdenv.cc.cc.lib
    systemd
    vulkan-loader
    wayland
    libx11
    libxscrnsaver
    libxcomposite
    libxcursor
    libxdamage
    libxext
    libxfixes
    libxi
    libxrandr
    libxrender
    libxtst
    libxcb
  ];

  runtimeBins = [
    glib
    qemu
    trash-cli
    xdg-utils
  ];
in
stdenv.mkDerivation (finalAttrs: {
  pname = "claude-desktop";
  inherit (latest) version;

  src = fetchurl {
    url = "https://downloads.claude.ai/claude-desktop/apt/stable/pool/main/c/claude-desktop/claude-desktop_${finalAttrs.version}_${debArch}.deb";
    hash = "sha256:${latest.sha256}";
  };

  nativeBuildInputs = [
    dpkg
    asar
    autoPatchelfHook
    makeWrapper
    perl
    wrapGAppsHook3
  ];

  buildInputs = runtimeLibs;

  # Put the runtime libs in each binary's own RPATH (covers libs Electron
  # dlopens) instead of exporting LD_LIBRARY_PATH from the wrapper: that
  # variable is inherited by every process the app spawns (kde-open, firefox,
  # git, ...) and breaks them with library version mismatches.
  runtimeDependencies = map lib.getLib runtimeLibs;

  dontConfigure = true;
  dontBuild = true;
  dontStrip = true;
  dontWrapGApps = true;

  unpackPhase = ''
    runHook preUnpack
    dpkg-deb --fsys-tarfile "$src" | tar --extract --file - --no-same-permissions
    runHook postUnpack
  '';

  installPhase = ''
    runHook preInstall

    mkdir -p "$out/lib" "$out/share"
    cp -a usr/lib/claude-desktop "$out/lib/"
    cp -a usr/share/applications usr/share/icons usr/share/doc "$out/share/"

    for desktopFile in "$out/share/applications/"*.desktop; do
      substituteInPlace "$desktopFile" \
        --replace-fail "Exec=claude-desktop" "Exec=$out/bin/claude-desktop"
    done

    asarRoot="$(mktemp -d)"
    asar extract "$out/lib/claude-desktop/resources/app.asar" "$asarRoot"
    vmChunk="$(grep -l -F '/usr/share/OVMF/OVMF_CODE_4M.fd' "$asarRoot"/.vite/build/*.js || true)"
    if [[ ! -f "$vmChunk" ]]; then
      echo "Could not identify Claude Desktop VM code chunk" >&2
      exit 1
    fi

    FIRMWARE_CODE_PATH="${firmwareCodePath}" \
    VIRTIOFSD_PATH="$out/lib/claude-desktop/resources/virtiofsd" \
    perl -0pi -e '
      s{([A-Za-z0-9_\$]+)=process\.arch==="arm64"\?\["/usr/share/AAVMF/AAVMF_CODE\.fd"\]:\["/usr/share/OVMF/OVMF_CODE_4M\.fd","/usr/share/OVMF/OVMF_CODE\.fd"\]}{$1=["$ENV{FIRMWARE_CODE_PATH}"]} or die "failed to patch firmware path\n";
      s{([A-Za-z0-9_\$]+)=\["/usr/libexec/virtiofsd","/usr/bin/virtiofsd"\]}{$1=["$ENV{VIRTIOFSD_PATH}"]} or die "failed to patch virtiofsd path\n";
      s{return ([A-Za-z0-9_\$]+)\.replace\("OVMF_CODE","OVMF_VARS"\)\.replace\("AAVMF_CODE","AAVMF_VARS"\)}{return $1.replace("OVMF_CODE","OVMF_VARS").replace("AAVMF_CODE","AAVMF_VARS").replace("edk2-aarch64-code.fd","edk2-arm-vars.fd")} or die "failed to patch firmware vars path\n";
    ' "$vmChunk"

    # The app narrows PATH for everything it spawns to a hardcoded allowlist
    # (/usr/bin ... /run/current-system/sw/bin). On NixOS that drops the
    # home-manager profile, so KDE's kde-open cannot find `firefox` and
    # "Continue with Google" shows "Could not find the program 'firefox'".
    # Add the per-user profile (resolved from $USER at runtime) to the allowlist.
    patchedPath=0
    for f in "$asarRoot"/.vite/build/*.js; do
      if grep -qF '"/run/current-system/sw/bin","/run/current-system/profile/bin"]' "$f"; then
        perl -0pi -e 's{"/run/current-system/profile/bin"\]}{"/run/current-system/profile/bin","/etc/profiles/per-user/"+(process.env.USER||process.env.LOGNAME||"nobody")+"/bin"]}g' "$f"
        patchedPath=$((patchedPath + 1))
      fi
    done
    if [[ "$patchedPath" -eq 0 ]]; then
      echo "Could not find Claude Desktop PATH allowlist to patch" >&2
      exit 1
    fi

    rm "$out/lib/claude-desktop/resources/app.asar"
    asar pack --unpack "*.node" "$asarRoot" "$out/lib/claude-desktop/resources/app.asar"

    runHook postInstall
  '';

  preFixup = ''
    gappsWrapperArgs+=(
      --prefix PATH : ${lib.makeBinPath runtimeBins}
      --set-default ELECTRON_OZONE_PLATFORM_HINT auto
    )
  '';

  postFixup = ''
    makeWrapper "$out/lib/claude-desktop/claude-desktop" "$out/bin/claude-desktop" \
      "''${gappsWrapperArgs[@]}"
  '';

  meta = {
    description = "Official Claude Desktop Linux beta";
    homepage = "https://claude.ai";
    changelog = "https://code.claude.com/docs/en/desktop-linux";
    license = lib.licenses.unfree;
    mainProgram = "claude-desktop";
    platforms = [ "x86_64-linux" ];
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    maintainers = [ ];
  };
})
