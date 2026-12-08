{ inputs, ... }:

# The text-mode half of the desktop: shell, terminal, editor, file manager, git.
let
  # The only place the terminal is named; $TERMINAL covers anything that spawns one through a shell.
  terminal = "monstar";
in
{
  flake.modules.nixos.base = { pkgs, ... }: {
    programs.fish = {
      enable = true;
      interactiveShellInit = "set -g fish_greeting";
    };

    users.users.metsker.shell = pkgs.fish;

    environment.systemPackages = with pkgs; [ foot neovim git ];

    environment.sessionVariables = {
      EDITOR = "nvim";
      VISUAL = "nvim";
      VPN = "mihomo";
      # Anything that spawns a terminal reads this; noctalia's own discovery list ends
      # at foot and never names monstar.
      TERMINAL = terminal;
      # snacks.nvim gates kitty graphics on an XTVERSION naming kitty, ghostty or wezterm, and
      # monstar answers as itself; set for the session because `-e nvim` starts no shell.
      SNACKS_GHOSTTY = "1";
    };

    # No nixpkgs.follows on the input, so this cache actually hits.
    nix.settings = {
      extra-substituters = [ "https://monstar.cachix.org" ];
      extra-trusted-public-keys = [ "monstar.cachix.org-1:75M9ke+wZlmUcNsXpDae9793qhdRgtlNUEu/mW7u20c=" ];
    };
  };

  flake.modules.homeManager.metsker = { pkgs, dotfile, ... }:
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

      programs.yazi = {
        enable = true;
        # enableFishIntegration = true;
      };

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

      xdg.configFile.monstar = { source = dotfile "monstar"; recursive = true; };
      xdg.configFile.foot = { source = dotfile "foot"; recursive = true; };
      xdg.configFile.yazi = { source = dotfile "yazi"; recursive = true; };
      xdg.configFile.lazygit = { source = dotfile "lazygit"; recursive = true; };
      # config/nvim is a git submodule (github.com/Metsker/nvim).
      xdg.configFile.nvim = { source = dotfile "nvim"; recursive = true; };
      # Russian dictionary for spelllang; nixpkgs neovim ships only en, and its on-demand download prompts.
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
        # The launcher supplies the terminal through $TERMINAL; a desktop Exec is not shell-expanded, so it cannot go here.
        terminal = true;
        type = "Application";
        icon = "nvim";
        categories = [ "Utility" "TextEditor" ];
        mimeType = [ "text/plain" ];
      };

      xdg.desktopEntries.disk-usage = {
        name = "Disk Usage";
        # Names the terminal rather than setting terminal = true: only an app-id lets the compositors float it.
        exec = "${terminal} --app-id dua -e dua i /";
        type = "Application";
        icon = "disk-usage-analyzer";
        categories = [ "System" "Utility" ];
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
