{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.myConfig.bashHook;
  bash = config.programs.bash;
  hookFile = ".config/home-manager/bash-hook.sh";
  marker = "home-manager bash hook";
  handoffVar = "HM_ZSH_HANDOFF";
in
{
  options.myConfig.bashHook = {
    enable = lib.mkEnableOption "bash hook for an OS-owned ~/.bashrc";
    execZsh = lib.mkEnableOption "interactive TTY handoff from ~/.bashrc to zsh";
  };

  config = lib.mkIf cfg.enable {
    # Leave ~/.bashrc unmanaged while letting modules populate bash.initExtra.
    programs.bash.enable = false;
    programs.zsh.enable = lib.mkDefault cfg.execZsh;

    home.file.${hookFile}.text = ''
      __hm_bin="${config.home.profileDirectory}/bin"
      PATH=":$PATH:"
      while [[ $PATH == *":$__hm_bin:"* ]]; do PATH="''${PATH/":$__hm_bin:"/:}"; done
      PATH="''${PATH#:}"
      PATH="''${PATH%:}"
      export PATH="$__hm_bin''${PATH:+:$PATH}"
      unset __hm_bin
      . "${config.home.sessionVariablesPackage}/etc/profile.d/hm-session-vars.sh"

      ${bash.bashrcExtra}

      [[ $- == *i* ]] || return 0
      ${lib.optionalString cfg.execZsh ''
        if [[ -z "''${${handoffVar}-}" && -t 0 && -t 1 ]]; then
          export ${handoffVar}=1
          exec ${lib.getExe config.programs.zsh.package}
        fi
      ''}
      ${lib.concatStringsSep "\n" (
        lib.mapAttrsToList (k: v: "alias -- ${k}=${lib.escapeShellArg v}") bash.shellAliases
      )}

      ${bash.initExtra}
    '';

    home.activation.bashHook = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      bashrc="$HOME/.bashrc"
      if [[ ! -e "$bashrc" ]] || ${lib.getExe pkgs.gnugrep} -qF "# >>> ${marker} >>>" "$bashrc"; then
        :
      elif [[ -w "$bashrc" ]]; then
        run tee -a "$bashrc" >/dev/null <<'EOF'

      # >>> ${marker} >>>
      [ -r "$HOME/${hookFile}" ] && . "$HOME/${hookFile}"
      # <<< ${marker} <<<
      EOF
      else
        warnEcho "$bashrc is not writable; add: . \"\$HOME/${hookFile}\""
      fi
    '';
  };
}
