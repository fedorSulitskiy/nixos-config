{
  description = "Fedor's Systems Flake";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    zen-browser = {
      url = "github:youwen5/zen-browser-flake";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    noctalia = {
      url = "github:noctalia-dev/noctalia";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Ryoku pins its own package set; do not add nixpkgs.follows here.
    ryoku.url = "github:Ryoku-dev/Ryoku-on-NixOS/main";
    catppuccin.url = "github:catppuccin/nix/release-26.05";
    opencode-flake.url = "github:noblepayne/opencode-flake";
    flyline.url = "github:HalFrgrd/flyline";

    # GitHub source for neovim config (pure builds)
    neovim-config = {
      url = "github:fedorSulitskiy/neovim-config";
      flake = false;
    };
  };

  outputs = {
    self,
    nixpkgs,
    noctalia,
    ryoku,
    home-manager,
    zen-browser,
    catppuccin,
    neovim-config,
    opencode-flake,
    flyline,
  } @ inputs: let
    # Nvim config sources - both are always available
    nvimLocalSrc = /home/fedor/nixos-config/dotfiles/nvim;
    nvimGithubSrc = neovim-config;

    mkZen = pkgs: zen-browser.packages.${pkgs.stdenv.hostPlatform.system}.default;
  in {
    nixosConfigurations = {
      nixos-btw = nixpkgs.lib.nixosSystem {
        system = "x86_64-linux";
        specialArgs = {inherit inputs;};
        modules = [
          ./hosts/desktop/configuration.nix
          ./hosts/desktop/hardware-configuration.nix

          flyline.nixosModules.default
          noctalia.nixosModules.default
          ryoku.nixosModules.default

          ({pkgs, ...}: {
            environment.systemPackages = [
              (mkZen pkgs)
              opencode-flake.packages.${pkgs.stdenv.hostPlatform.system}.opencode2-avx
            ];
          })

          home-manager.nixosModules.home-manager
          {
            home-manager.useGlobalPkgs = true;
            home-manager.useUserPackages = true;
            home-manager.backupFileExtension = "backup";

            # Fedor user configuration
            home-manager.users.fedor = import ./hosts/desktop/home.nix {
              username = "fedor";
              homeDirectory = "/home/fedor";
              inherit nvimLocalSrc nvimGithubSrc inputs;
            };

            # Root user configuration
            home-manager.users.root = import ./hosts/desktop/home.nix {
              username = "root";
              homeDirectory = "/root";
              inherit nvimLocalSrc nvimGithubSrc inputs;
            };
          }
        ];
      };
      nixos-laptop = nixpkgs.lib.nixosSystem {
        system = "x86_64-linux";
        specialArgs = {inherit inputs;};
        modules = [
          ./hosts/laptop/configuration.nix
          ./hosts/laptop/hardware-configuration.nix

          catppuccin.nixosModules.catppuccin
          flyline.nixosModules.default
          ryoku.nixosModules.default

          ({pkgs, ...}: {
            environment.systemPackages = [
              (mkZen pkgs)
              opencode-flake.packages.${pkgs.stdenv.hostPlatform.system}.opencode2-avx
            ];
          })

          home-manager.nixosModules.home-manager
          {
            home-manager.useGlobalPkgs = true;
            home-manager.useUserPackages = true;
            home-manager.backupFileExtension = "backup";

            # Fedor user configuration
            home-manager.users.fedor = import ./hosts/laptop/home.nix {
              username = "fedor";
              homeDirectory = "/home/fedor";
              inherit nvimLocalSrc nvimGithubSrc;
              catppuccin = catppuccin.homeModules.catppuccin;
            };

            # Root user configuration
            home-manager.users.root = import ./hosts/laptop/home.nix {
              username = "root";
              homeDirectory = "/root";
              inherit nvimLocalSrc nvimGithubSrc;
              catppuccin = catppuccin.homeModules.catppuccin;
            };
          }
        ];
      };
      nixos-local-server = nixpkgs.lib.nixosSystem {
        system = "x86_64-linux";
        specialArgs = {inherit inputs;};
        modules = [
          ./hosts/local-server/configuration.nix
          ./hosts/local-server/hardware-configuration.nix

          home-manager.nixosModules.home-manager
          {
            home-manager.useGlobalPkgs = true;
            home-manager.useUserPackages = true;
            home-manager.backupFileExtension = "backup";

            # Fedor user configuration
            home-manager.users.fedor = import ./hosts/local-server/home.nix {
              username = "fedor";
              homeDirectory = "/home/fedor";
              inherit nvimLocalSrc nvimGithubSrc;
            };

            # Root user configuration
            home-manager.users.root = import ./hosts/local-server/home.nix {
              username = "root";
              homeDirectory = "/root";
              inherit nvimLocalSrc nvimGithubSrc;
            };
          }
        ];
      };
    };
  };
}
