# Browser dedicado ao Hermes: Chrome com perfil próprio, CDP :9222.
#
# Porqué um browser separado em vez do Chrome do utilizador:
#   - O Chrome 136+ bloqueia --remote-debugging-port no PERFIL POR OMISSÃO
#     (regra do Google anti-roubo de cookies, válida em qualquer instalação),
#     por isso o CDP exige sempre um --user-data-dir próprio.
#   - Perfil dedicado = acesso limitado ao que a tarefa precisa: as sessões
#     que o Marcelo faz neste browser (ex.: Google para Takeout) ficam cá
#     dentro e o raio de blast não inclui as outras sessões dele.
#
# Usa o mesmo Google Chrome.app do sistema, mas com perfil à parte em
# ~/.chrome-hermes (não gerido pelo nix: cookies e estado) — o Chrome 136+
# recusa a flag com o user-data-dir por omissão. Distinguir das janelas
# pessoais: dar nome/cor ao perfil em chrome://settings/manageProfile.
# Porta 9222 ocupa-a uma só instância; não arrancar outra com o mesmo porto.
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
        # `-n` força uma instância nova: sem ele, com o Chrome pessoal já aberto,
        # o `open` limita-se a ativar essa instância, os `--args` são ignorados e
        # a porta 9222 nunca aparece. Aconteceu a 12/12/2026: o CDP ficou em baixo
        # a manhã toda com o Chrome do Marcelo a correr.
        "-n"
        "-a"
        "/Applications/Google Chrome.app"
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
