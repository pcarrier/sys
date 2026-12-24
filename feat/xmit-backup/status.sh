#!/run/current-system/sw/bin/bash
# A complete restore needs a common snapshot across all five filesystems.
set -euo pipefail
export XDG_RUNTIME_DIR="/run/user/$UID"
export DBUS_SESSION_BUS_ADDRESS="unix:path=$XDG_RUNTIME_DIR/bus"
root=tonk/backups/xmit-dev
systemctl --user list-timers --no-pager 'xmit-backup@*.timer'
for node in i0 i1 i2; do
  dest=$root/$node
  echo
  echo "$node — $(systemctl --user show -p SubState --value "xmit-backup@$node.service")"
  zfs list -r -t snapshot -H -o name "$dest" |
    awk -v root="$dest" -F '@' '
      ($1==root || $1==root"/root" || $1==root"/nix" || $1==root"/var-lib" || $1==root"/var-log") &&
        $2 ~ /^hound-[0-9]{8}T[0-9]{6}Z$/ { if (++count[$2]==5 && $2>latest) latest=$2 }
      END {print "Latest complete snapshot", (latest ? latest : "pending")}'
  zfs list -r -t filesystem -H -o name,used,receive_resume_token "$dest" |
    awk '{printf "  %-36s %8s %s\n",$1,$2,($3=="-" ? "" : "(partial receive)")}'
done
