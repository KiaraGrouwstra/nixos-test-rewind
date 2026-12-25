{
  description = "NixOS tests in Rewind VM, a deterministic VM";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    { self, nixpkgs }:
    let
      # Rewind VM supports only this system.
      system = "x86_64-linux";
      rewind = self.lib.withPkgs nixpkgs.legacyPackages.${system};
    in
    {
      # `withPkgs pkgs` gives `runTest`, `inRewind`, `storeLayer`, `rewindvm` and `patchedNixpkgs`.
      lib.withPkgs = pkgs: import ./. { inherit pkgs; };

      legacyPackages.${system} = rewind;

      # These run on each builder. The tests themselves are in `legacyPackages`,
      # because each one needs a builder with a specific CPU vendor.
      checks.${system} = nixpkgs.lib.mapAttrs (_: test: (nixpkgs.lib.head test.amd).driver) rewind.tests;

      formatter.${system} = nixpkgs.legacyPackages.${system}.nixfmt;
    };
}
