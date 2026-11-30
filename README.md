# qemu-hawaii-passthrough

The tactical QEMU for the Hawaii command-processor campaign ([plan/0010], [call/0021]). It is a
patch series over the pinned upstream release, not a fork, and it is not prepared for upstream
while the mission runs.

[plan/0010]: https://github.com/connollydavid/agentic-winxp-x64-r290x/blob/main/plan/0010-hawaii-cp-passthrough/README.md
[call/0021]: https://github.com/connollydavid/agentic-winxp-x64-r290x/blob/main/call/0021-the-qemu-change-is-a-tactical-patch-series.md

## What the series does

| Patch | Kind | What it adds |
|---|---|---|
| `0001` | instrument | The AMD CIK reset decision as a pure function (`hw/vfio/vfio-radeon-reset.h`), the SMC probe's raw `clk`/`pc` values in a trace, the action the quirk chose, the reset capabilities at realize, and the rung that completed each reset. No behaviour change. |
| `0002` | switch | Two `x-` properties, off by default: `x-no-bus-reset` skips the bus-reset fallthrough after the device reset fails, and `x-radeon-force-config-reset` runs the CIK config reset even when the SMC is stopped. |

The fix patch comes after the separation boots, on the evidence those boots produce.

## Build and check

`build.sh` fetches and verifies `qemu-11.1.3.tar.xz`, unpacks it into a scratch git repository,
applies `series/*.patch` with `git am`, configures the one target the rig uses, and installs under
`build/` so the binary finds its own data files. Every digest it reads or produces lands in
`MANIFEST.tsv`.

```sh
./build.sh          # the patched build, recorded
./build.sh --par    # the unpatched parity build, under build-par/
./build.sh --check  # build/bin/qemu-system-x86_64 matches the recorded digest
./build.sh --test   # the decision-table test against the patched source
```

The recorded toolchain is the image named in `.host-software`; the build runs inside it, mounted at
`/src`. The upstream tarball's sha256 is recorded, and a mismatch refuses the build.

## The decision-table test

`tests/test-reset-decide.c` pins the function the quirk now calls: a working kernel reset defers, a
stopped SMC blocks the config reset unless the experiment forces it, and the probe's two values
decode the way `ci_smc.c` does. It compiles against the patched tree's header, so a rebase that
changes the decision cannot pass silently.
