# Vigia local da caixa Gmail, em segundo plano e sem LLM em repouso.
#
# O Gmail não tem websockets; push a sério só por users.watch + Cloud Pub/Sub,
# que exige um âmbito de Cloud que o token OAuth do Hermes não tem. Em vez
# disso este agente faz poll a users.history.list de 20 em 20 segundos, que
# devolve só o delta e custa 2 unidades por chamada (limite: 6.000 unidades por
# minuto por utilizador). Em baixo de meio minuto a deteção, que era o que
# faltava.
#
# Quando entra correio novo, o vigia escreve os ids numa fila em
# ~/.hermes/state/gmail/ e dispara `hermes cron run` para o job de triagem
# (b878ea83a6e4, "Gmail — triagem do correio novo"), que decide o que interessa
# e entrega no bot chat. A fila fica intacta até o job a confirmar, por isso uma
# triagem falhada não perde correio.
#
# O script vive em ~/hermes/hermes/scripts (repositório do Hermes) e é lido de
# lá, não de uma cópia no store: assim corrige-se sem rebuild. Só depende da
# biblioteca padrão de propósito, para o update do Hermes não desalinhar o
# interpretador.
#
# O lock em ~/.hermes/state/gmail/watch.lock impede duas instâncias, por isso
# uma cópia manual e este agente nunca disparam a triagem a dobrar.
{
  pkgs,
  homeDirectory,
  ...
}:
{
  launchd.user.agents.gmail-watch = {
    serviceConfig = {
      Label = "com.user.gmail-hermes-watch";
      ProgramArguments = [
        "${pkgs.python3}/bin/python3"
        "-u"
        "${homeDirectory}/hermes/hermes/scripts/gmail-hermes-watch.py"
      ];
      EnvironmentVariables = {
        GMAIL_WATCH_JOB = "b878ea83a6e4";
        GMAIL_WATCH_POLL = "20";
        GMAIL_WATCH_COOLDOWN = "120";
      };
      RunAtLoad = true;
      KeepAlive = true;
      ThrottleInterval = 30;
      ProcessType = "Background";
      StandardOutPath = "${homeDirectory}/.hermes/state/gmail/launchd.log";
      StandardErrorPath = "${homeDirectory}/.hermes/state/gmail/launchd.log";
    };
  };
}
