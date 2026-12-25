# NetBird client: native NixOS daemon (unlike chakra/caddy which run the
# docker container). Joins the mesh so the NetBird reverse proxy can target
# this VM as a peer for the public matrix.marceloborges.dev service.
#
# Enrolled once with a setup key (2026-11-01, as the "fluxer" peer); the
# identity lives in /var/lib/netbird-matrix, so no key is kept on disk. The
# client was called "fluxer" until 2026-11-22 (the VM's old name); the state
# dir was moved across so the same peer identity (100.106.183.177) survives.
# Renaming the key again means moving the state dir with it, otherwise the
# daemon starts without a key and the peer disappears from the mesh.
# To re-enroll from scratch, temporarily re-add
# `login.enable = true; login.setupKeyFile = <path>;` with a fresh key.
{
  ...
}:
{
  services.netbird.clients.matrix = {
    port = 51820;
    environment = {
      NB_MANAGEMENT_URL = "https://netbird.marceloborges.dev";
      NB_HOSTNAME = "matrix";
      # Post-quantum (Rosenpass, permissive para nao partir a ligacao ao
      # netbird-proxy se ele migrar para ML-KEM). O daemon do nixpkgs ainda
      # vem abaixo do 0.85, sem ML-KEM; quando o pacote chegar la, trocar
      # estas duas linhas por NB_ENABLE_PQ_MLKEM=true e comecar a migracao
      # oficial (permissive em tudo -> ML-KEM -> desligar Rosenpass).
      NB_ENABLE_ROSENPASS = "true";
      NB_ROSENPASS_PERMISSIVE = "true";
    };
  };

  # nixpkgs quirk: the login unit is emitted even with login.enable unset
  # (and is broken without a setup key file). The daemon connects from its
  # persisted identity, so the login unit is not needed at all.
  systemd.services."netbird-matrix-login".enable = false;
}
