{ config, ... }: {
  # Homebrew binaries (remindctl, imsg, gh...) must be on the system PATH so
  # non-interactive shells (launchd-spawned Hermes sessions, scripts) find them.
  # hermes/hermes-env is Hermes' own declarative nix env (flake there,
  # `nix build` updates the result symlink; no system rebuild needed for it).
  environment.systemPath = [
    "${config.homebrew.prefix}/bin"
    "/Users/jmmb/hermes/hermes-env/result/bin"
  ];

  homebrew = {
    enable = true; # Homebrew needs to be installed on its own!
    onActivation = {
      autoUpdate = true;
      upgrade = true;
      cleanup = "uninstall";
    };
    taps = [
      "steipete/tap"
    ];
    brews = [
      "imagemagick"
      "gh"
      "openssl@3" # hindsight-embed's postgres (libpq) links against homebrew's libssl.3.dylib
      "steipete/tap/imsg"
      "steipete/tap/remindctl"
    ];
    casks = [
      # dependency of veracrypt (kernel extension); declared so
      # onActivation.cleanup = "uninstall" does not try to remove it
      "macfuse"
      "veracrypt"
      "keycastr"
      "obs"
      "raycast"
      # remote desktop; declared here because a manually installed copy was
      # uninstalled by onActivation.cleanup = "uninstall" (brew bundle prunes
      # casks missing from this list)
      "rustdesk"

      "font-sketchybar-app-font"
      "font-sauce-code-pro-nerd-font"
      "sf-symbols"

      # "discord"
      "element"
      "whatsapp"
      "messenger"
      "telegram"
      "spotify"

      "shottr"
      "orbstack"
      "joplin"
      "chatgpt"

      "google-chrome"

      # browser dedicado ao Hermes (CDP :9222); o cask chromium está desativado
      # no Homebrew (Gatekeeper) e o nixpkgs#chromium não existe em darwin
      "brave-browser"

      "ghostty"

      "inkscape"

      "vlc"

      "transmission"
      "sabnzbd" # usenet downloader for manual grabs; see hosts/mac-mini/sabnzbd.nix
    ];
  };
}
