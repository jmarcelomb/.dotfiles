-- Rex config, read by the Rex server on this Mac (~/.config/rex/init.lua).
-- Check with `rex config check ~/.config/rex/init.lua`, apply with `rex config reload`.
-- tmux stays installed on purpose: this file is only about Rex bringing agent
-- panes back after a server restart.

-- Hermes reports OSC 7577 with the launcher, the profile and the surface:
--   <launcher> -p NAME --tui|--cli [--safe-mode|--ignore-user-config] [--resume ID]
-- The first element must match the reported argv exactly (a bare name does not
-- match a path). Re-read it with:
--   rex block call -b "$REX_BLOCK" program_resume_records
--
-- This rule is validated by `rex config check`, but Rex 0.1.0-preview still
-- refuses the report with `program_differs`: the launcher is a /bin/sh script
-- that execs `python3 -I -c ...`, so the process is python and never matches
-- the hermes path. No rule can bridge that (the docs rule out wrapper reports
-- too). The pane therefore restores as a shell in the same directory; resume
-- with `hermes -p <profile> --resume <id>`. Keep the rule: if Rex learns to
-- follow a shell launcher to its exec'd interpreter, it starts working as is.
rex.set("resume.trust.hermes", {
  command = { "/Users/jmmb/hermes/hermes/hermes-agent/.hermes/bin/hermes" },
  flags = {
    ["-p"] = { "keep", values = 1 },
    ["--resume"] = { "keep", values = 1 },
    ["--tui"] = "keep",
    ["--cli"] = "keep",
    ["--safe-mode"] = "keep",
    ["--ignore-user-config"] = "keep",
  },
})

-- tmux copy-mode-vi S searched backward for the prompt glyph '❯'. Rex copy
-- mode is app state, not a Rex mode, so a bare S cannot be scoped to it and
-- would swallow every capital S in every pane. Prompt marks (OSC 133) make the
-- glyph unnecessary: this jumps to the previous prompt, the same place the
-- search landed. cmd+up does the same thing without a prefix; cmd+down goes
-- forward.
rex.bind("ctrl+b>shift+s", "client.prompt.previous")

-- tmux's prefix+v entered copy mode already at the last prompt, which is the
-- only way to get there in Rex: copy mode takes the keyboard, so client
-- shortcuts such as cmd+up do not fire inside it. Jump first, then enter.
rex.action{
  name = "prompt_copy",
  title = "Copy Mode at Previous Prompt",
  run = function(ctx, args)
    rex.client.queue("client.prompt.previous", {})
    rex.client.queue("pane.copy_mode.enter", {})
  end,
}
rex.bind("ctrl+b>v", "prompt_copy")
