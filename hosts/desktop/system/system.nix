{
  config,
  lib,
  pkgs,
  ...
}: {
  imports = [
    ./visuals/desktop.nix
    ./visuals/monitors.nix
    ./visuals/fonts.nix
    ./visuals/kvantum.nix
    ./visuals/graphics.nix

    ./networking/networking.nix
    ./networking/wireguard.nix

    ./locale/spell-checking.nix
    ./locale/language.nix
    ./locale/timezone.nix

    ./sound/sound.nix

    ./users/fedor.nix

    ./basics/boot.nix
    ./basics/clipboard.nix
    ./basics/xdg.nix
  ];

  soundOn.enable = true;
  niri.enable = true;
  dualMonitors.enable = true;

  # Ryoku's base runtime package list still includes kitty. Alias it to
  # Ghostty so the system closure carries no kitty binary; all Ryoku roles
  # are pointed at Ghostty in the live config.
  nixpkgs.overlays = [
    (final: prev: {
      kitty = final.ghostty;
    })
  ];

  environment.systemPackages = [ pkgs.ghostty ];

  programs.ryoku = {
    enable = true;
    defaultCompositor = "niri";
    updateFlake = "/home/fedor/nixos-config";

    # Keep optional applications owned by this configuration.
    optionalApps = [];
  };
}
