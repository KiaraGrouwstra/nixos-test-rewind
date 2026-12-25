# nixos-test-rewind

Run [NixOS tests](https://nixos.org/manual/nixos/unstable/#sec-nixos-tests) in [Rewind VM](https://github.com/fzakaria/rewindvm), a deterministic VM.
Each run of a test with the same settings gives the same result, so a test that fails because of a race fails each time.

This is the content of [nixpkgs PR 606353](https://github.com/NixOS/nixpkgs/pull/606353), for use with a Nixpkgs that does not have it.

## Usage

With flakes:

```nix
{
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  inputs.nixos-test-rewind.url = "github:KiaraGrouwstra/nixos-test-rewind";
  inputs.nixos-test-rewind.inputs.nixpkgs.follows = "nixpkgs";

  outputs = { nixpkgs, nixos-test-rewind, ... }: {
    legacyPackages.x86_64-linux.my-test =
      (nixos-test-rewind.lib.withPkgs nixpkgs.legacyPackages.x86_64-linux).runTest ./my-test.nix;
  };
}
```

Without flakes, where `nixos-test-rewind` is the source of this repository, for example from `npins` or `fetchTarball`:

```nix
{ pkgs, nixos-test-rewind }:
(import nixos-test-rewind { inherit pkgs; }).runTest ./my-test.nix
```

`pkgs` is optional. The default is the Nixpkgs in `flake.lock`.

The test, `my-test.nix`:

```nix
{
  name = "my-test";
  rewindvms.machine = {
    services.openssh.enable = true;
  };
  testScript = ''
    machine.wait_for_unit("sshd.service")
  '';
}
```

To run the test, build its attribute `<vendor>.<seed>`. `<vendor>` is the CPU vendor of the builder, `amd` or `intel`, and `<seed>` is a number from 0 to 16.
These attributes are lists, so select the seed with `builtins.elemAt` in Nix code:

```ShellSession
$ nix-build -A my-test.intel.0
$ nix-build -A tests.rewind.intel.0 # in this repository
```

## API

`lib.withPkgs pkgs` of the flake and `import ./. { inherit pkgs; }` give the same attributes:

- `runTest`: `pkgs.testers.runNixOSTest` with test options `rewindvms` and `rewind`. `patches/nixos-lib.patch` contains the option descriptions.
- `inRewind`: builds a derivation in Rewind VM, for example `inRewind { cpuVendor = "intel"; epoch = 1790985600; } pkgs.hello`. `rewindvm-lib.nix` describes the arguments.
- `storeLayer`: packs store paths into a layer, for reuse between runs.
- `rewindvm`: `pkgs.rewindvm` with the two functions above in `lib`.
- `patchedNixpkgs`: the Nixpkgs source with the patch.
- `tests`: the tests in `tests/`.

`runTest` patches the source of `pkgs` with `patches/nixos-lib.patch`, thus it needs import from derivation. `inRewind` and `storeLayer` do not.
`pkgs` must contain `rewindvm`. The patch is made for `nixos-unstable`, and can fail to apply to other versions.

## Builder setup

A builder must be `x86_64-linux` with `/dev/kvm`, and have the system features `kvm` and `rewind-<vendor>`. On NixOS:

```nix
{ nix.settings.extra-system-features = [ "rewind-intel" ]; }
```

The feature is only a label that selects the builder. The builder does not need Rewind VM installed or running.

`runTest` uses `clock = "exits"` by default, and needs no other setup.
With `clock = "branches"`, the default of `inRewind`, Rewind VM reads the performance counters of the builder in `/sys`.
The `sandbox-paths` of the builder then need `/sys/bus/event_source` and the `/sys/devices/<pmu>` directories it links to. The `programs.rewind.enable` option of [Rewind VM's own NixOS module](https://github.com/fzakaria/rewindvm/blob/main/nix/module.nix) adds these.
An AMD Zen builder also needs the option `programs.rewind.amdBranchCounterWorkaround`. See [Rewind VM's documentation of the clocks](https://rewindvm.dev/counter-time.html).

## Limitations

- A test can have one machine in `rewindvms`, and no `nodes`. The `containers` of the test run in the same VM.
- The machine runs the kernel of Rewind VM. `boot.kernelPackages` and `boot.kernelModules` have no effect.
- The VM has one vCPU. A program that spins while it awaits other threads hangs the test. With `clock = "exits"`, a program that spins until a time passes also hangs the test.
