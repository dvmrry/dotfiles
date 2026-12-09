# Game streaming host (Punktfunk), set up like gm01's: no desktop, and each
# client gets its own headless gamescope from dm's lingering user service.
# The module builds the host from this flake's nixpkgs, so unlike gm01, im01
# keeps its own nixpkgs (the host is built here instead of coming from
# punktfunk's cache).
#
# The stream opens the game in ~/Games/xmem (VIctory-xmem with the Strix Halo
# patch, in its podman box); box/play.sh runs it on the stream's display.
{ inputs, ... }:
{
  imports = [ inputs.punktfunk.nixosModules.default ];

  # dm's user services (Punktfunk, PipeWire) run from boot without a login
  users.users.dm.linger = true;

  services.punktfunk.host = {
    enable = true;
    users = [ "dm" ];
    openFirewall = true;
    autoStart = true;
    settings = {
      PUNKTFUNK_COMPOSITOR = "gamescope"; # no session to detect
      PUNKTFUNK_GAMESCOPE_APP = "/home/dm/Games/xmem/box/play.sh";
    };
  };

  # Stream audio. The game talks PulseAudio from its container, through
  # pipewire-pulse's socket in dm's runtime dir.
  services.pipewire = {
    enable = true;
    pulse.enable = true;
  };

  programs.gamescope = {
    enable = true;
    capSysNice = true;
  };

  # Thread priority for dm's headless services, as on gm01: rtkit asks polkit,
  # whose stock rule allows it only inside a logged-in session, and lingering
  # user services run in none.
  security.polkit.extraConfig = ''
    polkit.addRule(function(action, subject) {
      if ((action.id == "org.freedesktop.RealtimeKit1.acquire-high-priority" ||
           action.id == "org.freedesktop.RealtimeKit1.acquire-real-time") &&
          subject.user == "dm") {
        return polkit.Result.YES;
      }
    });
  '';
}
