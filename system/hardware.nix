_:

{
  # GPU hardware acceleration
  hardware.graphics = {
    enable = true;
    enable32Bit = true;
  };

  # NVIDIA RTX 3070 (Ampere, supported by the open kernel modules)
  services.xserver.videoDrivers = [ "nvidia" ];
  hardware.nvidia = {
    open = true;
    modesetting.enable = true;
    # Saves VRAM to swap across suspend/resume
    powerManagement.enable = true;
  };

  # Enable Bluetooth (built-in and USB dongles)
  hardware.bluetooth = {
    enable = true;
    powerOnBoot = true;
  };

  # Enable firmware updates
  services.fwupd.enable = true;
}
