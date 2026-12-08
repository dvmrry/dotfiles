# medina-tools (github.com/dvmrry/medina-tools) on lm01: the contract CLIs
# (weather, news, dns, certs, bgp, unifi...) on PATH, run by Bun, and their
# skills in share/medina-tools/skills. facet's agent runs only the commands its
# own allowlist names (facet's Settings.agentTools); Dave uses them from a shell.
#
# Only the tools that need no credential work here: the homelab ones (unifi,
# kube, plex...) want secrets under ~/.config/medina-tools/secrets, which stay
# on cm02 until Dave decides otherwise.
{
  inputs,
  pkgs,
  ...
}:
let
  medina-tools = pkgs.stdenvNoCC.mkDerivation {
    pname = "medina-tools";
    version = "0-unstable";
    src = inputs.medina-tools;
    nativeBuildInputs = [ pkgs.makeWrapper ];
    dontBuild = true;
    installPhase = ''
      mkdir -p $out/share/medina-tools $out/bin
      cp -r bin src skills package.json $out/share/medina-tools/
      for f in $out/share/medina-tools/bin/*; do
        makeWrapper ${pkgs.bun}/bin/bun $out/bin/$(basename $f) --add-flags "$f"
      done
    '';
  };
in
{
  home.packages = [ medina-tools ];

  # Where facet's agent reads a tool's skill (its platform/Tools)
  xdg.dataFile."medina-tools/skills".source = "${medina-tools}/share/medina-tools/skills";

  # Home, as on cm02 (Plymouth Meeting); °C, since Dave likes metric for
  # temperature (mph for speed: facet's agent converts)
  xdg.configFile."medina-tools/weather.json".text = builtins.toJSON {
    lat = 40.10;
    lon = -75.27;
    place = "Plymouth Meeting, PA (19462)";
    units = "metric";
  };
}
