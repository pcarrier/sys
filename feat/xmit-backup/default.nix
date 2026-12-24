{ lib, pkgs, ... }:
let
  hosts = [
    "i0"
    "i1"
    "i2"
  ];
  retentionDays = 30;
  dataset = "tonk/backups/xmit-dev";
  # The key lives on hound's root filesystem and never enters the Nix store.
  key = "/root/.config/xmit-dev-backups/tonk.pass";
  receiver = pkgs.runCommand "xmit-backup-receiver" { nativeBuildInputs = [ pkgs.python3 ]; } ''
    cp ${./replicate.py} replicate.py
    cp ${./test_replicate.py} test_replicate.py
    python3 -B -m unittest -v
    install -Dm644 replicate.py "$out/replicate.py"
  '';
in
{
  systemd.services.xmit-backup-storage = {
    description = "Prepare the encrypted xmit.dev replication target";
    wantedBy = [ "multi-user.target" ];
    requires = [ "zfs-import-tonk.service" ];
    after = [ "zfs-import-tonk.service" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
    };
    script = ''
      zfs=/run/current-system/sw/bin/zfs
      test -s ${key}
      if ! "$zfs" list -H ${dataset} >/dev/null 2>&1; then
        "$zfs" create -o encryption=aes-256-gcm -o keyformat=passphrase \
          -o keylocation=file://${key} -o mountpoint=none -o canmount=off \
          -o readonly=on -o devices=off -o exec=off -o setuid=off \
          -o dedup=off -o compression=zstd -o acltype=posix ${dataset}
      fi
      # Never reconfigure an existing tree or silently substitute another key.
      test "$("$zfs" get -H -o value encryptionroot ${dataset})" = ${dataset}
      test "$("$zfs" get -H -o value keylocation ${dataset})" = file://${key}
      "$zfs" load-key -n ${dataset}
    '';
  };

  users.users.pcarrier.linger = true;
  systemd.user.services."xmit-backup@" = {
    description = "Replicate %i.xmit.dev ZFS snapshots to tonk";
    unitConfig.ConditionUser = "pcarrier";
    serviceConfig = {
      Type = "oneshot";
      Environment = [
        "PATH=/run/wrappers/bin:/run/current-system/sw/bin"
        "LC_ALL=C"
      ];
      UMask = "0077";
      ExecStart = "${pkgs.python3}/bin/python3 -I -u ${receiver}/replicate.py --retention-days ${toString retentionDays} %i";
      TimeoutStartSec = "infinity";
      Restart = "on-failure";
      RestartSec = "10min";
    };
  };

  home-manager.users.pcarrier = {
    home.file.".local/bin/xmit-backup-status" = {
      source = ./status.sh;
      executable = true;
    };
    systemd.user = {
      timers = lib.genAttrs (map (host: "xmit-backup@${host}") hosts) (_: {
        Unit.Description = "Hourly incremental backup of %i.xmit.dev";
        Timer = {
          OnCalendar = "*-*-* *:10:00 UTC";
          Persistent = true;
          AccuracySec = "10s";
        };
        Install.WantedBy = [ "timers.target" ];
      });
    };
  };
}
