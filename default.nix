# NixOS tests in Rewind VM. Use this file directly, or through `flake.nix`.
{
  pkgs ? import (import ./nixpkgs.nix) { },
  # The Nixpkgs source that has the NixOS modules and the test framework.
  nixpkgs ? pkgs.path,
}:
let
  inherit (pkgs) lib;

  # `pkgs.rewindvm` with the functions of `rewindvm-lib.nix` in `lib`.
  # The derivation is the same as that of `pkgs.rewindvm`.
  rewindvm = pkgs.rewindvm.overrideAttrs (
    finalAttrs: prevAttrs: {
      passthru = prevAttrs.passthru // {
        lib = pkgs.callPackage ./rewindvm-lib.nix {
          inherit (finalAttrs) src;
          rewindvm = finalAttrs.finalPackage;
        };
      };
    }
  );

  # Nixpkgs with test option `rewindvms`. Its evaluation needs import from derivation.
  patchedNixpkgs = pkgs.applyPatches {
    name = "nixpkgs-rewindvms";
    src = nixpkgs;
    patches = [ ./patches/nixos-lib.patch ];
  };

  # Only the tests of `runTest` get the patched test driver.
  hostPkgs = pkgs.extend (
    final: _: {
      inherit rewindvm;
      nixos-test-driver = final.python3Packages.callPackage "${patchedNixpkgs}/nixos/lib/test-driver" {
        # The same arguments as in `pkgs/top-level/all-packages.nix`.
        imagemagick_light = final.imagemagick_light.override { inherit (final) libtiff; };
        tesseract4 = final.tesseract4.override { enableLanguages = [ "eng" ]; };
        inherit (final) systemd;
      };
    }
  );

  # `pkgs.testers.runNixOSTest` with test option `rewindvms`.
  runTest =
    module:
    (import "${patchedNixpkgs}/nixos/lib" { inherit lib; }).runTest {
      _file = "nixos-test-rewind";
      imports = [ (lib.setDefaultModuleLocation "the argument of `runTest`" module) ];
      inherit hostPkgs;
      node.pkgs = pkgs;
    };
in
{
  inherit rewindvm patchedNixpkgs runTest;
  inherit (rewindvm.lib) inRewind storeLayer;

  tests = {
    rewind = runTest ./tests/rewind.nix;
    rewind-containers = runTest ./tests/rewind-containers.nix;
    rewind-miniflux = runTest ./tests/rewind-miniflux.nix;
  };
}
