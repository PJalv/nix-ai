aiInputs: {
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.aiAgents;
  system = pkgs.stdenv.hostPlatform.system;
  llm = aiInputs.llm-agents.packages.${system};
  t3 = aiInputs.t3code-nightly.packages.${system};
  t3Desktop =
    if cfg.desktop.kwallet
    then import ../lib/mk-t3code-kwallet.nix {inherit pkgs; t3code = t3.t3code;}
    else t3.t3code;
in {
  options.aiAgents = {
    enable = lib.mkEnableOption "shared AI coding agents and T3 Code CLI";

    pi.package = lib.mkOption {
      type = lib.types.nullOr lib.types.package;
      default = null;
      description = ''
        Optional custom Pi package (for example, pi-copilot wrapped with
        nix-ai.lib.mkPiWrapper from a private flake overlay).
      '';
    };

    tools = {
      t3Server.enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Install T3 Code server CLI (`t3`).";
      };
      claudeCode.enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Install Claude Code (`claude`).";
      };
      codex.enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Install OpenAI Codex CLI (`codex`).";
      };
      antigravity.enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Install Antigravity CLI (`agy`).";
      };
      opencode.enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Install OpenCode (`opencode`).";
      };
      opencode2.enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Install OpenCode v2 (`opencode2`).";
      };
      maki.enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Install Maki coding agent (`maki`).";
      };
      pig.enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Install upstream PiG (`pig`), kept separate from custom `pi`.";
      };
      rtk.enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Install RTK (`rtk`).";
      };
      grokBot.enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Install grok-bot (`grok-bot`).";
      };
      mex.enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Install mex (`mex`).";
      };
      nodejs.enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Install Node.js runtime used by JS/TS agents and MCP servers.";
      };
    };

    desktop = {
      enable = lib.mkEnableOption "T3 Code desktop GUI application";
      kwallet = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Wrap `t3code` with `--password-store=kwallet6`.";
      };
    };
  };

  config = lib.mkIf cfg.enable {
    home.packages =
      lib.optional cfg.tools.t3Server.enable t3.server
      ++ lib.optional cfg.tools.claudeCode.enable llm.claude-code
      ++ lib.optional cfg.tools.codex.enable llm.codex
      ++ lib.optional cfg.tools.antigravity.enable llm.antigravity-cli
      ++ lib.optional cfg.tools.opencode.enable llm.opencode
      ++ lib.optional cfg.tools.opencode2.enable llm.opencode2
      ++ lib.optional cfg.tools.maki.enable llm.maki
      ++ lib.optional cfg.tools.pig.enable aiInputs.pig.packages.${system}.pig
      ++ lib.optional cfg.tools.rtk.enable llm.rtk
      ++ lib.optional cfg.tools.grokBot.enable llm.grok-bot
      ++ lib.optional cfg.tools.mex.enable aiInputs.mex.packages.${system}.default
      ++ lib.optional cfg.tools.nodejs.enable pkgs.nodejs
      ++ lib.optional (cfg.pi.package != null) cfg.pi.package
      ++ lib.optional cfg.desktop.enable t3Desktop;
  };
}
