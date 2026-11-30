{
  config,
  lib,
  pkgs,
  ...
}: {
  imports = [
    ./visuals/desktop.nix
    ./visuals/fonts.nix
    ./visuals/kvantum.nix
    ./visuals/graphics.nix

    ./networking/networking.nix
    ./networking/bluetooth.nix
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

  # Same Ryoku setup as the desktop. Ryoku's base runtime package list still
  # includes kitty, so alias it to Ghostty and keep all roles on Ghostty.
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
