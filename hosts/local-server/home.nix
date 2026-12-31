{
  username,
  homeDirectory,
  nvimLocalSrc,
  nvimGithubSrc,
}: {...}: {
  imports = [
    ../../homeModules/cli/nvim.nix
  ];

  # Always use the pinned GitHub source so server builds remain pure.
  nvim.localSrc = nvimLocalSrc;
  nvim.githubSrc = nvimGithubSrc;
  nvim.useLocal = false;

  home.username = username;
  home.homeDirectory = homeDirectory;
  home.stateVersion = "24.11";
}
