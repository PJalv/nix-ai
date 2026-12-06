aiInputs: {
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.services.aiAgents;
  system = pkgs.stdenv.hostPlatform.system;

  t3Cfg = cfg.t3codeServer;
  baCfg = cfg.browserAutomation;
  wrCfg = cfg.weekendReload;

  t3ServerPkg =
    if t3Cfg.package != null
    then t3Cfg.package
    else aiInputs.t3code-nightly.packages.${system}.server;

  chromePkgs = import aiInputs.nixpkgs-chrome {
    inherit system;
    config.allowUnfree = true;
  };
  browserPkg = chromePkgs.google-chrome;

  aiClosure = lib.genericClosure {
    startSet = lib.mapAttrsToList (_name: input: {
      key = input.outPath;
      inherit input;
    }) (removeAttrs aiInputs ["self"]);
    operator = {input, ...}:
      lib.mapAttrsToList (_name: i: {
        key = i.outPath;
        input = i;
      }) (input.inputs or {});
  };
in {
  options.services.aiAgents = {
    systemTools.enable = lib.mkEnableOption "system-level AI tools (playwright-mcp, ketch)";

    gcRoots.enable = lib.mkEnableOption "GC roots for nix-ai transitive flake inputs";

    t3codeServer = {
      enable = lib.mkEnableOption "headless T3 Code systemd server";
      user = lib.mkOption {
        type = lib.types.str;
        default = "pjalv";
      };
      homeDir = lib.mkOption {
        type = lib.types.str;
        default = "/home/${t3Cfg.user}";
      };
      host = lib.mkOption {
        type = lib.types.str;
        default = "0.0.0.0";
      };
      port = lib.mkOption {
        type = lib.types.port;
        default = 3773;
      };
      mode = lib.mkOption {
        type = lib.types.str;
        default = "web";
      };
      package = lib.mkOption {
        type = lib.types.nullOr lib.types.package;
        default = null;
        description = "Override the T3 Code server package (defaults to nix-ai's t3code-nightly server).";
      };
    };

    browserAutomation = {
      enable = lib.mkEnableOption "headless Xvfb + openbox + headed Chrome + CDP + noVNC stack";
      user = lib.mkOption {
        type = lib.types.str;
        default = "pjalv";
      };
      homeDir = lib.mkOption {
        type = lib.types.str;
        default = "/home/${baCfg.user}";
      };
      bindAddress = lib.mkOption {
        type = lib.types.str;
        default = "127.0.0.1";
        description = "Address on which noVNC and CDP forwarder listen (e.g. WireGuard IP).";
      };
      cdpAllowedSource = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = "Optional CIDR allowed to connect to the socat CDP forwarder (e.g. 10.9.0.1/32).";
      };
      cdpPort = lib.mkOption {
        type = lib.types.port;
        default = 9333;
      };
      novncPort = lib.mkOption {
        type = lib.types.port;
        default = 6080;
      };
      wgInterface = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = "Optional WireGuard interface name to open CDP/noVNC ports on and order against.";
      };
      chromeExtensions = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [
          "mfnicocicmmlkpjnaffgihfjhdgjkdjg;https://clients2.google.com/service/update2/crx"
          "ghmbeldphafepmbegfdlkpapadhbakde;https://clients2.google.com/service/update2/crx"
          "pgojnojmmhpofjgdmaebadhbocahppod;https://clients2.google.com/service/update2/crx"
        ];
      };
    };

    weekendReload = {
      enable = lib.mkEnableOption "automated weekend nix-ai update and NixOS reload";
      flakeDir = lib.mkOption {
        type = lib.types.str;
        default = "/etc/nixos";
      };
      hostTarget = lib.mkOption {
        type = lib.types.str;
        default = "pjalv-server";
      };
      user = lib.mkOption {
        type = lib.types.str;
        default = "pjalv";
      };
      nixAiRepoUrl = lib.mkOption {
        type = lib.types.str;
        default = "git@github.com:PJalv/nix-ai.git";
      };
      nixAiBranch = lib.mkOption {
        type = lib.types.str;
        default = "main";
      };
      privateOverride = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = "Optional --override-input private <url> passed to nixos-rebuild.";
      };
      updateInputs = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [];
        description = "Specific nix-ai flake inputs to update; empty updates all nix-ai inputs.";
      };
      pushVerifiedLock = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Commit and push the updated nix-ai flake.lock after t3code.service passes healthcheck.";
      };
      sshKeyPath = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = "Optional SSH private key path used by root for git/nix SSH fetches and pushes.";
      };
      calendar = lib.mkOption {
        type = lib.types.str;
        default = "Sat,Sun *-*-* 07:00:00 America/Los_Angeles";
      };
    };
  };

  config = lib.mkMerge [
    (lib.mkIf cfg.systemTools.enable {
      environment.systemPackages = [
        aiInputs.mcp-servers-nix.packages.${system}.playwright-mcp
        aiInputs.ketch.packages.${system}.default
      ];
    })

    (lib.mkIf cfg.gcRoots.enable {
      system.extraDependencies = map (x: x.input.outPath) aiClosure;
    })

    (lib.mkIf t3Cfg.enable {
      systemd.services.t3code = {
        description = "T3 Code server";
        after = ["network-online.target"];
        wantedBy = ["multi-user.target"];
        environment = {
          HOME = t3Cfg.homeDir;
          PATH = lib.mkForce "/etc/profiles/per-user/${t3Cfg.user}/bin:/run/current-system/sw/bin:/usr/bin:/bin";
        };
        serviceConfig = {
          User = t3Cfg.user;
          WorkingDirectory = t3Cfg.homeDir;
          ExecStart = "${t3ServerPkg}/bin/t3 serve --host ${t3Cfg.host} --port ${toString t3Cfg.port} --mode ${t3Cfg.mode}";
          Restart = "on-failure";
          RestartSec = 5;
        };
      };
    })

    (lib.mkIf baCfg.enable (let
      vncPasswordFile = "${baCfg.homeDir}/.vnc/passwd";
      mkUserService = description: after: execStart: {
        inherit description after;
        requires = ["xvfb.service"];
        unitConfig.StartLimitIntervalSec = 0;
        environment = {DISPLAY = ":99";};
        serviceConfig = {
          ExecStart = execStart;
          Restart = "on-failure";
          RestartSec = 3;
        };
        wantedBy = ["default.target"];
      };
      rangeOpt =
        if baCfg.cdpAllowedSource != null
        then ",range=${baCfg.cdpAllowedSource}"
        else "";
      wgAfter = lib.optional (baCfg.wgInterface != null) "wg-quick-${baCfg.wgInterface}.service";
    in {
      programs.chromium = {
        enable = true;
        extensions = baCfg.chromeExtensions;
      };

      environment.systemPackages = with pkgs; [
        browserPkg
        xorg.xvfb
        x11vnc
        openbox
        imagemagick
        xdotool
        novnc
        python3Packages.websockify
        aiInputs.mcp-servers-nix.packages.${system}.playwright-mcp
        noto-fonts
        noto-fonts-color-emoji
        liberation_ttf
      ];

      networking.firewall.interfaces = lib.mkIf (baCfg.wgInterface != null) {
        ${baCfg.wgInterface}.allowedTCPPorts = [baCfg.cdpPort baCfg.novncPort];
      };

      systemd.user.services = {
        cdp-wg-forward = {
          description = "Forward CDP ${baCfg.bindAddress}:${toString baCfg.cdpPort} to Chrome on 127.0.0.1:${toString baCfg.cdpPort}";
          after = ["network-online.target" "grokbot-chrome.service"] ++ wgAfter;
          serviceConfig = {
            ExecStart = "${pkgs.socat}/bin/socat TCP-LISTEN:${toString baCfg.cdpPort},bind=${baCfg.bindAddress}${rangeOpt},reuseaddr,fork TCP:127.0.0.1:${toString baCfg.cdpPort}";
            Restart = "always";
            RestartSec = 3;
          };
          wantedBy = ["default.target"];
        };

        xvfb = mkUserService "X virtual framebuffer :99" []
          "${pkgs.xorg.xvfb}/bin/Xvfb :99 -screen 0 1920x1080x24 -nolisten tcp";

        openbox = mkUserService "Openbox window manager on :99" ["xvfb.service"]
          "${pkgs.openbox}/bin/openbox";

        grokbot-chrome = mkUserService "Grokbot headed Chrome on :99" ["xvfb.service" "openbox.service"]
          "${browserPkg}/bin/google-chrome-stable --user-data-dir=${baCfg.homeDir}/.grokbot-browser --remote-debugging-port=${toString baCfg.cdpPort} --remote-debugging-address=127.0.0.1 --no-first-run --no-default-browser-check --window-size=1920,1080";

        novnc = mkUserService "noVNC WebSocket proxy" (["network-online.target"] ++ wgAfter)
          "${pkgs.python3Packages.websockify}/bin/websockify --web ${pkgs.novnc}/share/webapps/novnc ${baCfg.bindAddress}:${toString baCfg.novncPort} 127.0.0.1:5900";

        x11vnc = mkUserService "Localhost-only VNC for :99" ["xvfb.service"]
          "${pkgs.writeShellScript "x11vnc-start" ''
            set -eu
            install -d -m 700 ${baCfg.homeDir}/.vnc
            if [ ! -s ${vncPasswordFile} ]; then
              ${pkgs.x11vnc}/bin/x11vnc -storepasswd "$(< /dev/urandom tr -dc 'A-Za-z0-9' | head -c 32)" ${vncPasswordFile}
              chmod 600 ${vncPasswordFile}
            fi
            exec ${pkgs.x11vnc}/bin/x11vnc -display :99 -localhost -forever -shared -rfbport 5900 -rfbauth ${vncPasswordFile}
          ''}";
      };
    }))

    (lib.mkIf wrCfg.enable (let
      sshCmd =
        if wrCfg.sshKeyPath != null
        then "ssh -i ${wrCfg.sshKeyPath} -o IdentitiesOnly=yes -o BatchMode=yes -o StrictHostKeyChecking=accept-new"
        else "ssh -o BatchMode=yes -o StrictHostKeyChecking=accept-new";
      updateArgs =
        if wrCfg.updateInputs == []
        then ""
        else lib.escapeShellArgs wrCfg.updateInputs;
      privateArgs =
        if wrCfg.privateOverride != null
        then "--override-input private ${lib.escapeShellArg wrCfg.privateOverride}"
        else "";
    in {
      systemd.services.nix-ai-weekend-reload = {
        description = "Update nix-ai in isolated state dir, switch NixOS, and push verified lock";
        after = ["network-online.target"];
        wants = ["network-online.target"];
        restartIfChanged = false;
        stopIfChanged = false;
        environment = {
          GIT_SSH_COMMAND = sshCmd;
          NIX_SSHOPTS =
            if wrCfg.sshKeyPath != null
            then "-i ${wrCfg.sshKeyPath} -o IdentitiesOnly=yes -o BatchMode=yes -o StrictHostKeyChecking=accept-new"
            else "-o BatchMode=yes -o StrictHostKeyChecking=accept-new";
          XDG_CACHE_HOME = "/var/cache/nix-ai-weekend-reload";
        };
        path = with pkgs; [
          nix
          git
          openssh
          sqlite
          findutils
          gawk
          util-linux
          nixos-rebuild
          coreutils
          diffutils
          jq
          systemd
          gnused
        ];
        serviceConfig = {
          Type = "oneshot";
          User = "root";
          StateDirectory = "nix-ai-reload";
          CacheDirectory = "nix-ai-weekend-reload";
        };
        script = ''
          set -euo pipefail

          repo="/var/lib/nix-ai-reload/repo"
          git config --global --add safe.directory ${lib.escapeShellArg wrCfg.flakeDir}
          git config --global --add safe.directory "$repo"

          retry_git() {
            local attempt
            for attempt in 1 2 3 4 5; do
              if "$@"; then
                return 0
              fi
              echo "git command failed (attempt $attempt/5); retrying in 15s..." >&2
              sleep 15
            done
            return 1
          }

          if [ ! -d "$repo/.git" ]; then
            rm -rf "$repo"
            retry_git git clone --branch ${lib.escapeShellArg wrCfg.nixAiBranch} ${lib.escapeShellArg wrCfg.nixAiRepoUrl} "$repo"
          else
            retry_git git -C "$repo" fetch origin ${lib.escapeShellArg wrCfg.nixAiBranch}
            git -C "$repo" checkout ${lib.escapeShellArg wrCfg.nixAiBranch}
            git -C "$repo" reset --hard "origin/${wrCfg.nixAiBranch}"
            git -C "$repo" clean -fd
          fi

          cd "$repo"
          old_lock="/var/lib/nix-ai-reload/prev-flake.lock"
          cp -f flake.lock "$old_lock"
          old_hash=$(sha256sum flake.lock | awk '{print $1}')
          nix flake update ${updateArgs}
          new_hash=$(sha256sum flake.lock | awk '{print $1}')

          # Also check if origin already moved ahead of our last applied lock.
          applied_file="/var/lib/nix-ai-reload/last-applied-lock.sha256"
          last_applied=$(cat "$applied_file" 2>/dev/null || true)

          if [ "$old_hash" = "$new_hash" ] && [ "$new_hash" = "$last_applied" ]; then
            echo "nix-ai already up to date ($new_hash)"
            exit 0
          fi

          echo "Applying nix-ai update (lock sha256: $new_hash)"

          # Best-effort read-only backup of live T3 Code SQLite DB; never blocks reload.
          (
            db=/home/${wrCfg.user}/.t3/userdata/statev2.sqlite
            dir=/home/${wrCfg.user}/.t3/backups
            if [ ! -f "$db" ]; then exit 0; fi
            mkdir -p "$dir"
            chown ${wrCfg.user}: "$dir"
            size=$(stat -c %s "$db")
            avail=$(df --output=avail -B1 "$dir" | tail -1)
            if [ "$avail" -lt $((size * 2)) ]; then
              echo "warning: not enough free space for DB backup; skipping" >&2
              exit 0
            fi
            out="$dir/statev2-pre-reload-$(date +%Y%m%d-%H%M%S).sqlite"
            if sqlite3 "file:$db?mode=ro" ".backup $out"; then
              chown ${wrCfg.user}: "$out"
              ls -1t "$dir"/statev2-pre-reload-*.sqlite | tail -n +4 | xargs -r rm --
            else
              echo "warning: DB backup failed; continuing" >&2
              rm -f -- "$out"
            fi
          ) || echo "warning: DB backup step errored; continuing" >&2

          prev_system=$(readlink -f /run/current-system)

          if ! nixos-rebuild switch \
            --flake ${lib.escapeShellArg "${wrCfg.flakeDir}#${wrCfg.hostTarget}"} \
            --override-input nix-ai "path:$repo" \
            ${privateArgs} \
            --refresh \
            --no-write-lock-file; then
            echo "nixos-rebuild switch failed" >&2
            exit 1
          fi

          # Verify t3code.service health; roll back to previous generation on failure.
          healthy=0
          for _attempt in $(seq 1 60); do
            if systemctl is-active --quiet t3code.service; then
              healthy=1
              break
            fi
            sleep 2
          done

          if [ "$healthy" -ne 1 ]; then
            echo "t3code.service failed healthcheck; rolling back to $prev_system" >&2
            "$prev_system/bin/switch-to-configuration" switch || true
            exit 1
          fi

          executable=$(systemctl show t3code.service -p ExecStart --value | sed -n 's/.*path=\([^ ;]*\).*/\1/p')
          if [ -n "$executable" ]; then
            "$executable" --version || true
          fi

          new_system=$(readlink -f /run/current-system)
          printf '%s\n' "$new_hash" > "$applied_file"

          # Write a readable summary for downstream digest tasks (e.g. T3 scheduled task).
          closure_diff=$(nix store diff-closures "$prev_system" "$new_system" 2>/dev/null || true)
          jq -n \
            --arg timestamp "$(date -Iseconds)" \
            --arg oldHash "$old_hash" \
            --arg newHash "$new_hash" \
            --arg prevSystem "$prev_system" \
            --arg newSystem "$new_system" \
            --arg closureDiff "$closure_diff" \
            --slurpfile before "$old_lock" \
            --slurpfile after "$repo/flake.lock" '
            def inputMap($g):
              ($g.nodes[$g.root].inputs // {}) | to_entries | map({
                key: .key,
                value: ($g.nodes[.value].locked.rev // null)
              }) | from_entries;
            (inputMap($before[0])) as $b |
            (inputMap($after[0])) as $a |
            {
              timestamp: $timestamp,
              oldHash: $oldHash,
              newHash: $newHash,
              prevSystem: $prevSystem,
              newSystem: $newSystem,
              changedInputs: (
                ($a | keys) | map(select($b[.] != $a[.])) | map({
                  key: .,
                  value: { old: ($b[.] // null), new: $a[.] }
                }) | from_entries
              ),
              closureDiff: $closureDiff
            }
          ' > /var/lib/nix-ai-reload/last-update.json.tmp
          chmod 644 /var/lib/nix-ai-reload/last-update.json.tmp
          mv -f /var/lib/nix-ai-reload/last-update.json.tmp /var/lib/nix-ai-reload/last-update.json

          ${lib.optionalString wrCfg.pushVerifiedLock ''
            if [ "$old_hash" != "$new_hash" ]; then
              git -C "$repo" config user.name "pjalv-server reload"
              git -C "$repo" config user.email "pjalv-server@local"
              git -C "$repo" add flake.lock
              if ! git -C "$repo" diff --cached --quiet; then
                git -C "$repo" commit -m "chore: weekend nix-ai lock update ($(date +%Y-%m-%d))"
                retry_git git -C "$repo" push origin ${lib.escapeShellArg wrCfg.nixAiBranch}
                echo "Pushed verified nix-ai flake.lock to origin/${wrCfg.nixAiBranch}"
              fi
            fi
          ''}

          echo "nix-ai weekend reload succeeded ($new_hash)"
        '';
      };

      systemd.timers.nix-ai-weekend-reload = {
        description = "Weekend nix-ai reload and verified lock push";
        wantedBy = ["timers.target"];
        timerConfig = {
          OnCalendar = wrCfg.calendar;
          Persistent = true;
        };
      };
    }))
  ];
}
