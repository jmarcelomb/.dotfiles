# Immich Machine Learning server as a launchd user agent.
# The Immich server (TrueNAS app) calls this ML at http://<mac-mini-ip>:3003
# (machineLearning.urls). Auto-login is enabled for this user, so RunAtLoad
# brings ML up with the machine; KeepAlive restarts it after crashes —
# no more manual start in a herdr pane after a reboot.
#
# Supersedes the hand-run ~/immich/machine-learning/start_immich_ml.sh
# (same semantics: 1 worker, CPU-only providers, warm-model idle policy).
# Code lives in the immich checkout; uv resolves its venv from there.
{ user, homeDirectory, ... }:

let
  # uv from the nix profile; stable across Homebrew churn
  uv = "/etc/profiles/per-user/${user}/bin/uv";
  immichML = "${homeDirectory}/Code/immich/machine-learning";
in
{
  launchd.user.agents.immich-ml = {
    script = ''
      export OBJC_DISABLE_INITIALIZE_FORK_SAFETY=YES
      export MACHINE_LEARNING_CACHE_FOLDER="${homeDirectory}/.immich-model-cache"
      mkdir -p "$MACHINE_LEARNING_CACHE_FOLDER"
      # ONE worker: parallel workers historically crashed MTLCompilerService
      export MACHINE_LEARNING_WORKERS=1
      export MACHINE_LEARNING_REQUEST_THREADS=8
      export MACHINE_LEARNING_MODEL_INTER_OP_THREADS=2
      export MACHINE_LEARNING_MODEL_INTRA_OP_THREADS=6
      # Hold models 30 min to avoid ~3 min cold loads between bursts; the
      # worker must outlive the TTL or it recycles first.
      export MACHINE_LEARNING_MODEL_TTL=1800
      export MACHINE_LEARNING_WORKER_TIMEOUT=2400
      # CLIP textual (query tower): 42s cold load. With the model-TTL idle
      # shutdown + KeepAlive respawn, without preload the FIRST smart search
      # after an idle period waits the full load. Preloading moves it to spawn.
      export MACHINE_LEARNING_PRELOAD__CLIP__TEXTUAL="ViT-SO400M-14-SigLIP2-378__webli"
      cd "${immichML}"
      # --extra cpu: CoreML is blocked by the det_10g crash/hang (see the
      # dated comment in constants.py); --exclude-newer-package openvino=
      # false exempts the openvino nightly from the user uv cooldown.
      exec ${uv} run --extra cpu --python 3.12 \
        --exclude-newer-package openvino=false python -m immich_ml
    '';
    serviceConfig = {
      Label = "com.user.immich-ml";
      RunAtLoad = true;
      KeepAlive = true; # restart on crash
      # Interactive-latency service (smart search), not batch: normal QoS.
      ProcessType = "Standard";
      StandardOutPath = "${homeDirectory}/Library/Logs/immich-ml.launchd.out.log";
      StandardErrorPath = "${homeDirectory}/Library/Logs/immich-ml.launchd.err.log";
    };
  };
}
