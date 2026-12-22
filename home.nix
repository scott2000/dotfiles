{
  config,
  pkgs,
  lib,
  jujutsu-latest,
  vim-jjdescription-src,
  jj-analyze-src,
  ...
}:
let
  vim-jjdescription = pkgs.vimUtils.buildVimPlugin {
    name = "vim-jjdescription";
    src = vim-jjdescription-src;
  };
  jujutsu =
    jujutsu-latest.packages.${pkgs.stdenv.hostPlatform.system}.jujutsu.overrideAttrs
      (oldAttrs: {
        # The tests take a long time to run, so it's better to skip them.
        doCheck = false;
      });
  jj-analyze = pkgs.rustPlatform.buildRustPackage (finalAttrs: {
    pname = "jj-analyze";
    version = "0.6.0";
    src = jj-analyze-src;
    cargoHash = "sha256-pt5rE14ShawoGMoTKffs5RxaRMaJITYmKxCe73BMMng=";
  });
  gnome-extensions = with pkgs.gnomeExtensions; [ appindicator ];
in
{
  home.username = "scott";
  home.homeDirectory = "/home/scott";

  dconf = {
    enable = true;
    settings = {
      "org/gnome/desktop/input-sources" = {
        xkb-options = [ "caps:escape" ];
      };
      "org/gnome/shell" = {
        disable-user-extensions = false;
        enabled-extensions = map (ext: ext.extensionUuid) gnome-extensions;
      };
    };
  };

  nixpkgs.config.allowUnfree = true;

  home.packages =
    (with pkgs; [
      anki-bin
      awscli2
      bat
      beamPackages.erlang
      claude-code
      difftastic
      discord
      dua
      erlang-language-platform
      fd
      fzf
      gcc
      gh
      ghc
      gleam
      gnumake
      hyperfine
      inkscape
      jj-analyze
      jq
      jujutsu
      libreoffice
      megasync
      mergiraf
      nixd
      nodejs_22
      python3
      ripgrep
      rustup
      signal-desktop
      spotify
      usbutils
      vscode
      watchexec
      xclip # Required for neovim clipboard
      zip
      zoom-us
    ])
    ++ gnome-extensions;

  xdg.configFile = {
    "ghostty/config".source = ./config/ghostty/config;
    "jj/config.toml".source = ./config/jj/config.toml;
  };

  home.file = {
    # Required to have correct cursor in some applications
    ".icons/default/index.theme".text = ''
      [icon theme]
      Inherits=Adwaita
    '';
  };

  programs = {
    bash.enable = true;

    direnv = {
      enable = true;
      nix-direnv.enable = true;
      config = {
        hide_env_diff = true;
        warn_timeout = "0s"; # Disable warning
      };
    };

    firefox.enable = true;

    fish = {
      enable = true;
      functions = {
        fish_greeting = ''
          ${./update-reminder.fish}
        '';
        fish_mode_prompt = ''
          switch $fish_bind_mode
            case default
              set_color --bold red
              echo '[NORMAL]'
            case insert
              if not set -gq vim_mode_prompt_used
                return
              end
              set_color --bold green
              echo '[INSERT]'
            case replace_one
              set_color --bold green
              echo '[REPLACE]'
            case replace
              set_color --bold cyan
              echo '[REPLACE]'
            case visual
              set_color --bold magenta
              echo '[VISUAL]'
            case operator
              set_color --bold cyan
              echo '[NORMAL]'
          end
          set -g vim_mode_prompt_used
          set_color normal
          echo -n ' '
        '';
        fish_prompt = ''
          set -l last_status $status
          if test -n "$SHLVL" && test "$SHLVL" -gt 1
            set_color $fish_color_param
            echo -n "[$SHLVL] "
          end
          if test $last_status -eq 0
            set_color green
          else if test $last_status -eq 141
            set_color yellow
          else
            set_color brred
          end
          echo -n -- (path basename -- $PWD)
          if test -d .jj
            set_color brblack
            jj log --quiet --no-pager --color=never --ignore-working-copy \
              --no-graph -r 'present(@ & (@- & mutable())+)' \
              -T 'parents.map(|p| "/" ++ p.change_id().shortest()).join("")'
          end
          set_color normal
          echo -n ' $ '
        '';
        fish_user_key_bindings = ''
          fish_default_key_bindings -M insert
          fish_vi_key_bindings --no-erase insert
        '';
        dotfiles-update = ''
          cd ~/dotfiles
          and echo "Updating channel..."
          and sudo nix-channel --update
          and echo "Updating flake..."
          and nix flake update
          and echo "Switching NixOS..."
          and os-switch
          and echo "Switching home-manager..."
          and hm-switch
          and echo "Showing status..."
          and jj st
          and echo "Remember to commit these changes!"
        '';
        jj-watch = ''
          watchexec -qrn -W (jj root)/.jj/working_copy -f checkout \
            --clear --ignore-nothing \
            -- jj --ignore-working-copy --no-pager $argv
        '';
        source-env = ''
          set skip_vars PWD SHLVL history pipestatus version FISH_VERSION \
            fish_pid hostname _ fish_private_mode PS1 XPC_SERVICE_NAME
          while read -lz line
            set parts (string split '=' --max 1 $line)
            if not contains -- "$parts[1]" $skip_vars
              set -gx $parts
            end
          end
        '';
        run-env = ''
          if test -z "$argv[1]"
            echo "usage: run-env <SCRIPT> [ARGS...]" >&2
            return 1
          end
          bash -c 'script="$1"; shift 1; eval "$script" 1>&2 && env -0' \
            'run-env' $argv | source-env
        '';
        who-jj = ''
          git log --all --pretty=raw |
            rg -B1 '^(change-id|jj:)' |
            rg -o '^committer [^>]*>' |
            sed 's/^committer //' |
            sort -u
        '';
        vim = ''
          echo "Use 'hx' instead of 'vim'! Press enter to continue."
          read
          hx $argv
        '';
      };
      shellAliases = {
        os-switch = "sudo nixos-rebuild switch --flake ~/dotfiles";
        hm-switch = "TMPDIR=/var/tmp home-manager switch --flake ~/dotfiles";
        hm-news = "home-manager news --flake ~/dotfiles";
        vimdiff = "nvim -d";
      };
      interactiveShellInit = ''
        set fish_color_command blue
        set fish_cursor_insert block

        # jj-analyze completions
        COMPLETE=fish jj-analyze | source

        # Reset vim mode on prompt
        function vim_mode_reset_on_exec --on-event fish_prompt
          set -ge vim_mode_prompt_used
        end
      '';
    };

    ghostty = {
      enable = true;
      # Required to prevent home-manager from quitting ghostty
      systemd.enable = false;
    };

    git = {
      enable = true;
      settings.user.name = "Scott Sudharsan";
      settings.user.email = "scott.sudharsan@gmail.com";
      ignores = [
        "*~"
        "*.swp"
        ".direnv"
        ".envrc"
        "_i" # Directory for temporary files
      ];
    };

    go.enable = true;

    gpg.enable = true;

    helix = {
      enable = true;
      defaultEditor = true;
      settings = {
        theme = "papercolor-dark";
        editor.default-yank-register = "+";
        editor.cursor-shape.insert = "bar";
        keys.normal = {
          "C-k" = "page_cursor_half_up";
          "C-j" = "page_cursor_half_down";
          "esc" = [
            "collapse_selection"
            "keep_primary_selection"
          ];
        };
      };
    };

    home-manager.enable = true;

    java.enable = true;

    neovim = {
      enable = true;
      # defaultEditor = true;
      plugins = with pkgs.vimPlugins; [
        papercolor-theme
        vim-argumentative
        vim-commentary
        vim-easymotion
        vim-indent-object
        vim-javascript
        vim-jjdescription
        vim-jsx-pretty
        vim-nix
        vim-repeat
        vim-surround
      ];
      extraConfig = ''
        source ${./config/nvim/init.vim}

        " Wait to enable theme until plugins loaded
        augroup nixinitgroup
          autocmd!
          autocmd VimEnter * colorscheme PaperColor
        augroup END
      '';
      viAlias = true;
      vimAlias = true;
    };

    zed-editor = {
      enable = true;
      extensions = [
        "erlang"
        "gleam"
        "html"
        "make"
        "nix"
        "proto"
        "toml"
      ];
      userSettings = builtins.fromJSON (builtins.readFile ./config/zed/settings.json);
      userKeymaps = builtins.fromJSON (builtins.readFile ./config/zed/keymap.json);
    };

    zoxide = {
      enable = true;
      enableFishIntegration = true;
    };
  };

  # Enable home-manager garbage collection
  services.home-manager.autoExpire = {
    enable = true;
    frequency = "weekly";
    timestamp = "-10 days";
  };

  # Start megasync automatically
  services.megasync.enable = true;
  systemd.user.services.megasync = {
    # Need to add sleep, otherwise it crashes
    Service.ExecStartPre = "${pkgs.coreutils}/bin/sleep 30";
  };

  # Workaround for ghostty background (https://github.com/nix-community/home-manager/issues/8027)
  systemd.user.services."app-com.mitchellh.ghostty" = {
    Unit = {
      Description = "Ghostty";
      After = [
        "graphical-session.target"
        "dbus.socket"
      ];
      Requires = "dbus.socket";
      X-RestartIfChanged = false;
    };
    Service = {
      Type = "dbus";
      BusName = "com.mitchellh.ghostty";
      ReloadSignal = "SIGUSR2";
      ExecStart = "${lib.getExe config.programs.ghostty.package} --gtk-single-instance=true --initial-window=false";
    };
    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
  };

  # This value determines the Home Manager release that your configuration is
  # compatible with. This helps avoid breakage when a new Home Manager release
  # introduces backwards incompatible changes.
  #
  # You should not change this value, even if you update Home Manager. If you do
  # want to update the value, then make sure to first check the Home Manager
  # release notes.
  home.stateVersion = "26.05"; # Please read the comment before changing.
}
