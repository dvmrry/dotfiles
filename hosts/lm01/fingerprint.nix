# The T480's fingerprint reader: Synaptics/Validity 06cb:009a (57K0 silicon),
# match-on-chip over TLS. Mainline libfprint has no driver for it; this builds
# libfprint from libfprint MR !626 (the "validity" VCSFW driver, hardware-tested
# on the X280's 06cb:009a) for fprintd. Re-enable the reader in the BIOS first
# (Security > I/O Port Access > Fingerprint Reader).
#
# The driver loads per-device blobs at runtime from a data package (generated
# from Python sources, no vendor download). Lenovo's firmware extension isn't
# needed for 009a: the driver skips it and enrolls and verifies without it.
#
# Drop all of this once the driver lands in a libfprint release.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  validityData = pkgs.stdenvNoCC.mkDerivation {
    pname = "libfprint-validity-data";
    version = "0.2.0-unstable-2026-09-25";
    src = pkgs.fetchFromGitLab {
      domain = "gitlab.freedesktop.org";
      owner = "ggiesen";
      repo = "libfprint-validity-data";
      rev = "687c5ea51392582d5bcb1e4fa86eea0832a50c5f";
      hash = "sha256-dqkTzlBvvh+zCrPBhCxUfSgzn2zc+BG4E6A3SLgEK/Q=";
    };
    nativeBuildInputs = [ (pkgs.python3.withPackages (p: [ p.cryptography ])) ];
    buildPhase = "python3 generate_data.py";
    installPhase = "make install PREFIX=$out";
  };

  # MR !626's head, on the author's fork
  libfprint = pkgs.libfprint.overrideAttrs (old: {
    version = "1.94.100-validity-unstable-2026-11-30";
    src = pkgs.fetchFromGitLab {
      domain = "gitlab.freedesktop.org";
      owner = "ggiesen";
      repo = "libfprint";
      rev = "fa2892d9f854a811b1f160c832831858469a01fc";
      hash = "sha256-2rOKGtIMjbJKcQ79gRrjrdRiTehznvhu0JFetw03Hxk=";
    };
    # The driver only searches /usr/share/..., which NixOS doesn't have (the
    # test checks the error names that path)
    postPatch = old.postPatch + ''
      substituteInPlace \
        libfprint/drivers/validity/validity_data.c \
        libfprint/drivers/validity/validity_fwext.c \
        tests/test-validity.c \
        --replace-fail '"/usr/share/libfprint/validity"' '"${validityData}/share/libfprint/validity"'
    '';
  });
in
{
  services.fprintd = {
    enable = true;
    package = (pkgs.fprintd.override { inherit libfprint; }).overrideAttrs {
      # fprintd's tests run against libfprint's virtual devices; this
      # libfprint is a development branch, so don't let them gate the build
      doCheck = false;
    };
  };

  # Where a finger counts: sudo at the laptop (after the forwarded SSH agent,
  # before the password; see ./default.nix) and polkit (1Password's unlock,
  # admin prompts), each waiting 10 s before falling back to the password.
  # The lock screens read the sensor in parallel with their password field
  # (hyprlock itself, ./home.nix; facet through its own two services, below),
  # so their password services stay password only.
  security.pam.services =
    lib.genAttrs [ "sudo" "polkit-1" ] (_: {
      fprintAuth = true;
      rules.auth.fprintd.settings.timeout = 10;
    })
    # fprintd turns fingerprints on for every PAM service by default; these
    # stay password-only. Those left on are root-only tools (useradd,
    # chpasswd, runuser...) or lockers that aren't installed (swaylock...).
    //
      lib.genAttrs
        [
          "login"
          "su"
          "greetd"
          "hyprlock"
          "sshd"
          "passwd"
          "chsh"
          "chfn"
          "systemd-run0"
          "other"
        ]
        (_: {
          fprintAuth = false;
        })
    # facet's lock screen checks both at once, like hyprlock: the password on
    # facet-lock, a finger on facet-lock-finger (only the reader: no password
    # fallback inside it, each try ends after one finger or an hour and facet
    # starts the next). An hour, not 30 s: this driver doesn't release the
    # sensor when a try times out, and it stays dead until fprintd quits, so
    # facet then leaves it alone for 40 s (facet's platform/Unlock.qml).
    // {
      # A wrong password is answered at once: pam_unix's usual 2 s wait made
      # the lock feel slow (Dave 2026-12-06). Login and sudo keep the wait.
      facet-lock = {
        fprintAuth = false;
        nodelay = true;
      };
      facet-lock-finger = {
        fprintAuth = true;
        unixAuth = false;
        rules.auth.fprintd.settings = {
          timeout = 3600;
          max-tries = 1;
        };
      };
    };

  environment.systemPackages = [ config.services.fprintd.package ];
}
