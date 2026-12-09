{
  description = "macOS system configuration";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";

    # Cluster-facing CLIs pinned to match talos-homelab (talos-gitops
    # talconfig.yaml). Two pins, because Talos and Kubernetes move separately
    # and kubectl must stay within one minor of the cluster.
    # Kubernetes v1.35.x: kubectl. Bump when Kubernetes is upgraded.
    nixpkgs-cluster.url = "github:NixOS/nixpkgs/6ebfbc3";
    # Talos v1.14.x: talosctl. Bump when Talos is upgraded.
    nixpkgs-talos.url = "github:NixOS/nixpkgs/e21fec321d73511849707a7585e4ea155ee4bf40";
    # lm01's newer-than-main builds: facet's Ask router (hosts/lm01/facet-home.nix:
    # the main pin's rustc 1.98.1 can't compile candle-core) and llama.cpp for the
    # on-device model (hosts/lm01/llm.nix, not imported now: the main pin's can't
    # load Qwen3.5). Bump on its own.
    nixpkgs-llm.url = "github:NixOS/nixpkgs/nixpkgs-unstable";

    nix-darwin = {
      url = "github:LnL7/nix-darwin/master";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    determinate.url = "https://flakehub.com/f/DeterminateSystems/determinate/3";

    nixCats.url = "github:BirdeeHub/nixCats-nvim";

    # Fast Nix evaluator (Rust); check-hosts uses it when it's on PATH.
    # Pinned to a release and not following our nixpkgs, so the build is the
    # one in cache.numtide.com (see modules/darwin/base.nix) and nothing compiles.
    iets.url = "github:numtide/iets/v0.3.0";

    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Per-model laptop quirks (lm01: lenovo-thinkpad-t480). Its nixpkgs input
    # only feeds its own checks.
    nixos-hardware = {
      url = "github:NixOS/nixos-hardware";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Game streaming host for gm01. gm01 is built from punktfunk's own nixpkgs
    # so the host and its patched gamescope come from punktfunk's binary cache
    # (built against any other nixpkgs, every update compiles for ~1 h).
    # nix-stable moves only on releases, and only to cached commits.
    punktfunk.url = "git+https://git.unom.io/unom/punktfunk?ref=nix-stable&shallow=1";

    # Dave's own shell for lm01 (hosts/lm01/facet-home.nix). A local path
    # until the repo is on GitHub: `nix flake update facet` after changes.
    facet = {
      url = "path:/Users/dm/src/gh/dvmrry/facet";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Dave's homelab and day CLIs (one contract: --json, exit codes,
    # `describe`), for facet's agent on lm01 (hosts/lm01/medina-tools-home.nix).
    # A local path like facet's: `nix flake update medina-tools` after changes.
    medina-tools = {
      url = "path:/Users/dm/src/gh/dvmrry/medina-tools";
      flake = false;
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      nix-darwin,
      home-manager,
      determinate,
      nixCats,
      ...
    }@inputs:
    {

      # MacBook Air M1 - headless devbox (legacy layout, not yet on modules/)
      darwinConfigurations."cm01" = nix-darwin.lib.darwinSystem {
        system = "aarch64-darwin";
        modules = [
          determinate.darwinModules.default
          ./hosts/cm01/configuration.nix
          home-manager.darwinModules.home-manager
          {
            home-manager.useGlobalPkgs = true;
            home-manager.useUserPackages = true;
            home-manager.extraSpecialArgs = { inherit inputs; };
            home-manager.users.dm = import ./hosts/cm01/home.nix;
          }
        ];
      };

      # Mac Mini M6 - role TBD, so only the shared base for now
      darwinConfigurations."cm02" = nix-darwin.lib.darwinSystem {
        specialArgs = { inherit inputs; };
        modules = [
          determinate.darwinModules.default
          ./modules/darwin/base.nix
          ./hosts/cm02
          home-manager.darwinModules.home-manager
          {
            home-manager.useGlobalPkgs = true;
            home-manager.useUserPackages = true;
            home-manager.extraSpecialArgs = { inherit inputs; };
            # Rename pre-existing dotfiles instead of failing activation
            home-manager.backupFileExtension = "before-hm";
            home-manager.users.dm.imports = [
              ./modules/home/base.nix
              ./hosts/cm02/home.nix
            ];
          }
        ];
      };

      # GMKtec EVO-X2 (Strix Halo) - headless inference box, NixOS
      nixosConfigurations."im01" = nixpkgs.lib.nixosSystem {
        specialArgs = { inherit inputs; };
        modules = [
          ./hosts/im01
          home-manager.nixosModules.home-manager
          {
            home-manager.useGlobalPkgs = true;
            home-manager.useUserPackages = true;
            home-manager.extraSpecialArgs = { inherit inputs; };
            home-manager.backupFileExtension = "before-hm";
            home-manager.users.dm.imports = [ ./modules/home/base.nix ];
          }
        ];
      };

      # ThinkPad T480 - the laptop, NixOS on LUKS + btrfs, river
      nixosConfigurations."lm01" = nixpkgs.lib.nixosSystem {
        specialArgs = { inherit inputs; };
        modules = [
          ./hosts/lm01
          home-manager.nixosModules.home-manager
          {
            home-manager.useGlobalPkgs = true;
            home-manager.useUserPackages = true;
            home-manager.extraSpecialArgs = { inherit inputs; };
            home-manager.backupFileExtension = "before-hm";
            home-manager.users.dm.imports = [
              ./modules/home/base.nix
              # The same everyday CLI kit as cm02
              ./modules/home/dev.nix
              ./modules/home/homelab.nix
              ./modules/home/media.nix
              ./hosts/lm01/home.nix
            ];
          }
        ];
      };

      # Desktop (7800X3D + RTX 4070 Ti Super) - headless-ish gaming box, NixOS.
      # Uses punktfunk's nixpkgs (see the input), not this flake's.
      nixosConfigurations."gm01" = inputs.punktfunk.inputs.nixpkgs.lib.nixosSystem {
        specialArgs = { inherit inputs; };
        modules = [
          inputs.punktfunk.nixosModules.default
          ./hosts/gm01
          home-manager.nixosModules.home-manager
          {
            home-manager.useGlobalPkgs = true;
            home-manager.useUserPackages = true;
            home-manager.extraSpecialArgs = { inherit inputs; };
            home-manager.backupFileExtension = "before-hm";
            home-manager.users.dm.imports = [ ./modules/home/base.nix ];
          }
        ];
      };
    };
}
