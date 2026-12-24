"""Pull one xmit.dev member's recursive ZFS snapshot into an unmounted replica."""
import argparse
import fcntl
import os
from pathlib import Path
import re
import shlex
import socket
import subprocess as sp
import time

ROOT = "tonk/backups/xmit-dev"
SOURCES = ("rpool", "rpool/root", "rpool/var-lib", "rpool/var-log", "rpool/nix")
TAG = re.compile(r"hound-[0-9]{8}T[0-9]{6}Z")
SSH = ["ssh", "-T", "-oBatchMode=yes", "-oStrictHostKeyChecking=yes",
       "-oConnectTimeout=15", "-oServerAliveInterval=20", "-oServerAliveCountMax=6",
       "-oCompression=no"]


def require(ok, message):
    if not ok:
        raise RuntimeError(message)


def output(*args):
    return sp.check_output(args, text=True, stdin=sp.DEVNULL).strip()


def get(dataset, prop):
    return output("zfs", "get", "-Hp", "-o", "value", prop, dataset)


def retention(history, days):
    """Keep every complete snapshot from the configured window at ZFS second precision."""
    cutoff = int(time.time()) - days * 86400
    return {tag for tag, created in history if created >= cutoff}


def decode_token(token, src):
    require(re.fullmatch("[0-9A-Fa-f-]+", token), "Invalid resume token")
    fields = dict(line.strip().split(": ", 1) for line in
                  output("zstream", "token", token).splitlines() if ": " in line)
    dataset, _, tag = fields["toname"].strip("'").partition("@")
    require(dataset == src and TAG.fullmatch(tag), f"Unexpected resume target on {src}")
    return tag, fields["toguid"]


def check_replica(dest):
    props = output("zfs", "list", "-H", "-o",
                   "encryptionroot,mountpoint,canmount,mounted,readonly", dest)
    require(props.split() == [ROOT, "none", "off", "no", "on"],
            f"Unsafe replica properties on {dest}: {props}")


class Backup:
    def __init__(self, host):
        self.host = host
        self.ssh = [*SSH, f"deploy@{host}.xmit.dev"]
        self.dest = f"{ROOT}/{host}"
        self.prefix = f'set -eo pipefail; test "$(hostname -s)" = {host}; '
        remote = self.remote("list", "-Hr", "-t", "filesystem,volume", "-o", "name", "rpool")
        require(set(remote.splitlines()) == set(SOURCES), f"Unexpected rpool layout: {remote}")
        data = self.remote("list", "-Hpr", "-t", "snapshot,bookmark", "-s", "createtxg",
                           "-o", "name,guid,creation", "rpool")
        self.guids = {}
        self.created = {}
        for line in data.splitlines():
            name, guid, created = line.split("\t")
            self.guids[name] = guid
            if name.startswith("rpool@") and TAG.fullmatch(name[6:]):
                self.created[name[6:]] = int(created)
        require(self.created, f"No managed snapshots on {host}")
        self.tag = next(reversed(self.created))
        require(all(f"{src}@{self.tag}" in self.guids for src in SOURCES),
                f"Incomplete source snapshot {self.tag}")
        require(time.time() - self.created[self.tag] < 3 * 3600, "Source snapshots are stale")

    def remote(self, *args):
        return output(*self.ssh, self.prefix + shlex.join(["sudo", "-n", "zfs", *args]))

    def bookmark(self, src, tag, guid):
        name = f"{src}#{tag}"
        if name not in self.guids:
            snapshot = f"{src}@{tag}"
            require(self.guids.get(snapshot) == guid, f"Missing or mismatched base {snapshot}")
            self.remote("bookmark", snapshot, name)
            self.guids[name] = self.remote("get", "-Hp", "-o", "value", "guid", name)
        require(self.guids[name] == guid, f"GUID mismatch on {name}")
        return name

    def send(self, dest, tag, expected, *args):
        cmd = self.prefix + shlex.join(["sudo", "-n", "zfs", "send", *args])
        cmd += " | nice -n 10 zstd -q -3 -T2"
        print(f"{dest}@{tag} " + ("resume" if "-t" in args else
              "incremental" if "-i" in args else "full"), flush=True)
        # No rollback, recursive receives, source properties or embedded blocks.
        pipe = (shlex.join([*self.ssh, cmd]) + " | zstd -qd | " +
                shlex.join(["sudo", "-n", "zfs", "receive", "-us", "-o", "canmount=off", dest]))
        sp.run(["bash", "-o", "pipefail", "-c", pipe], check=True, stdin=sp.DEVNULL)
        check_replica(dest)
        require(get(f"{dest}@{tag}", "guid") == expected, f"Received GUID mismatch on {dest}")
        print(f"Verified {dest}@{tag} GUID {expected}", flush=True)

    def transfer(self, src):
        dest = self.dest + src.removeprefix("rpool")
        exists = dest in output("zfs", "list", "-Hr", "-o", "name", ROOT).splitlines()
        if exists:
            check_replica(dest)
            token = get(dest, "receive_resume_token")
            if token != "-":
                tag, guid = decode_token(token, src)
                pending = f"{src}@{tag}"
                if pending in self.guids:
                    require(self.guids[pending] == guid, f"Resume GUID mismatch on {pending}")
                    self.bookmark(src, tag, guid)
                    self.send(dest, tag, guid, "-t", token)
                else:
                    # Only discard our unfinished receive if its target aged out.
                    # -A leaves all completed destination snapshots intact.
                    require(tag < self.tag and self.guids.get(f"{src}#{tag}") == guid,
                            f"Unrecognized partial receive for {pending}")
                    print(f"Expired partial receive for {pending}", flush=True)
                    sp.run(["sudo", "-n", "zfs", "receive", "-A", dest], check=True)
                    exists = dest in output("zfs", "list", "-Hr", "-o", "name", ROOT).splitlines()

        opts = ["-L"]
        if exists:
            tip = output("zfs", "list", "-Hpd", "1", "-t", "snapshot", "-s", "createtxg",
                         "-o", "name,guid", dest).splitlines()
            require(tip, f"No usable base on existing {dest}")
            name, guid = tip[-1].split("\t")
            base = name.partition("@")[2]
            require(TAG.fullmatch(base), f"Unmanaged latest snapshot {name}")
            previous = self.bookmark(src, base, guid)
            if base == self.tag:
                require(self.guids[f"{src}@{base}"] == guid, f"GUID mismatch on {name}")
                return
            opts += ["-i", previous]
        target = f"{src}@{self.tag}"
        expected = self.guids[target]
        # Pin the GUID before the send. Bookmarks survive source snapshot pruning.
        self.bookmark(src, self.tag, expected)
        self.send(dest, self.tag, expected, *opts, target)

    def prune(self, retention_days):
        data = output("zfs", "list", "-Hpr", "-t", "snapshot", "-s", "createtxg",
                      "-o", "name,creation", self.dest)
        replicas = {self.dest + src.removeprefix("rpool") for src in SOURCES}
        entries = {}
        for line in data.splitlines():
            name, created = line.split("\t")
            dest, _, tag = name.partition("@")
            if dest in replicas and TAG.fullmatch(tag):
                entries.setdefault(tag, (int(created), set()))[1].add(dest)
        complete = [(tag, created) for tag, (created, datasets) in entries.items()
                    if datasets == replicas]
        require(complete and complete[-1][0] == self.tag, "No new complete recovery point")
        keep = retention(complete, retention_days)
        for tag, (_, datasets) in entries.items():
            if tag not in keep and tag < self.tag:
                for dest in sorted(datasets):
                    sp.run(["sudo", "-n", "zfs", "destroy", f"{dest}@{tag}"], check=True)
        for name in self.guids:
            src, sep, tag = name.partition("#")
            if sep and src in SOURCES and TAG.fullmatch(tag) and tag < self.tag:
                self.remote("destroy", name)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("host", choices=("i0", "i1", "i2"))
    parser.add_argument("--retention-days", type=int, required=True)
    args = parser.parse_args()
    require(args.retention_days > 0, "Retention must be positive")
    host = args.host
    require(socket.gethostname().split(".")[0] == "hound", "Run on hound")
    lockdir = Path("/run/user") / str(os.getuid())
    with (lockdir / f"xmit-backup-{host}.lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        with (lockdir / "xmit-backup-key.lock").open("a") as key_lock:
            fcntl.flock(key_lock, fcntl.LOCK_EX)
            check_replica(ROOT)
            if get(ROOT, "keystatus") != "available":
                sp.run(["sudo", "-n", "zfs", "load-key", ROOT], check=True)
        backup = Backup(host)
        for src in SOURCES:
            backup.transfer(src)
        backup.prune(args.retention_days)
        print(f"Complete {host} recovery point {backup.tag}")


if __name__ == "__main__":
    main()
