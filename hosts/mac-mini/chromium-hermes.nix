# Browser dedicado ao Hermes: Chromium com CDP sempre disponível (:9222).
#
# Porqué um browser separado em vez do Chrome do utilizador:
#   - O Chrome 136+ bloqueia --remote-debugging-port no PERFIL POR OMISSÃO
#     (regra do Google anti-roubo de cookies, válida em qualquer instalação),
#     por isso o CDP exige sempre um --user-data-dir próprio.
#   - Perfil dedicado = acesso limitado ao que a tarefa precisa: as sessões
#     que o Marcelo faz neste browser (ex.: Google para Takeout) ficam cá
#     dentro e o raio de blast não inclui as outras sessões dele.
#   - O ícone azul do Chromium distingue à vista o browser do Hermes do
#     Chrome pessoal.
#
# O Chromium vem do brew cask (nixpkgs#chromium não existe em darwin; ver
# nix-darwin/homebrew.nix). O perfil vive em ~/.chrome-hermes (não gerido
# pelo nix: cookies e estado). Porta 9222 ocupa-a uma só instância; não
# arrancar outra com o mesmo porto.
#
# launchd: RunAtLoad arranca com o login; KeepAlive=false para respeitar
# quem fecha a janela à mão. `open -g` para não roubar o foco.
{ homeDirectory, ... }:

let
  profileDir = "${homeDirectory}/.chrome-hermes";
in
{
  launchd.user.agents.chromium-hermes = {
    serviceConfig = {
      Label = "com.user.chromium-hermes";
      ProgramArguments = [
        "/usr/bin/open"
        "-g"
        "-a"
        "/Applications/Chromium.app"
        "--args"
        "--remote-debugging-port=9222"
        "--user-data-dir=${profileDir}"
        "--no-first-run"
        "--no-default-browser-check"
      ];
      RunAtLoad = true;
      KeepAlive = false;
    };
  };
}
