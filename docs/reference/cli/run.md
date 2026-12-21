---
sidebar_position: 7
title: envy run
---

# `envy run`

Run one command with the project's tools on `PATH`. Use it where no shell hook
runs: CI steps, Makefiles, git hooks, and scripts that call several tools.

`run` gives the child process three things:

- The project's bin directory on `PATH`, so the child calls the project's
  [product scripts](/concepts/environment/product-scripts),
  [commands](/concepts/environment/commands), and `envy` itself by name,
  however deeply nested.
- `ENVY_PROJECT_ROOT`, pointing at the manifest's directory, so a script never
  has to compute where the project is.
- The envy version the manifest pins, because `run` re-execs first.

Each tool installs the first time the child calls it. A script that needs a path
rather than a program asks envy: `envy product cmake` for a file,
`envy package <identity>` for a tree. Nothing is left behind in your shell.

Everything after `run` belongs to your command, and your command's exit status
becomes envy's. On POSIX envy `exec`s the child, so there is no extra process in
the tree. On Windows it spawns, waits, and forwards the code.

## Usage

```
envy run [--activate] [--] <command> [args...]
envy run [--activate] <interpreter> -- <script-path> [args...]
```

## Behavior

| Aspect | Detail |
| --- | --- |
| `PATH` | The manifest's `@envy bin` directory, prepended. A missing `@envy bin`, or a bin directory that does not exist, is an error. |
| `ENVY_PROJECT_ROOT` | The governing manifest's directory. |
| Other variables | Passed through unchanged, unless `--activate` is given. Packages' `ENV` applies only under `--activate`. |
| Discovery | Anchored at the script's directory in `<interpreter> -- <script-path>`, else at the first argument's directory if that argument is an existing file, otherwise at the current directory. A global `--project <dir>` outranks all three. |
| `--` | Only a `--` right after the program anchors on the script that follows it, and envy drops it. A `--` right after `run` ends envy's own options, and the rest runs as written. Any other `--` is the program's. Requires envy 0.9.2. |
| `--activate` | Run in the project's activated environment, the one [`envy activate`](./activate.md) would load: every installed package's [`ENV`](/concepts/environment/package-env) as well as `PATH` and `ENVY_PROJECT_ROOT`. An environment that already holds this project's current activation passes through unchanged. Any other activation is undone first. Requires envy 0.6.0. |
| Other flags | None. `envy run --verbose make` passes `--verbose` to `make`, and so does anything after the command, so `--activate` goes right after `run`. [Global flags](./index.md#global-flags) go before `run`. |
| Tracing | `run` emits no `manifest_resolved` event: it replaces its own process with the child before the trace drains. What it resolved is visible in the child's `PATH`. |
| Installs | Nothing directly. Whatever the child asks envy for is installed then. |
| Exit code | Whatever the child returned. |

## Examples

### To run a build script that calls the project's tools

```bash title="scripts/build.sh"
#!/usr/bin/env bash
set -euo pipefail
cmake -G Ninja -S "$ENVY_PROJECT_ROOT" -B build
cmake --build build
```

```bash
envy run ./scripts/build.sh
```

`cmake` and `ninja` are product scripts in the bin directory, so the script
finds them on `PATH`. Each installs the first time the script calls it, and the
script behaves the same for every developer and in CI.

### To let a build system resolve its own tools

```makefile title="Makefile"
CC  := $(shell envy product arm-none-eabi-gcc)
GEN := $(shell envy product protoc)
```

```bash
envy run make -j
```

`PATH` and `ENVY_PROJECT_ROOT` are inherited by the whole process subtree, so
sub-makes and anything they shell out to can call `envy` too.

### To run a repo script that must resolve its own project

```bash
envy run ~/work/firmware/scripts/flash.sh
envy run python3 -- ~/work/app/tools/codegen.py --out generated/
```

Discovery starts from the script's directory rather than yours. A script that
runs directly is the first argument. A script that runs through an interpreter
follows `--`. The error message points at this if a bare `envy run` fails to
find a manifest.

### To make a script find its project from anywhere

```python title="tools/codegen.py"
#!/usr/bin/env -S envy run python3 --
import os
print(os.environ["ENVY_PROJECT_ROOT"])
```

`./tools/codegen.py --out generated/` becomes
`envy run python3 -- ./tools/codegen.py --out generated/`, so the script runs
under the project's pinned `python3` whatever the working directory. It needs
`envy` on `PATH`, as in an activated shell, and `env -S` (macOS, and GNU
coreutils 8.30 or later). Put no flags between the interpreter and `--`:
`python3 -u --` still runs, but anchors on the working directory instead of the
script.

### To invoke a tool directly, without writing a script

```bash
envy run python3 tools/codegen.py --out generated/
```

`python3` is the product script in the bin directory, so this runs the
interpreter the manifest pins.

### To pass flags that would otherwise look like envy's

```bash
envy run cmake --version         # --version goes to cmake
envy --verbose run cmake --build build
envy run cargo test -- --nocapture   # the -- is cargo's
```

From envy 0.9.2, only a `--` right after the program is envy's. This one is
cargo's.

### To run the same thing on Windows

```powershell
bin\envy.bat run .\scripts\build.ps1
```

envy has no `execvp` there, so it spawns the child, waits, and forwards its exit
code. The observable behavior is identical, with one extra process in the tree
while it runs.

### To run a tool that needs its package's variables

```bash
envy run --activate cargo build --release
```

`--activate` applies every installed package's `ENV`, so cargo sees the
`CARGO_HOME` and `RUSTUP_HOME` its spec declares. A plain `envy run` passes your
environment through with only the bin directory added. Packages that are not
installed are skipped, as `envy activate` does.

### To get an interactive shell with the project active

```bash
envy run "$SHELL"
```

A subshell where `envy` resolves to the pinned version and the project root is
already set. `envy run --activate "$SHELL"` also applies the packages'
variables. Exit it and your environment is untouched. The persistent
alternative is [shell integration](/getting-started/shell-integration).

### To propagate exit codes in CI

```bash
envy run ./scripts/test.sh || exit $?
```

The child's status passes straight through, so no `if` wrapper is needed to
avoid swallowing failures.

## See also

- [`envy run` (concepts)](/concepts/environment/envy-run) for how it compares to product scripts and hooks.
- [`envy product`](./product.md) for what your scripts call to resolve a tool.
- [Product Scripts](/concepts/environment/product-scripts) for the scripts `run` puts on `PATH`.
- [Shell Integration](/getting-started/shell-integration) for the other alternative.
