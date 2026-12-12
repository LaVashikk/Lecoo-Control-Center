{ config, lib, ... }:

let
  cfg = config.services.lecoo-control-center;
in
{
  options.services.lecoo-control-center = {
    enable = lib.mkEnableOption "the Lecoo Control Center daemon";

    package = lib.mkOption {
      type = lib.types.package;
      description = ''
        Lecoo Control Center package providing the {command}`lecoo-ec-daemon`
        and {command}`lecoo-ctrl` binaries.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [ cfg.package ];

    # The daemon reads the battery state from UPower over the system bus.
    services.upower.enable = lib.mkDefault true;

    systemd.services.lecoo-daemon = {
      description = "Lecoo EC Control Daemon";

      wantedBy = [ "multi-user.target" ];
      wants = [ "upower.service" ];
      after = [
        "network.target"
        "upower.service"
      ];

      serviceConfig = {
        Type = "simple";
        ExecStart = "${cfg.package}/bin/lecoo-ec-daemon";

        Restart = "on-failure";
        RestartSec = "5s";

        # /dev/port access requires root.
        User = "root";
        Group = "root";

        # The daemon persists its settings in
        # /var/lib/lecoo-control/daemon_state.bin.
        StateDirectory = "lecoo-control";
        StateDirectoryMode = "0755";
      };
    };
  };
}
