{
  description = "Lecoo Control Center - daemon and CLI for Lecoo/Emdoor (IT5570/IT5571 EC) laptops";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    rust-overlay = {
      url = "github:oxalica/rust-overlay";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      rust-overlay,
    }:
    let
      inherit (nixpkgs) lib;

      systems = [
        "x86_64-linux"
        "aarch64-linux"
      ];

      # Linux binaries that make up the package. Add a crate name here if a new
      # Linux-facing binary appears in the workspace (gui/telemetry_server are
      # intentionally not part of the daemon package).
      binaryPackages = [
        "lecoo-ec-daemon"
        "lecoo-ctrl"
      ];

      packageFlags = builtins.concatMap (name: [
        "-p"
        name
      ]) binaryPackages;

      perSystem =
        system:
        let
          pkgs = import nixpkgs {
            inherit system;
            overlays = [ rust-overlay.overlays.default ];
          };

          # Use exactly the toolchain requested by rust-toolchain.toml so that
          # `nix build`, `nix develop` and a plain `cargo build` agree.
          rustToolchain = (pkgs.rust-bin.fromRustupToolchainFile ./rust-toolchain.toml).override {
            extensions = [ "rust-src" ];
          };

          rustPlatform = pkgs.makeRustPlatform {
            cargo = rustToolchain;
            rustc = rustToolchain;
          };

          # Take the version from the workspace instead of duplicating it here.
          version = (builtins.fromTOML (builtins.readFile ./Cargo.toml)).workspace.package.version;

          lecoo-control-center = rustPlatform.buildRustPackage {
            pname = "lecoo-control-center";
            inherit version;

            # The flake source only contains git-tracked files, so `target/`
            # and `result` never end up in the build.
            src = self;

            # IMPORTANT: keep this file identical to the one on `main`.
            # Do not regenerate it on this branch: `buildRustPackage` builds
            # offline from this lock file, and a diverging lock file makes
            # every future merge from `main` conflict and/or break the build.
            cargoLock.lockFile = ./Cargo.lock;

            cargoBuildFlags = packageFlags;
            cargoTestFlags = packageFlags;

            nativeBuildInputs = [ pkgs.pkg-config ];

            meta = {
              description = "Daemon and CLI for controlling Lecoo laptop hardware";
              homepage = "https://github.com/LaVashikk/Lecoo-Control-Center";
              license = lib.licenses.mit;
              platforms = systems;
              mainProgram = "lecoo-ctrl";
            };
          };
        in
        {
          packages = {
            default = lecoo-control-center;
            lecoo-control-center = lecoo-control-center;
          };

          devShells.default = pkgs.mkShell {
            packages = [
              rustToolchain
              pkgs.pkg-config
              pkgs.rust-analyzer
            ];

            RUST_SRC_PATH = "${rustToolchain}/lib/rustlib/src/rust/library";
          };

          formatter = pkgs.nixfmt;
        };
    in
    {
      packages = lib.genAttrs systems (system: (perSystem system).packages);
      devShells = lib.genAttrs systems (system: (perSystem system).devShells);
      formatter = lib.genAttrs systems (system: (perSystem system).formatter);

      overlays.default = _final: prev: {
        lecoo-control-center = self.packages.${prev.stdenv.hostPlatform.system}.default;
      };

      nixosModules.default =
        { lib, pkgs, ... }:
        {
          imports = [ ./nixos-module.nix ];

          services.lecoo-control-center.package =
            lib.mkDefault
              self.packages.${pkgs.stdenv.hostPlatform.system}.lecoo-control-center;
        };
    };
}
