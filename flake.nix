{
  description = "NixOS flake";
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-parts = {
      url = "github:hercules-ci/flake-parts";
      inputs.nixpkgs-lib.follows = "nixpkgs";
    };
    import-tree.url = "github:denful/import-tree";
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    umbriel = {
      url = "github:noctalia-dev/umbriel";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    noctalia-greeter = {
      url = "github:noctalia-dev/noctalia-greeter";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    zen-browser = {
      url = "github:0xc000022070/zen-browser-flake";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    helium = {
      url = "github:oxcl/nix-flake-helium-browser";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # No nixpkgs.follows: match monstar-nix's pinned nixpkgs so the cache hits.
    monstar.url = "github:Metsker/monstar-nix";
    # No nixpkgs.follows: keep the flake's pin so the claude-code.cachix.org cache hits.
    claude-code.url = "github:sadjow/claude-code-nix";
    # Upstream's own flake: nixpkgs trails opencode releases by weeks, this builds the tag.
    # No nixpkgs.follows either: node_modules has a fixed-output hash made against its pin.
    opencode.url = "github:anomalyco/opencode";
    pi-nix = {
      url = "github:sadjow/pi-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Built from source (no binary cache), so follow our nixpkgs to share the Rust toolchain.
    zapret-rust = {
      url = "github:Sergeydigl3/zapret-discord-youtube-rust";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # No binary cache either, so it follows our nixpkgs too.
    luciole = {
      url = "github:noctalia-dev/luciole";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    agent-skills = {
      url = "github:Kyure-A/agent-skills-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Skill repos for agent-skills, pinned here; `nix flake update <name>` bumps one.
    mattpocock-skills = {
      url = "github:mattpocock/skills";
      flake = false;
    };
    pixijs-skills = {
      url = "github:pixijs/pixijs-skills";
      flake = false;
    };
    karpathy-skills = {
      url = "github:forrestchang/andrej-karpathy-skills";
      flake = false;
    };
    claude-plugins-official = {
      url = "github:anthropics/claude-plugins-official";
      flake = false;
    };
  };

  # Dendritic: every .nix file under modules/ is a flake-parts module, imported automatically.
  outputs = inputs: inputs.flake-parts.lib.mkFlake { inherit inputs; } (inputs.import-tree ./modules);
}
