# Dev.hermes.skew-restart: restarts the launchd gateway when the checkout has
# moved past the code it booted on, so the stale-module guard in hermes_cli
# (which fences /api/model/options and breaks the model picker on every
# client) clears without a hand-run `hermes gateway restart`.
#
# `hermes update` restarts the gateway for upstream updates, but local
# development commits onto the live checkout get no such step, and on
# 2026-12-13 two commits within one afternoon left the gateway stale twice
# while the iOS app's /model failed with unsupported_command. The watchdog
# script is the module's own (scripts/gateway-skew-watch.sh baked into the
# store); it gates on a clean tree, a settled commit, the checkout's own
# live-update probe (update_lock, never a process-name match), no rebuild
# running, no delegation transcript written recently, a quiet gateway log,
# and hard rate limits, and evaluates every 5 minutes.
#
# Temporary pre-rebuild plumbing: the agent bootstraps an identical plist
# pointing at the dotfiles copy, so protection is live before the next
# `sudo darwin-rebuild switch` regenerates this unit from the store path.
{ user, homeDirectory, ... }:

let
  skewWatch = "${./scripts/gateway-skew-watch.sh}";
in
{
  launchd.user.agents.hermes-skew-restart = {
    script = ''
      exec ${skewWatch}
    '';
    serviceConfig = {
      Label = "dev.hermes.skew-restart";
      RunAtLoad = true;
      StartInterval = 300;
      ProcessType = "Background";
      EnvironmentVariables = {
        PATH = "${homeDirectory}/hermes/hermes/hermes-agent/.hermes/bin:/run/current-system/sw/bin:/nix/var/nix/profiles/default/bin:/usr/bin:/bin:/usr/sbin:/sbin";
        HERMES_HOME = "${homeDirectory}/hermes/hermes";
      };
      StandardOutPath = "${homeDirectory}/.hermes/logs/skew-watch-launchd.out";
      StandardErrorPath = "${homeDirectory}/.hermes/logs/skew-watch-launchd.out";
    };
  };
}
