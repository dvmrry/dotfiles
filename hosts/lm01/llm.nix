# facet's on-device model on lm01: Qwen3.5-2B (Q8_0) under llama.cpp's
# NOT IMPORTED since 2026-12-07 (see default.nix): kept to bring it back.
#
# llama-server, on 127.0.0.1:8740 (facet's "lm01" route, state/Routes).
#
# The LocaLLM session's bench 2026-12-07 (facet's own prompt and 55 tools,
# scripts/agent-eval) first picked Qwen3.5-0.8B (Dave: "0.8B seems like the
# winner"): 7/9, 1-2 s a question. It kept missing "look this up" questions
# (scores, news), and sending it fewer tools didn't help (scripts/agent-eval
# --pick), so Dave chose to try the 2B ("Try the 2B"): 8/9 in the bench, 2-3 s
# a question, ~2 GB of RAM. Qwen3.5-4B scored 9/9 but took 6-8 s a question
# on the i7-8550U.
#
# Resident on purpose: the prompt cache is what makes it fast. The first
# question after a start reads facet's whole prompt (~4.4K tokens, ~60 s);
# after that only the new tokens are read. One request at a time (-np 1);
# niced so the desktop stays first in line for the CPU.
#
# llama.cpp comes from its own nixpkgs pin (flake input nixpkgs-llm): the main
# pin's llama-cpp (0.5.0) is too old for Qwen3.5.
{ pkgs, inputs, ... }:
let
  llm = inputs.nixpkgs-llm.legacyPackages.${pkgs.stdenv.hostPlatform.system};

  model = pkgs.fetchurl {
    name = "Qwen3.5-2B-Q8_0.gguf";
    url = "https://huggingface.co/unsloth/Qwen3.5-2B-GGUF/resolve/main/Qwen3.5-2B-Q8_0.gguf";
    hash = "sha256-GwSsuoJIF1VPTOI2ObyElf9wRTuPywR5AMcxUhAh8sE=";
  };
in
{
  systemd.services.llama-local = {
    description = "llama.cpp: facet's on-device model (Qwen3.5-2B)";
    wantedBy = [ "multi-user.target" ];
    after = [ "network.target" ];
    serviceConfig = {
      # Qwen's recommended non-thinking sampling (temp 0 scored the same)
      ExecStart = builtins.concatStringsSep " " [
        "${llm.llama-cpp}/bin/llama-server"
        "-m ${model}"
        "--alias qwen3.5-2b"
        "-c 8192 -t 4 -np 1"
        "--host 127.0.0.1 --port 8740"
        "--temp 1.0 --top-p 1.0 --top-k 20 --min-p 0 --presence-penalty 2.0"
        "--reasoning off"
      ];
      DynamicUser = true;
      Nice = 10;
      IOSchedulingClass = "idle";
      Restart = "on-failure";
      RestartSec = 5;
      # It reads its model and answers on loopback; nothing else
      ProtectSystem = "strict";
      ProtectHome = true;
      PrivateTmp = true;
      NoNewPrivileges = true;
      RestrictAddressFamilies = [
        "AF_INET"
        "AF_INET6"
        "AF_UNIX"
      ];
    };
  };
}
