{
  pkgs,
  isServer,
  homeStateVersion,
  user,
  homeDirectory,
  ...
}:
let
  sharedEnv = import ../hosts/shared-env.nix { inherit pkgs; };
  inherit (pkgs.stdenv.hostPlatform) isDarwin;
in
{
  imports = [
    ./modules/default.nix
    (
      if isDarwin then
        import ./common-home-packages.nix { inherit pkgs isServer; }
      else
        import ./linux-home-packages.nix { inherit pkgs isServer; }
    )
  ]
  # Desktop theming (gtk/papirus/dconf) only on graphical Linux hosts.
  # dconf activation requires a D-Bus session: on headless servers it
  # fails with GDBus.ServiceUnknown and breaks home-manager activation
  # (seen on chakra/caddy 2026-10-04).
  ++ pkgs.lib.optionals (!isServer && !isDarwin) [ ./modules/theme.nix ];

  home = {
    username = user;
    inherit homeDirectory;
    stateVersion = homeStateVersion;
    sessionVariables = sharedEnv.userVariables;

    # Every host follows nixpkgs-unstable and home-manager's unstable
    # branch. Right after a release branch-off the two report different
    # versions for days or weeks (nixpkgs-unstable says 27.05 while
    # home-manager-unstable still says 26.11), and the release check
    # warns about a pair that is mismatched by construction. Re-enable
    # if nixpkgs is ever pinned to a release branch home-manager does
    # not follow.
    enableNixpkgsReleaseCheck = false;
  };
  programs.home-manager.enable = true;
}
