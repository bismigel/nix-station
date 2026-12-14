{
  config,
  lib,
  ...
}:
let
  pkgs = config.station.pkgs;
  # swayidle runs timeout commands through `sh -c` with whatever PATH
  # home-manager gives its unit - bash only, on purpose (see below). Every
  # binary invoked from a timeout is therefore an absolute path.
  startUnit = unit: "${pkgs.systemd}/bin/systemctl --user start ${unit}.service";
in
{
  config.station.home =
    { ... }:
    {
      # Idle / power management, all systemd - no shell scripts.
      #
      # swayidle runs as a systemd user service. home-manager binds it to
      # graphical-session.target, but on NixOS the Sway session activates
      # sway-session.target, and only after importing WAYLAND_DISPLAY into the
      # systemd user manager. Because swayidle's unit has
      # ConditionEnvironment=WAYLAND_DISPLAY, binding it to
      # graphical-session.target makes the condition evaluate too early and the
      # unit is skipped. Re-bind it to sway-session.target so it starts once the
      # environment exists.
      #
      # Schedule:
      #
      #   AC      : nothing idles. before-sleep still locks on lid/suspend, and
      #             nothing hibernates on AC (see logind).
      #   battery : hibernate at 15 min. before-sleep locks first, so a refused
      #             or failed hibernation still leaves a locked screen.
      #
      # Idle LOCK and BLANK are deliberately not scheduled: every red-frame
      # incident (4 of 4: 2026-11-16, 11-23, 12-09, 12-14) followed
      # lock -> blank -> unlock, after which sway renders a flat #ff0000 with no
      # error in any log, and only a compositor restart clears it (see
      # docs/troubleshooting.md). The panel previously blanked by dimming the
      # backlight (`brightnessctl -q -s set 0`, restored on swayidle's resume
      # event), which is safe on its own but does nothing about the lock that
      # precedes it. Re-enable these two only once that is root-caused.
      #
      # swayidle's timeouts are static, but the wanted schedule depends on the
      # power source. Two swayidle instances would double-fire, and restarting
      # one to swap schedules would reset the idle clock, so every branch is
      # registered unconditionally and each timeout starts a *unit* carrying
      # ConditionACPower. systemd evaluates that condition at start time - the
      # same mechanism hibernate-on-battery uses - so deciding "is this the AC
      # schedule or the battery one" needs no script, and starting the unit for
      # the other power source is a no-op.
      services.swayidle = {
        enable = true;
        timeouts = [
          # Battery only; AC never hibernates on idle. No lock or blank
          # timeouts - see the Schedule comment above.
          {
            timeout = 900;
            command = startUnit "hibernate-on-battery";
          }
        ];
        events.before-sleep = "${pkgs.swaylock}/bin/swaylock -f";
      };

      systemd.user.services = {
        # Unit definition is home-manager's (it wraps the timeout commands in
        # `sh -c`, hence the bash-only PATH); only the target it hangs off
        # changes.
        swayidle = {
          Unit = {
            PartOf = lib.mkForce [ "sway-session.target" ];
            After = lib.mkForce [ "sway-session.target" ];
          };
          Install.WantedBy = lib.mkForce [ "sway-session.target" ];
        };

        # The idle lock/blank units (swayidle-lock-on-*, swayidle-blank-on-*)
        # were removed rather than left unused: they carried the red-frame
        # trigger and the lock unit's ExecStopPost restore never worked anyway
        # (`swaylock -f` daemonizes, so the unit ends a second after it starts).
        # before-sleep still runs swaylock directly.

        # Battery-only hibernate. ConditionACPower is evaluated natively by
        # systemd: on AC the unit is skipped, so the session only locks and
        # blanks.
        hibernate-on-battery = {
          Unit = {
            Description = "Hibernate after idle when running on battery";
            ConditionACPower = false;
          };
          Service = {
            Type = "oneshot";
            ExecStart = "${pkgs.systemd}/bin/systemctl hibernate";
          };
        };

        # Audio-driven idle inhibitor: holds an idle inhibitor while anything is
        # playing, so a call or a video does not count as "idle" and get locked
        # mid-sentence.
        #
        # This used to be an `exec` in the sway config that waited for the pulse
        # socket first. sway does not restart a failed `exec`, and the wait loop
        # could still lose the race, which left no inhibitor running at all - so
        # calls locked the session. A unit with Restart=always cannot end up in
        # that state.
        sway-audio-idle-inhibit = {
          Unit = {
            Description = "Inhibit idle while audio is playing";
            PartOf = [ "sway-session.target" ];
            After = [ "sway-session.target" ];
            ConditionEnvironment = "WAYLAND_DISPLAY";
          };
          Service = {
            ExecStart = "${pkgs.sway-audio-idle-inhibit}/bin/sway-audio-idle-inhibit";
            Restart = "always";
            RestartSec = 3;
          };
          Install.WantedBy = [ "sway-session.target" ];
        };
      };
    };
}
