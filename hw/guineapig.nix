{ lib, ... }:
{
  boot.initrd.availableKernelModules = [
    "ahci"
    "sd_mod"
    "sr_mod"
    "virtio_pci"
    "virtio_scsi"
    "virtio_blk"
  ];
  boot.loader = {
    systemd-boot.enable = lib.mkForce false;
    efi.canTouchEfiVariables = lib.mkForce false;
    grub.enable = true;
  };
  # Mesa supplies lavapipe for YAS on this VM's virtual GPU.
  hardware.graphics.enable = true;

  disko.devices.disk.system = {
    device = "/dev/disk/by-id/scsi-0QEMU_QEMU_HARDDISK_e829cfe46dce4adfb1c3";
    type = "disk";
    content = {
      type = "gpt";
      partitions = {
        bios = {
          size = "1M";
          type = "EF02";
          priority = 1;
        };
        boot = {
          size = "2G";
          priority = 2;
          content = {
            type = "filesystem";
            format = "ext4";
            mountpoint = "/boot";
          };
        };
        zfs = {
          size = "100%";
          content = {
            type = "zfs";
            pool = "zroot";
          };
        };
      };
    };
  };
  disko.devices.zpool.zroot = {
    type = "zpool";
    options = {
      ashift = "12";
      cachefile = "none";
    };
    rootFsOptions = {
      compression = "zstd";
      mountpoint = "none";
    };
    datasets = {
      root = {
        type = "zfs_fs";
        options.mountpoint = "legacy";
        mountpoint = "/";
      };
      home = {
        type = "zfs_fs";
        options.mountpoint = "legacy";
        mountpoint = "/home";
      };
      var = {
        type = "zfs_fs";
        options.mountpoint = "legacy";
        mountpoint = "/var";
      };
    };
  };
  networking = {
    hostId = "42e1535a";
    useDHCP = true;
  };
}
