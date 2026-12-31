{
  inputs,
  lib,
  pkgs,
  ...
}: let
  sshPublicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIGlXkBuI7AK3z69GEZBPdEVVjIpflkCN1v1GlPkBMZtB fedor@nixos-laptop";
in {
  imports = [
    ./hardware-configuration.nix
    ./ente.nix
  ];

  networking.hostName = "nixos-local-server";
  networking.interfaces.enp7s0f1.useDHCP = true;

  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;

  fileSystems."/srv/ente-storage" = {
    device = "/dev/disk/by-uuid/b122a26b-ed18-465e-b8f6-d2a1bd15fedd";
    fsType = "ext4";
    options = ["defaults" "nosuid" "nodev" "noexec" "noatime" "nofail" "errors=remount-ro"];
  };

  time.timeZone = "Europe/London";

  services.logind.settings.Login = {
    HandleLidSwitch = "ignore";
    HandleLidSwitchExternalPower = "ignore";
    HandleLidSwitchDocked = "ignore";
  };
  systemd.sleep.settings.Sleep = {
    AllowSuspend = false;
    AllowHibernation = false;
    AllowHybridSleep = false;
    AllowSuspendThenHibernate = false;
  };

  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];
  nixpkgs.config.allowUnfree = true;

  users.users.fedor = {
    isNormalUser = true;
    extraGroups = ["wheel"];
    openssh.authorizedKeys.keys = [sshPublicKey];
  };
  users.users.root.openssh.authorizedKeys.keys = [sshPublicKey];

  services.openssh = {
    enable = true;
    ports = [22];
    openFirewall = true;
    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "prohibit-password";
    };
  };
  services.fail2ban.enable = true;

  services.caddy = {
    enable = true;
    package = pkgs.caddy.withPlugins {
      plugins = ["github.com/caddy-dns/cloudflare@v0.2.4"];
      hash = "sha256-i43rOra4tvTQJzl9Zw+yQTLYwt37XxJWzsU9YG9Jev8=";
    };
    globalConfig = ''
      acme_dns cloudflare {file./run/credentials/caddy.service/cloudflare_api_token}
      servers {
        protocols h1 h2
      }
    '';
    virtualHosts = {
      "ente.fedor.systems".extraConfig = ''
        reverse_proxy http://127.0.0.1:8080
      '';
      "s3.fedor.systems".extraConfig = ''
        reverse_proxy http://127.0.0.1:3200
      '';
      "photos.fedor.systems".extraConfig = ''
        reverse_proxy http://127.0.0.1:3000
      '';
    };
  };
  systemd.services.caddy.serviceConfig.LoadCredential =
    "cloudflare_api_token:/var/lib/ente/cloudflare_api_token";
  networking.firewall.allowedTCPPorts = [80 443];

  environment.systemPackages = [
    pkgs.git
    pkgs.gh
    pkgs.wget
    pkgs.ripgrep
    pkgs.lazygit
    pkgs.htop
    pkgs.rsync
    inputs.opencode-flake.packages.${pkgs.stdenv.hostPlatform.system}.opencode2-avx
  ];

  system.stateVersion = "24.11";
}
