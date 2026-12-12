_:

{
  programs.bash = {
    enable = true;
    shellAliases = {
      adb-reset = "adb kill-server && adb start-server";
      code = "codium";
      c = "claude";
      ls = "eza";
      top = "btop";
      zzz = "systemctl suspend";
      nhs = "_nh_rebuild_commit switch";
      nhb = "_nh_rebuild_commit boot";
      needsrestart = "_check_needs_restart";
    };
    sessionVariables = {
      # Non-secret environment variables
      NODE_ENV = "development";
      DEVICE_IP = "192.168.0.249";
      PHONE_ID = "RFCWC0Q2F6R";
      HUSKY = "0";

      # Allow unfree packages in nix-shell and other imperative nix commands
      NIXPKGS_ALLOW_UNFREE = "1";

      # Electron apps use Wayland
      ELECTRON_OZONE_PLATFORM_HINT = "wayland";

      # Android SDK paths
      ANDROID_HOME = "$HOME/Android/Sdk";
    };
    initExtra = ''
      # Custom prompt: dir(branch)$ for repos, dir$ otherwise
      export PS1='\[\033[01;34m\]\W\[\033[01;33m\]$(git rev-parse --abbrev-ref HEAD 2>/dev/null | sed "s/.*/(&)/")\[\033[00m\]\$ '

      # Source alias file if it exists
      test -s ~/.alias && . ~/.alias || true

      # Java home for Gradle
      export JAVA_HOME=$(dirname $(dirname $(readlink -f $(which java))))

      # Local user bin (native Claude Code installation, etc.)
      export PATH=$HOME/.local/bin:$PATH

      # Android SDK path additions
      export PATH=$PATH:$ANDROID_HOME/emulator
      export PATH=$PATH:$ANDROID_HOME/platform-tools

      # Load secrets from sops
      if [ -f ~/.config/secrets.env ]; then
        set -a
        source ~/.config/secrets.env
        set +a
      fi

      # Check whether the running system is out of sync with the active generation
      _check_needs_restart() {
        local diff_output
        if diff_output=$(nvd diff /run/booted-system /run/current-system 2>/dev/null); then
          # nvd's output is a fixed-width table; package name is always column 3
          if echo "$diff_output" | awk '{print $3}' | grep -qE '^(linux|linux-firmware|initrd-linux|systemd|systemd-minimal|systemd-minimal-libs)$'; then
            echo "Reboot recommended (kernel or systemd changed)"
          else
            echo "Reboot not needed"
          fi
        else
          echo "Warning: could not determine reboot status (nvd diff failed)"
        fi
      }

      # NH rebuild with auto-commit function
      _nh_rebuild_commit() {
        local mode=$1
        local current_dir=$(pwd)

        cd /home/joemitz/nixos-config

        # Auto-fix Nix code issues
        echo "Running deadnix to remove unused code..."
        deadnix -e .
        echo "Running statix to fix style issues..."
        statix fix .

        # Pick up the latest Claude Desktop release (only this input; a failed
        # fetch just keeps the currently locked version)
        echo "Refreshing Claude Desktop version..."
        nix flake update claude-desktop-packages || echo "warning: could not refresh claude-desktop-packages, using locked version"

        nh os $mode /home/joemitz/nixos-config
        local exit_code=$?

        if [ $exit_code -eq 0 ]; then
          if ! git diff --quiet || ! git diff --cached --quiet; then
            echo "Generating commit message and CLAUDE.md updates..." && \
            env -u ANTHROPIC_API_KEY claude -p "Check git diff and them complete both of these 2 tasks: 1) Edit /home/joemitz/nixos-config/CLAUDE.md with any important changes 2) Write a 5-10 word lowercase commit description to /home/joemitz/nixos-config/nhs-commit-msg.txt (e.g. 'enable nix-ld for android tools')" --model haiku --allowedTools "Edit" "Write" "Read" "Bash(git diff:*)" && \
            local commit_msg=$(cat /home/joemitz/nixos-config/nhs-commit-msg.txt) && \
            local generation=$(nixos-rebuild list-generations | grep True | awk '{print $1}') && \
            rm /home/joemitz/nixos-config/nhs-commit-msg.txt && \
            git add -A && \
            git commit -m "Gen $generation: $commit_msg" && \
            echo "Changes committed. Pushing to remote..." && \
            git push && \
            echo "Successfully pushed to remote!" || \
            echo "Warning: Commit succeeded but push failed. Run 'git push' manually."
          else
            echo "No configuration changes to commit"
          fi

          if [ "$mode" = "switch" ]; then
            _check_needs_restart
          fi
        fi

        cd "$current_dir"
      }

      # Auto-attach to main tmux session
      if command -v tmux &> /dev/null && [ -n "$PS1" ] && [[ ! "$TERM" =~ screen ]] && [[ ! "$TERM" =~ tmux ]] && [ -z "$TMUX" ]; then
        # Try to attach to main session, create if doesn't exist
        tmux attach-session -t main || tmux new-session -s main
      fi
    '';
  };
}
