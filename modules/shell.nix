{ inputs, ... }:

let
  terminal = "monstar";
in
{
  flake.modules.nixos.base = { pkgs, ... }: {
    programs.fish = {
      enable = true;
      interactiveShellInit = "set -g fish_greeting";
    };

    users.users.metsker.shell = pkgs.fish;

    environment.systemPackages = with pkgs; [
      alacritty
      neovim
      git
    ];

    environment.sessionVariables = {
      EDITOR = "nvim";
      VISUAL = "nvim";
      VPN = "mihomo";
      # Read by launchers and scripts; noctalia doesn't auto-detect monstar.
      TERMINAL = terminal;
      # Force kitty graphics in snacks.nvim (doesn't recognize monstar's XTVERSION).
      SNACKS_GHOSTTY = "1";
    };

    nix.settings = {
      extra-substituters = [ "https://monstar.cachix.org" ];
      extra-trusted-public-keys = [ "monstar.cachix.org-1:75M9ke+wZlmUcNsXpDae9793qhdRgtlNUEu/mW7u20c=" ];
    };
  };

  flake.modules.homeManager.metsker =
    { pkgs, dotfile, ... }:
    let
      monstar = inputs.monstar.packages.${pkgs.stdenv.hostPlatform.system}.default;
    in
    {
      programs.fish = {
        enable = true;
        shellAliases = {
          rebuild = "sudo -v; and nh os switch";
          start = "sudo systemctl start";
          stop = "sudo systemctl stop";
          restart = "sudo systemctl restart";
          lg = "lazygit";
        };
      };

      programs.eza = {
        enable = true;
        git = true;
        icons = "auto";
        extraOptions = [ "--group-directories-first" ];
      };

      programs.bat.enable = true;

      programs.zoxide = {
        enable = true;
        options = [ "--cmd cd" ];
      };

      programs.yazi.enable = true;

      programs.git = {
        enable = true;
        settings = {
          user.name = "metsker";
          user.email = "lev.shchinoff@gmail.com";
          init.defaultBranch = "main";
          pull.rebase = true;
          push.autoSetupRemote = true;
          core.editor = "nvim";
          credential."https://github.com".helper = "!${pkgs.github-cli}/bin/gh auth git-credential";
          credential."https://gist.github.com".helper = "!${pkgs.github-cli}/bin/gh auth git-credential";
        };
      };

      programs.delta = {
        enable = true;
        enableGitIntegration = true;
        options.navigate = true;
      };

      home.packages = with pkgs; [
        monstar
        github-cli
        glab
        ghgrab
        lazygit
        fastfetch
        dua
      ];

      xdg.configFile.monstar.source = dotfile "monstar";
      xdg.configFile.alacritty.source = dotfile "alacritty";
      xdg.configFile.yazi.source = dotfile "yazi";
      xdg.configFile.lazygit.source = dotfile "lazygit";
      xdg.configFile.nvim.source = dotfile "nvim";
      # Russian spell dictionary (nixpkgs neovim ships en only).
      xdg.dataFile."nvim/site/spell/ru.utf-8.spl".source = pkgs.fetchurl {
        url = "https://ftp.nluug.nl/pub/vim/runtime/spell/ru.utf-8.spl";
        sha256 = "0kf5vbk7lmwap1k4y4c1fm17myzbmjyzwz0arh5v6810ibbknbgb";
      };
      xdg.dataFile."nvim/site/spell/ru.utf-8.sug".source = pkgs.fetchurl {
        url = "https://ftp.nluug.nl/pub/vim/runtime/spell/ru.utf-8.sug";
        sha256 = "0frrdxhp37f8xi4wp6f2mxs07arbk3vqr038h3xmnpfqi8b8dgga";
      };

      xdg.desktopEntries.nvim = {
        name = "Neovim";
        genericName = "Text Editor";
        exec = "nvim %F";
        # Desktop Exec isn't shell-expanded, so let the launcher pick $TERMINAL.
        terminal = true;
        type = "Application";
        icon = "nvim";
        categories = [
          "Utility"
          "TextEditor"
        ];
        mimeType = [ "text/plain" ];
      };

      xdg.desktopEntries.disk-usage = {
        name = "Disk Usage";
        # Name terminal directly to set --app-id for float rules.
        exec = "${terminal} --app-id dua -e dua i /";
        type = "Application";
        icon = "disk-usage-analyzer";
        categories = [
          "System"
          "Utility"
        ];
      };

      xdg.mimeApps.defaultApplications = {
        "text/plain" = "nvim.desktop";
        "text/markdown" = "nvim.desktop";
        "application/json" = "nvim.desktop";
        "application/xml" = "nvim.desktop";
        "text/x-shellscript" = "nvim.desktop";
        "text/x-python" = "nvim.desktop";
      };
    };
}
