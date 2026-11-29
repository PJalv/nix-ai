# nix-ai

Shared Nix flake for T3 Code, AI coding agents (`claude-code`, `codex`, `antigravity-cli` / `agy`, `opencode`, `opencode2`, `maki`, `pig`, `rtk`, `grok-bot`, `mex`), and MCP / server automation modules across NixOS and Home Manager hosts.

## Outputs

- **`homeManagerModules.default`** (`aiAgents.*`):
  - `aiAgents.enable = true;` — installs the shared CLI agent stack (`t3`, `claude`, `codex`, `agy`, `opencode`, `opencode2`, `maki`, `pig`, `rtk`, `grok-bot`, `mex`, `nodejs`).
  - `aiAgents.tools.<name>.enable` — per-tool toggles (all default `true`).
  - `aiAgents.pi.package` — optional custom Pi package (e.g. `pi-copilot` wrapped via `nix-ai.lib.mkPiWrapper`).
  - `aiAgents.desktop.enable` / `aiAgents.desktop.kwallet` — installs the `t3code` desktop app (optionally wrapped with `--password-store=kwallet6`).
- **`nixosModules.default`** (`services.aiAgents.*`):
  - `services.aiAgents.systemTools.enable` — `playwright-mcp`, `ketch`.
  - `services.aiAgents.t3codeServer` — headless `t3code.service` systemd unit with PATH wired to the user's HM profile.
  - `services.aiAgents.browserAutomation` — headless Xvfb + openbox + headed Chrome + CDP + noVNC stack.
  - `services.aiAgents.gcRoots.enable` — pins transitive `nix-ai` input closures against Nix GC.
  - `services.aiAgents.weekendReload` — self-contained weekend systemd timer that updates `nix-ai` in `/var/lib/nix-ai-reload/repo`, switches NixOS with `--no-write-lock-file`, verifies `t3code.service` health (auto-rolling back on failure), and pushes the verified `flake.lock`.
- **`lib.mkPiWrapper`** / **`lib.mkT3CodeKWallet`** — reusable wrapper helpers.
- **`packages.<system>`** — direct package re-exports plus `default` CLI bundle.

## Updating

```bash
# Update all AI agents in one lock bump:
nix flake update
```

On consuming NixOS hosts:
```bash
nix flake update nix-ai
```
