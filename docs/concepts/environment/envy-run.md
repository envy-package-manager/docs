---
sidebar_position: 3
title: envy run
---

# `envy run`

One-shot activation. `envy run <command>` runs one command with the project's bin
directory on `PATH` and `ENVY_PROJECT_ROOT` set, then gets out of the way.

It is the third way to reach a project's tools, alongside
[product scripts](./product-scripts.md) and [shell hooks](./shell-hooks.md), and
the only one that needs no prior setup of any kind. Nothing is committed for it,
and nothing is configured in your profile.

## The shape

```bash
envy run make -j
envy run ./scripts/build.sh --release
envy run "$SHELL"
```

Everything after `run` belongs to your command. envy stops parsing there, so
flags that look like envy's are passed through:

```bash
envy run cmake --version        # --version goes to cmake
envy --verbose run cmake --build build   # global flags go before `run`
```

Your command's exit status becomes envy's, with no translation. On POSIX envy
`exec`s the child, so there is not even an extra process in the tree.

## What the child gets

| | |
| --- | --- |
| `PATH` | The manifest's `@envy bin` directory, prepended. |
| `ENVY_PROJECT_ROOT` | The governing manifest's directory. |
| envy version | The one the manifest pins, because `run` re-execs first. |

`PATH` uses the platform's separator, `:` on macOS and Linux and `;` on Windows,
and the bin directory always lands first.

That list is short on purpose. `run` installs nothing itself and writes nothing
to the bin directory. The bin directory already holds the project's
[product scripts](./product-scripts.md) and [commands](./commands.md), so the
child calls tools by name and each one installs on first use. `envy run make -j`
lets a Makefile call `cmake` and `ninja` directly.

`envy` is on `PATH` too, and `ENVY_PROJECT_ROOT` says where the project is. A
script that needs a tool's path rather than the tool asks envy for it:

```bash title="scripts/build.sh"
#!/usr/bin/env bash
set -euo pipefail
cmake -G Ninja -DCMAKE_MAKE_PROGRAM="$(envy product ninja)" -S "$ENVY_PROJECT_ROOT" -B build
cmake --build build
```

```bash
envy run ./scripts/build.sh
```

## `--activate`

From envy 0.6.0, `envy run --activate <command>` gives the child the project's
full activated environment, the one an activated shell has. That adds every
installed package's [`ENV`](./package-env.md) to the bin directory and
`ENVY_PROJECT_ROOT`:

```bash
envy run --activate cargo build --release
```

Use it in CI and scripts for tools that read variables, such as a toolchain that
needs `CARGO_HOME` or `JAVA_HOME`. The flag goes right after `run`, since
everything after the command belongs to the command. A shell that already holds
this project's activation passes through unchanged.

From envy 0.8.0, a [product script](./product-scripts.md) runs its tool in the
activation on its own, so `./bin/cargo build` needs no flag. `--activate` is for
commands that are not products, such as a script that calls several tools.

## Anchoring

Which project you get is [discovery](/concepts/projects#manifest-discovery), with
two additions. If the first argument is an existing file, discovery starts from
that file's directory rather than from your working directory:

```bash
cd ~
envy run ~/work/firmware/scripts/build.sh    # firmware's project, not $HOME's
```

For a script that runs through an interpreter, put `--` between the two. envy
starts discovery from the script's directory and drops the `--`:

```bash
envy run python3 -- ~/work/app/tools/codegen.py --out generated/
```

That is the command a `#!/usr/bin/env -S envy run python3 --` first line
produces, so such a script runs in its own project from any directory. It needs
`envy` on `PATH`, as in an activated shell. Windows does not read the line.

From envy 0.9.2, only a `--` right after the program means this. A later `--`
belongs to the program, so `envy run cargo test -- --nocapture` passes it to
cargo. A `--` right after `run` ends envy's own options, and the rest runs as
written.

If a bare `envy run` cannot find a manifest, the error suggests `--` for
this reason.

## Where it fits

`run` is the right answer wherever a login shell and its hooks do not exist:

- **CI steps.** One line, no setup action, and the exit code propagates.
- **Makefiles and build scripts.** `$(shell envy product cmake)` also works, but
  `envy run` covers a whole script at once.
- **Git hooks.** A `pre-commit` that runs the project's formatter.
- **Editor task runners**, which usually spawn a non-login shell.

```bash
envy run ./scripts/test.sh || exit $?
```

## Requirements and failure modes

- `@envy bin` must be present, and the directory must exist. Both are errors
  rather than warnings, since `run` has nothing to put on `PATH` otherwise.
- Windows has no `execvp`, so envy spawns the child, waits, and forwards the
  code. Observable behavior is identical, with one extra process while it runs.
- On Windows the child can be a `.exe` or a `.bat` file, named without its
  extension. `envy run cmake` finds `bin\cmake.exe`, so `envy run <product>`
  works the same way on both platforms.

## See also

- [`envy run`](../../reference/cli/run.md) for the full CLI reference.
- [Product Scripts](./product-scripts.md) and [Shell Hooks](./shell-hooks.md) for the other two activation paths.
- [Package Environment](./package-env.md) for what `--activate` adds.
- [`envy product`](../../reference/cli/product.md) for what your scripts call.
- [`envy bin`](../../reference/cli/bin.md) for running one product or command by name.
