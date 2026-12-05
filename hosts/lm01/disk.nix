# 256 GB NVMe (Samsung PM961): 1 GiB ESP + LUKS2 over the rest, btrfs inside.
# Applied by disko (nixos-anywhere) at install time. Swap is zram, so nothing
# is ever written to disk unencrypted.
#
# The passphrase is typed at boot. At install time disko reads it from
# /tmp/lm01.key on the target, which nixos-anywhere copies there:
#   --disk-encryption-keys /tmp/lm01.key <local file holding the passphrase>
# The file is only used to format; it is not stored in the installed system.
# A FIDO2 key (YubiKey) can be enrolled later with systemd-cryptenroll
# without reformatting.
{
  disko.devices.disk.main = {
    type = "disk";
    device = "/dev/disk/by-id/nvme-SAMSUNG_MZVLW256HEHP-000L7_S35ENA0K360160";
    content = {
      type = "gpt";
      partitions = {
        ESP = {
          size = "1G";
          type = "EF00";
          content = {
            type = "filesystem";
            format = "vfat";
            mountpoint = "/boot";
            mountOptions = [ "umask=0077" ];
          };
        };
        luks = {
          size = "100%";
          content = {
            type = "luks";
            name = "crypted";
            passwordFile = "/tmp/lm01.key";
            settings.allowDiscards = true; # TRIM through LUKS (leaks which blocks are free)
            content = {
              type = "btrfs";
              extraArgs = [ "-f" ];
              # Separate subvolumes so /home can be snapshotted or rolled back
              # without touching the system, and /nix stays out of snapshots.
              subvolumes =
                let
                  mountOptions = [
                    "compress=zstd"
                    "noatime"
                  ];
                in
                {
                  "/root" = {
                    mountpoint = "/";
                    inherit mountOptions;
                  };
                  "/home" = {
                    mountpoint = "/home";
                    inherit mountOptions;
                  };
                  "/nix" = {
                    mountpoint = "/nix";
                    inherit mountOptions;
                  };
                  "/log" = {
                    mountpoint = "/var/log";
                    inherit mountOptions;
                  };
                };
            };
          };
        };
      };
    };
  };
}
