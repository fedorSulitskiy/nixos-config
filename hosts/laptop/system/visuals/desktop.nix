{
  config,
  lib,
  pkgs,
  ...
}: {
  options = {
    plasma.enable =
      lib.mkEnableOption "enables KDE plasma on this machine";
    niri.enable =
      lib.mkEnableOption "enables niri on this machine";
  };

  config = lib.mkMerge [
    (lib.mkIf config.plasma.enable {
      services.desktopManager.plasma6.enable = true;
      services.displayManager.sddm.enable = true;
    })
    (lib.mkIf config.niri.enable {
      programs.niri.enable = true;
      programs.xwayland.enable = true;

      # Boot into Ryoku's SDDM greeter, not Noctalia/greetd. Ryoku sets the
      # "ryoku" theme and Wayland compositor; keep both explicit so a future
      # module default cannot silently put Noctalia back.
      services.displayManager.sddm = {
        enable = lib.mkForce true;
        theme = lib.mkForce "ryoku";
        wayland.enable = lib.mkForce true;
      };
      services.greetd.enable = lib.mkForce false;
      services.displayManager.noctalia-greeter.enable = lib.mkForce false;

      # Lets SDDM show user avatars from AccountsService
      services.accounts-daemon.enable = true;
    })
  ];
}
