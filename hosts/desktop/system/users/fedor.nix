{
  config,
  lib,
  pkgs,
  ...
}: {
  users.users.fedor = {
    isNormalUser = true;
    extraGroups = ["wheel"]; # Enable ‘sudo’ for the user.

    # Ryoku defaults new integrations to Fish; preserve the existing shell.
    shell = pkgs.bash;
  };
}
