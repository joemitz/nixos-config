_:

{
  # Enable numlock in KDE Plasma (0=on, 1=off, 2=unchanged)
  home.file.".config/kcminputrc".text = ''
    [Keyboard]
    NumLock=0
  '';

  xdg.desktopEntries.guvcview = {
    name = "guvcview";
    # Opens the converted virtual camera (see facecam-bridge); the Facecam is not /dev/video0.
    # --capture=read because v4l2loopback allows only 2 mmap buffers and guvcview wants 3.
    exec = "guvcview --device=/dev/video10 --format=YUYV --resolution=1920x1080 --capture=read";
    icon = "guvcview";
    terminal = false;
    categories = [ "AudioVideo" "Video" ];
    comment = "GTK UVC Viewer";
  };

  xdg.desktopEntries.facecam-ctl = {
    name = "Facecam Controls";
    exec = "facecam-ctl";
    icon = "camera-web";
    terminal = false;
    categories = [ "AudioVideo" "Video" ];
    comment = "Brightness, contrast, zoom and more for the Elgato Facecam";
  };

  xdg.desktopEntries.tiny4linux = {
    name = "Tiny4Linux";
    exec = "tiny4linux-gui";
    icon = "camera-video";
    terminal = false;
    categories = [ "AudioVideo" "Video" ];
    comment = "Control OBSBOT Tiny2 camera";
  };

  xdg.desktopEntries.codium = {
    name = "VSCodium";
    exec = "codium --enable-features=WaylandWindowDecorations --ozone-platform-hint=auto %F";
    icon = "vscodium";
    terminal = false;
    categories = [ "Development" "IDE" "TextEditor" ];
    comment = "Code Editing. Redefined.";
    mimeType = [ "text/plain" "inode/directory" ];
  };
}
