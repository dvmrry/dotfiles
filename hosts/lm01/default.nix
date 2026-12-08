# ThinkPad T480 (20L5S01J00): i7-8550U, 24 GB, 1080p IPS (LG LP140WF6-SPB7),
# 256 GB NVMe, Intel 8265 Wi-Fi, I219-V Ethernet. The laptop: mostly a terminal
# into the other boxes. BIOS 1.51 / EC 1.22 (Lenovo ISO, 2026-12-05), Secure
# Boot off. Desktop (Hyprland + facet, Hangul, 1Password): ./desktop.nix and
# ./home.nix; keyboard remapping (kanata): ./keyboard.nix.
{ pkgs, inputs, ... }: {
  imports = [
    inputs.disko.nixosModules.disko
    # Kaby Lake microcode/graphics, SSD TRIM, TLP, trackpoint, and `throttled`
    # (the T480 otherwise caps itself at ~half its turbo under load)
    inputs.nixos-hardware.nixosModules.lenovo-thinkpad-t480
    ./disk.nix
    ./hardware-configuration.nix
    ./desktop.nix
    ./keyboard.nix
    ./fingerprint.nix
    # ./llm.nix: facet's on-device Qwen3.5-2B, off since 2026-12-07: facet's
    # router (facet-router, a user service from facet's own module) takes the
    # commands and escalates open questions to im01/gm01 and the cloud (Dave:
    # "do we even need the 2b?", then "yeah this works for me"). Uncomment to
    # bring it back; facet's "lm01" route still knows where it listens.
    ./hyprland.nix
    ../../modules/nixos/base.nix
  ];

  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;
  # The LUKS passphrase prompt is in the initrd; nothing else to configure for
  # it here (disko sets boot.initrd.luks.devices.crypted).

  hardware.enableRedistributableFirmware = true; # iwlwifi, i915 GuC/HuC

  zramSwap.enable = true;
  services.btrfs.autoScrub.enable = true; # monthly

  # Firmware updates (LVFS) and Thunderbolt device authorisation. The
  # controller (JHL6240) works but the BIOS hides its NHI; see `boltctl` and
  # `fwupdmgr get-devices` after changing Config > Thunderbolt 3 in the BIOS.
  services.fwupd.enable = true;
  services.hardware.bolt.enable = true;

  # Networking: networkd does DHCP on both links, iwd only associates (same
  # split as im01). Wi-Fi credentials are entered once on the laptop and kept
  # by iwd in /var/lib/iwd, never in this repo (iwd names the card wlan1 here;
  # `iwctl station list` shows it):
  #   sudo iwctl station wlan1 connect <SSID>
  networking.hostName = "lm01";
  networking.useNetworkd = true;
  networking.wireless.iwd = {
    enable = true;
    settings.General.EnableNetworkConfiguration = false;
  };
  systemd.network.networks."10-wired" = {
    matchConfig.Name = "en*";
    networkConfig.DHCP = "yes";
  };
  systemd.network.networks."20-wireless" = {
    matchConfig.Name = "wl*";
    networkConfig.DHCP = "yes";
    dhcpV4Config.RouteMetric = 2048; # wired (1024) wins when plugged in
    ipv6AcceptRAConfig.RouteMetric = 2048;
  };
  # A laptop is often on one link only; don't hold boot for the other
  systemd.network.wait-online.anyInterface = true;
  networking.firewall.allowedTCPPorts = [ 22 ];

  time.timeZone = "America/New_York";

  # SSH: key-only, as on the other boxes, plus root by the automation key for
  # deploys (dm's sudo asks for authentication here, see below)
  services.openssh = {
    enable = true;
    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "prohibit-password";
      AllowUsers = [
        "dm"
        "root"
      ];
      X11Forwarding = false;
    };
  };

  # Pinned SSH host keys (from https://api.github.com/meta)
  programs.ssh.knownHosts.github = {
    hostNames = [ "github.com" ];
    publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOMqqnkVzrm0SdG6UOoqKLsabgH5C9okWi0dh2l9GKJl";
  };

  users.users.dm = {
    isNormalUser = true;
    extraGroups = [
      "wheel"
      "video"
      "i2c" # ddcutil: external monitor brightness
    ];
    # Login shell (bash, interactive fish): modules/nixos/base.nix
    # 1Password id_ed25519
    openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIE8zyMqlC1LHHWWk0v/wdfaVGYBoZSvD64xaAQZ5dOYh"
      # cm02 automation key (file key, no 1Password approval), from the Mac LAN only, as on gm01
      ''from="172.19.0.0/24" ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIHXho3zeypEdHDMWM11L4Km3AL1Y5wOc3/aonhcfGQPG dm@cm02 automation''
    ];
  };
  # Deploys from cm02 (nixos-rebuild --target-host root@...): the automation key
  # as root, from the Mac LAN only. While dm's sudo was passwordless that key
  # was root already; this keeps it so now that sudo asks.
  users.users.root.openssh.authorizedKeys.keys = [
    ''from="172.19.0.0/24" ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIHXho3zeypEdHDMWM11L4Km3AL1Y5wOc3/aonhcfGQPG dm@cm02 automation''
  ];

  # sudo asks, as on the Macs (Touch ID). In order: over SSH, a key of dm's in
  # the agent forwarded from the Mac (pam_rssh, so 1Password asks for approval
  # there); at the laptop, a finger (./fingerprint.nix); then dm's password.
  security.sudo.wheelNeedsPassword = true;
  security.pam.rssh.enable = true;
  security.pam.services.sudo.rssh = true;

  environment.systemPackages = with pkgs; [
    btrfs-progs
    compsize # what zstd actually saves, per subvolume
    powertop
  ];

  nix.settings = {
    experimental-features = [
      "nix-command"
      "flakes"
    ];
    trusted-users = [ "@wheel" ];
  };
  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 14d";
  };

  system.stateVersion = "26.11";
}
