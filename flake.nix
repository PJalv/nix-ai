{
  description = "Shared AI coding agents, T3 Code, and MCP tooling for NixOS and Home Manager";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    # Pinned nixpkgs used only for google-chrome in the server browser automation stack.
    nixpkgs-chrome.url = "github:NixOS/nixpkgs/31ecbaca1bdefa45dffc409f0250bd8039ea0010";

    # Keep fast-moving agent flakes on their own locked nixpkgs for binary cache hits.
    t3code-nightly.url = "github:PJalv/t3code-nightly-flake";
    llm-agents.url = "github:numtide/llm-agents.nix";
    pig.url = "github:MichaelKinsy/PiG";

    mex = {
      url = "github:PJalv/mex";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    mcp-servers-nix = {
      url = "github:natsukium/mcp-servers-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    ketch = {
      url = "github:PJalv/ketch/nix-flake";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = {
    self,
    nixpkgs,
    t3code-nightly,
    llm-agents,
    pig,
    mex,
    mcp-servers-nix,
    ketch,
    ...
  } @ inputs: let
    supportedSystems = ["x86_64-linux" "aarch64-linux"];
    forAllSystems = f:
      nixpkgs.lib.genAttrs supportedSystems (system:
        f {
          inherit system;
          pkgs = import nixpkgs {
            inherit system;
            config.allowUnfree = true;
          };
        });
  in {
    lib = {
      # Wrap a custom Pi derivation (e.g. pi-copilot from a private flake) with an
      # isolated PI_PACKAGE_DIR so it never inherits a parent Pi runtime path.
      mkPiWrapper = {
        pkgs,
        pi,
      }:
        pkgs.callPackage ./lib/mk-pi-wrapper.nix {inherit pi;};

      mkT3CodeKWallet = {
        pkgs,
        t3code,
      }:
        import ./lib/mk-t3code-kwallet.nix {inherit pkgs t3code;};
    };

    packages = forAllSystems ({
      system,
      pkgs,
    }: let
      llm = llm-agents.packages.${system};
      t3 = t3code-nightly.packages.${system};
      t3code-kwallet = import ./lib/mk-t3code-kwallet.nix {
        inherit pkgs;
        t3code = t3.t3code;
      };
      cliPackages = [
        t3.server
        llm.claude-code
        llm.codex
        llm.antigravity-cli
        llm.opencode
        llm.opencode2
        llm.maki
        pig.packages.${system}.pig
        llm.rtk
        llm.grok-bot
        mex.packages.${system}.default
      ];
    in {
      default = pkgs.symlinkJoin {
        name = "nix-ai-cli-bundle";
        paths = cliPackages;
      };
      t3-server = t3.server;
      t3code = t3.t3code;
      inherit t3code-kwallet;
      claude-code = llm.claude-code;
      codex = llm.codex;
      antigravity-cli = llm.antigravity-cli;
      opencode = llm.opencode;
      opencode2 = llm.opencode2;
      maki = llm.maki;
      pig = pig.packages.${system}.pig;
      rtk = llm.rtk;
      grok-bot = llm.grok-bot;
      mex = mex.packages.${system}.default;
      playwright-mcp = mcp-servers-nix.packages.${system}.playwright-mcp;
      ketch = ketch.packages.${system}.default;
      voxtype = llm.voxtype;
    });

    homeManagerModules = {
      default = import ./modules/home-manager.nix inputs;
      ai-agents = import ./modules/home-manager.nix inputs;
    };

    nixosModules = {
      default = import ./modules/nixos.nix inputs;
      ai-agents = import ./modules/nixos.nix inputs;
    };
  };
}
