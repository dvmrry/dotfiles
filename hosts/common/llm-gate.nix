# A door from the talos-homelab cluster to an inference box's model, for jobs
# in the cluster (the zscaler-skill KB fixer's GitHub runner: gm01 first, im01
# when gm01's engine is down). The engine stays on loopback as it is: Strata on
# gm01 accepts other binds only with its own API key, which loopback clients
# would then need too, and Halogen on im01 has no key at all, so the key is
# checked here.
#
# Answers, on :8744 with `Authorization: Bearer <key>`:
#   401  no key or the wrong one
#   503  an experiment holds the box: rig writes /run/llm/busy at the start of
#        a run and removes it at the end (a killed run leaves it until a reboot
#        or `sudo rm /run/llm/busy`)
#   502  nothing serves the upstream port (stopped, mid-experiment, or Dave is
#        playing on gm01)
#   else whatever the engine answers
#
# The key is made on the box at the first start and never enters the store:
# /var/lib/llm/gate/key. The cluster's copy is in 1Password (vault talos, item
# talos-gitops-<host>-llm, field credential). Only the Talos nodes may connect
# (Cilium masquerades pod traffic to the node IP): a cluster port, as for the
# exporters (./inference-exporters.nix, which a host importing this needs too).
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.llmGate;
  host = config.networking.hostName;
  port = 8744;
  upstream = "127.0.0.1:${toString cfg.upstreamPort}";
  dir = "/var/lib/llm/gate";
in
{
  options.llmGate.upstreamPort = lib.mkOption {
    type = lib.types.port;
    example = 8731;
    description = "The engine's port on 127.0.0.1 (a podman published port answers there too).";
  };

  config = {
    systemd.services.llm-gate-key = {
      description = "LLM gate key (made once)";
      before = [ "nginx.service" ];
      requiredBy = [ "nginx.service" ];
      path = [ pkgs.coreutils ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
      };
      script = ''
        install -d -m 0750 -o root -g nginx ${dir}
        if [ ! -s ${dir}/key ]; then
          (umask 077; head -c 32 /dev/urandom | od -An -tx1 | tr -d ' \n' > ${dir}/key)
        fi
        # nginx runs as nginx, so it reads its include as that user
        printf '"Bearer %s" 1;\n' "$(cat ${dir}/key)" > ${dir}/key.map
        chown root:nginx ${dir}/key.map
        chmod 0640 ${dir}/key.map
      '';
    };

    services.nginx = {
      enable = true;
      mapHashBucketSize = 128; # "Bearer " + the 64-character key is past the default 64
      appendHttpConfig = ''
        map $http_authorization $llm_gate_key_ok {
          default 0;
          include ${dir}/key.map;
        }
      '';
      virtualHosts.llm-gate = {
        listen = [
          {
            addr = "0.0.0.0";
            inherit port;
          }
        ];
        locations."/".extraConfig = ''
          default_type application/json;
          if ($llm_gate_key_ok = 0) {
            return 401 '{"error":{"type":"unauthorized","message":"${host} LLM gate: missing or wrong key"}}';
          }
          if (-f /run/llm/busy) {
            return 503 '{"error":{"type":"busy","message":"${host} is running an experiment; try later"}}';
          }
          proxy_pass http://${upstream};
          proxy_http_version 1.1;
          # Strata serves loopback Host headers only; it has no key of its own here
          proxy_set_header Host ${upstream};
          proxy_set_header Authorization "";
          proxy_buffering off; # streamed completions
          proxy_read_timeout 30m; # one long generation, queued behind another
          client_max_body_size 64m;
        '';
      };
    };

    inferenceExporters.clusterPorts = [ port ];
  };
}
