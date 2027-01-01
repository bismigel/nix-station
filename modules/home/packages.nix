{
  config,
  inputs,
  lib,
  ...
}:
let
  pkgs = config.station.pkgs;
  inherit (pkgs.stdenv.hostPlatform) system;

  # nixpkgs' bws 2.1.0 dropped libsqlite3 from buildInputs, but its
  # libsqlite3-sys crate still links against it, so the final link fails with
  # `ld: cannot find -lsqlite3`. Put the library back until nixpkgs is fixed.
  bws = pkgs.bws.overrideAttrs (old: {
    buildInputs = (old.buildInputs or [ ]) ++ [ pkgs.sqlite ];
  });

  # nixpkgs 2026-12-24 turned on pythonMetadataCheckPhase by default; deluge-gtk's
  # pname differs from its PyPI dist name (deluge), so the phase fails on an
  # otherwise successful build. Skip that check for deluge until nixpkgs fixes it.
  delugeFixed = pkgs.deluge.overrideAttrs (_: {
    dontCheckPythonMetadata = true;
  });

  # RuneScape 3's native Linux client (used by Bolt) needs OpenSSL 1.1 and
  # GTK 2, both removed as end-of-life from current nixpkgs; source them from
  # the pinned older nixpkgs and inject them into Bolt's FHS environment.
  pkgsOld = import inputs.nixpkgs-old {
    inherit system;
    config.permittedInsecurePackages = [ "openssl-1.1.1w" ];
  };

  boltLauncher = pkgs.bolt-launcher.override {
    extraPkgs = _: [
      pkgsOld.openssl_1_1
      pkgsOld.gtk2-x11
    ];
  };

  # sway cannot render absolute-path StatusNotifierItem IconName values.
  # swaybar/tray/icon.c has no '/' special case: it concatenates the whole path
  # into every theme candidate, e.g.
  #   ~/.icons/hicolor/128x128@2/actions//nix/store/.../state-disconnected.svg.png
  # which can never exist, so it falls back to the red "image-missing" face.
  #
  # Proton VPN points IconName at an absolute asset path
  # (tray_indicator.py ICON constants), so under sway its tray icon can never
  # resolve. Rewrite those three constants to plain theme icon names and ship
  # matching icons, so the normal theme lookup succeeds.
  #
  # (blueman needs no patch: it already sends a name, and its only icon happened
  # to be an SVG - that was purely the missing GDK_PIXBUF_MODULE_FILE in
  # identity.nix.)
  protonVpnTray = pkgs.proton-vpn.overrideAttrs (old: {
    # Same 2026-12-24 nixpkgs regression as deluge: pname differs from the PyPI dist name.
    dontCheckPythonMetadata = true;
    postPatch = (old.postPatch or "") + ''
      tray=proton/vpn/app/gtk/widgets/main/tray_indicator.py
      if [ -f "$tray" ]; then
        substituteInPlace "$tray" \
          --replace 'ICONS_PATH / f"state-{states.Disconnected.__name__.lower()}.svg"' \
                    'f"proton-vpn-tray-{states.Disconnected.__name__.lower()}"' \
          --replace 'ICONS_PATH / f"state-{states.Connected.__name__.lower()}.svg"' \
                    'f"proton-vpn-tray-{states.Connected.__name__.lower()}"' \
          --replace 'ICONS_PATH / f"state-{states.Error.__name__.lower()}.svg"' \
                    'f"proton-vpn-tray-{states.Error.__name__.lower()}"'
      else
        echo "WARNING: $tray not found - Proton tray icon patch did not apply" >&2
      fi
    '';
  });

  # The icons the patched app now asks for, in the theme dirs swaybar sweeps.
  protonVpnTrayIcons = pkgs.runCommand "proton-vpn-tray-icons" { } ''
    assets=$(echo ${protonVpnTray}/lib/python*/site-packages/proton/vpn/app/gtk/assets/icons)
    for s in disconnected connected error; do
      mkdir -p "$out/share/icons/hicolor/scalable/apps"
      cp "$assets/state-$s.svg" \
         "$out/share/icons/hicolor/scalable/apps/proton-vpn-tray-$s.svg"
    done
  '';

  # Apps that need unfree (Steam, Zoom) or are large.
  graphical = with pkgs; [
    # Browsers.
    # Brave: the nixpkgs wrapper force-enables VA-API
    # (--enable-features=AcceleratedVideoDecodeLinuxGL,AcceleratedVideoEncoder)
    # and carries its own --disable-features list. Chromium keeps the *last*
    # value of a repeated switch, so an override that only names what it wants
    # to drop silently resurrects OutdatedBuildDetector and
    # UseChromeOSDirectVideoDecoder - hence the full restatement below.
    #
    # Why each entry is off:
    #  - AcceleratedVideoEncoder: makes WebRTC send black frames on this AMD
    #    laptop (the local preview still looks fine).
    #  - AcceleratedVideoDecodeLinuxGL: the Wayland GL-backed VA-API path crashes
    #    renderers here, which is what turns Discord web grey / "render process
    #    gone". Drop this entry first if you want hardware decode back.
    (brave.override {
      commandLineArgs = "--disable-features=AcceleratedVideoDecodeLinuxGL,AcceleratedVideoEncoder,OutdatedBuildDetector,UseChromeOSDirectVideoDecoder";
    })
    firefox
    chromium

    # Communication
    vesktop
    zoom-us
    protonVpnTray
    protonVpnTrayIcons
    localsend

    # Media / downloads
    mpv
    # Jellyfin desktop client (JMP, mpv-based): direct-plays 4K HEVC 10-bit
    # through VAAPI on the Radeon 780M, so the homelab's Skylake server never
    # has to transcode a 2160p source (it can only manage ~0.19x realtime).
    jellyfin-media-player
    qbittorrent
    delugeFixed
    foliate
    # Audiobook player (m4b/mp3) with chapter support.
    cozy

    # Gaming (steam is provided by programs.steam.enable on NixOS)
    gamescope
    # RuneScape launcher (supports RS3 and OSRS); nixpkgs removed the old
    # `runescape` package and points here instead. See `boltLauncher` above.
    boltLauncher
  ];

  # Nerd Fonts are provided as an attribute set in nixpkgs.
  fonts = with pkgs.nerd-fonts; [
    inconsolata
    lekton
    symbols-only
  ];
in
{
  config.station.home =
    { ... }:
    {
      home.packages =
        with pkgs;
        [
          # ---- Wayland compositor / desktop shell ----
          # sway/swaylock/swayidle are also installed system-wide by
          # `programs.sway.enable` on the NixOS host, but they must stay here for
          # the standalone (non-NixOS) hosts, which have no system profile to rely
          # on. Same store path, so the duplicate costs nothing.
          sway
          swayidle
          swaylock
          swaybg
          grim
          slurp
          wl-clipboard
          wtype
          sway-audio-idle-inhibit
          rofi
          dunst
          libnotify
          networkmanagerapplet
          gnome-keyring
          xdg-utils
          xdg-desktop-portal
          xdg-desktop-portal-gtk

          # ---- Input / power / audio ----
          # The PipeWire stack, TLP, UPower and polkit run as system services.
          # Their packages used to be listed here as well, which put a second
          # `pactl`/`wpctl`/`pkexec` on PATH that can drift from the running
          # daemon after a partial upgrade.
          brightnessctl
          playerctl
          powertop
          pavucontrol
          alsa-utils

          # ---- Session helpers ----
          util-linux

          # ---- Bluetooth ----
          # Terminal UI for pairing/connecting devices, the nmtui analogue to
          # blueman-manager (which needs a graphical session). Bound to
          # $mod+Ctrl+b in files/sway/config.
          bluetui

          # ---- Terminals / editors ----
          ghostty
          xterm
          emacs-pgtk
          neovim

          # ---- CLI / dev tooling ----
          git
          gh
          gnumake
          jq
          curl
          wget
          openssl
          sshpass
          kubernetes
          kubernetes-helm
          argocd
          k9s
          kubectx
          opentofu
          yq

          # ---- EasyShortlist local CI (scripts/ci-local.sh) ----
          go
          kustomize
          kubeconform
          postgresql_16 # throwaway Postgres for the DB tests
          prometheus.cli # promtool, for the alert rule tests
          ollama # local model serving; o11y-alert-tuner baseline/tuned evals
          (python3.withPackages (p: [ p.pyyaml ])) # test-alerts.sh

          # ---- Server and disk diagnostics ----
          btrfs-progs
          smartmontools
          nvme-cli
          lm_sensors
          parted
          gptfdisk

          # ---- Homelab secrets / backup / context ----
          sops
          age
          rclone
          rsync
          bitwarden-cli
          bws

          tmux
          opencode
          pi-coding-agent
          antigravity-cli # agy, Google Antigravity CLI; config mirrors pi (~/.gemini)
          antigravity-ide # the Antigravity desktop IDE (agent-first VS Code fork)
          claude-code
          btop
          htop
          fastfetch
          cmatrix
          yazi
          ripgrep
          fd
          fzf
          file
          unzip
          p7zip

          # ---- Webcam ----
          v4l-utils

          # ---- Theming / fonts ----
          gtk3
          gtk4
          # Bar (replaces swaybar; see files/sway/config + files/waybar/)
          waybar
          adwaita-icon-theme
          papirus-icon-theme
          liberation_ttf
          dejavu_fonts
          noto-fonts
          noto-fonts-color-emoji
        ]
        ++ fonts
        ++ lib.optionals pkgs.stdenv.hostPlatform.isx86_64 graphical;
    };
}
