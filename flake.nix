{
  description = "My systems";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    # nixpkgs 26.11+ dropped x86_64-darwin; pin 2018 MBP to last supported stable branch.
    # nix-darwin master enforces nixpkgs version match, so we need paired stable branches for both.
    # Permanent, unlike the other pins here: upstream is not bringing x86_64-darwin back, so there
    # is no trigger to drop this. It ends when the 2018 MBP is retired or moved to x86_64-linux.
    # Until then that host is frozen on 26.05 and stops getting updates once the branch goes EOL.
    nixpkgs-x86-darwin.url = "github:nixos/nixpkgs/nixpkgs-26.05-darwin";
    nix-darwin = {
      url = "github:LnL7/nix-darwin/master";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nix-darwin-x86 = {
      url = "github:LnL7/nix-darwin/nix-darwin-26.05";
      inputs.nixpkgs.follows = "nixpkgs-x86-darwin";
    };
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    home-manager-x86 = {
      url = "github:nix-community/home-manager/release-26.05";
      inputs.nixpkgs.follows = "nixpkgs-x86-darwin";
    };

    # WORKAROUND: nixpkgs marks fabric broken with invoke >= 3 (fabric/fabric#2376), which
    # breaks azure-cli's evaluation. Pinned to the last revision the 2023 MBP applied, so az
    # comes from the binary cache. Drop once https://github.com/NixOS/nixpkgs/issues/575989 is fixed.
    nixpkgs-azure.url = "github:nixos/nixpkgs/fe13242281a67641c0102cdb1087f0ebe586c7df";

    # WORKAROUND: zig 0.16.0, which herdr builds with, fails to compile on aarch64-darwin
    # (-Wincompatible-pointer-types in zig2.c), so herdr is not in the binary cache. Pinned to
    # the last revision the 2023 MBP applied. Drop once herdr on nixpkgs-unstable is cached for aarch64-darwin.
    nixpkgs-herdr.url = "github:nixos/nixpkgs/23bf3288d87fd6d46b0f2ef6e7050b770839f5d6";

    nix-homebrew.url = "github:zhaofengli/nix-homebrew";
    # brew 7.0.15 (nix-homebrew's own pin) fails every post-install step, because it creates $HOMEBREW_PREFIX/libexec as the user in nix-homebrew's root-owned prefix (Homebrew/brew#24685).
    # Drop once nix-homebrew's brew-src is at least 7.0.16.
    nix-homebrew.inputs.brew-src.url = "github:Homebrew/brew/7.0.19";

    homebrew-core = {
      url = "github:homebrew/homebrew-core";
      flake = false;
    };
    homebrew-cask = {
      url = "github:homebrew/homebrew-cask";
      flake = false;
    };
    homebrew-bundle = {
      url = "github:homebrew/homebrew-bundle";
      flake = false;
    };

    homebrew-gascity = {
      url = "github:gastownhall/homebrew-gascity";
      flake = false;
    };

    homebrew-circleci = {
      url = "github:circleci-public/homebrew-circleci";
      flake = false;
    };
  };

  outputs = { nixpkgs, nixpkgs-x86-darwin, nix-darwin, nix-darwin-x86, home-manager, home-manager-x86, nix-homebrew, homebrew-core, homebrew-cask, homebrew-bundle, homebrew-gascity, homebrew-circleci, ... }@inputs: {
    darwinConfigurations = {
      "Cyrils-2018-MacBook-Pro" = import ./hosts/2018-macbook-pro {
        inherit inputs nix-homebrew homebrew-core homebrew-cask homebrew-bundle;
        nixpkgs = nixpkgs-x86-darwin;
        nix-darwin = nix-darwin-x86;
        home-manager = home-manager-x86;
      };
      "Cyrils-MacBook-Pro" = import ./hosts/2023-macbook-pro { inherit inputs nix-darwin home-manager nix-homebrew homebrew-core homebrew-cask homebrew-bundle homebrew-gascity homebrew-circleci; };
    };

    nixosConfigurations = {
      home-server = import ./hosts/home-server { inherit inputs nixpkgs home-manager; };
    };

    checks = nixpkgs.lib.genAttrs [ "aarch64-darwin" "x86_64-darwin" "x86_64-linux" ] (system:
      import ./hosts/shared/tests {
        pkgs = (if system == "x86_64-darwin" then nixpkgs-x86-darwin else nixpkgs).legacyPackages.${system};
      }
    );
  };
}
