---
sidebar_position: 1
title: Product Scripts
---

# Product Scripts

The default way to reach a project's tools. `envy install` writes one small
product script per executable [product](/concepts/specs/products) into the
project's bin directory, so `./bin/cmake` runs the cmake the manifest pins. Each
[project command](./commands.md) gets one too.

On macOS and Linux a product script is a short bash script that hands the call
to envy. Without its handling of symlinks, it comes down to this:

```bash title="bin/cmake"
#!/usr/bin/env bash
# envy-managed schema "10"
set -Eeuo pipefail
ENVY_SCRIPT_DIR=.
case "${BASH_SOURCE[0]}" in */*) ENVY_SCRIPT_DIR="${BASH_SOURCE[0]%/*}" ;; esac
# ...
. "$ENVY_SCRIPT_DIR/envy" bin "cmake" -- "$@"
```

On Windows it is `bin\cmake.exe`. See [On Windows](#on-windows).

The script names a product, not a path. envy resolves the product when the
script runs, so product scripts never go stale. Change a version in the
manifest, run `envy install`, and the same script runs the new tool. The first
call on a fresh machine installs the package.

The schema number on the second line is envy's own, and it is not the manifest's
`@envy schema`. A release that changes the script format bumps it, so the first
`envy install` after that upgrade reports every product script as updated.
Commit the result.

[`envy bin`](/reference/cli/bin) does the work:

- **A command comes first.** If `COMMANDS` declares the name, envy runs the
  [command](./commands.md). Otherwise it runs the product.
- **It installs the tool if needed.** It installs the package that provides the
  product, and that package's dependencies, and nothing else.
- **It runs the tool in the project's activation.** The tool sees the bin
  directory on `PATH`, `ENVY_PROJECT_ROOT`, and every installed package's
  [`ENV`](./package-env.md#product-scripts), whoever calls it. A tool that shells
  out to a sibling product finds it on `PATH`. A caller already in this
  project's activation keeps its environment.
- **stdout belongs to the tool.** envy's own messages, and anything a spec
  prints, go to stderr. A cache hit prints nothing.
- **The exit code is the tool's.** On macOS and Linux envy replaces itself with
  the tool. On Windows it waits for the tool and returns its code.

`bin/envy` is called by path, and it injects `--project` with its own
directory. So the script acts on the project it was written into rather than
on whichever project the caller happens to be standing in. See
[Manifest discovery](/concepts/projects#a-bin-directory-decides-its-own-project).
Nothing in a product script names the project's location. A moved or re-cloned
tree keeps working, and a superproject can restamp a subproject's bin directory
byte for byte.

A symlink to a product script, such as `~/bin/cmake`, does not run, because the
script finds its project from its own location. From envy 0.10.0 the error names
the script to run instead:

```text
ERROR: /Users/you/bin/cmake is a link, which envy can't run: run /Users/you/work/app/bin/cmake, or activate its project
```

A link to the whole bin directory works, and so does a link inside it, such as
`bin/cc` pointing at `bin/clang`.

Two header directives control the bin directory:

| Directive | Effect |
| --- | --- |
| `@envy bin` | Names the directory. |
| `@envy platforms` | Names the OSs it serves: `"posix"`, `"windows"`, or `"all"`. Required by `envy install`. Requires envy 0.9.0. |

Every `envy install` writes product scripts. A product opts out with
[`script = false`](#what-gets-no-script).

## On Windows

From envy 0.9.0, each product script on Windows is `<name>.exe`. Every one is
the same 2 KB program. It passes its own name, command line, and working
directory to `bin\envy.bat`, which runs `envy bin <name>`. envy splits the
command line itself, so cmd never parses an argument.

Because it is an `.exe`, everything that starts programs finds it by bare name.
`CreateProcess`, Ninja, and cmd all run `cmake` as `bin\cmake.exe`. cmd needs
no `call`. The tool gets Ctrl-C, its exit code comes back, and cmd does not
ask "Terminate batch job?".

The program is x64. Windows on ARM64 runs it under emulation, which needs
Windows 11.

## Commit the bin directory

The expected workflow is to check the whole bin directory into the repo:

| File | Written by | On which OSs |
| --- | --- | --- |
| `bin/envy` | `envy init`, restamped by `envy install` | `"posix"`, `"all"` |
| `bin/envy.bat` | same | `"windows"`, `"all"` |
| `bin/cmake`, `bin/ctest`, `bin/configure`, ... | `envy install`, one per `script` product and command | `"posix"`, `"all"` |
| `bin/cmake.exe`, `bin/ctest.exe`, `bin/configure.exe`, ... | same | `"windows"`, `"all"` |

Commit all of them. `@envy platforms` decides which files exist, never the
machine that ran `install`. A macOS run under `"all"` writes the `.exe` files
too, and envy deletes its own files for an OS the directive leaves out. To change
the set, edit the directive and restamp:

```shell-session
$ envy install --sync-only
Removed /Users/you/work/app/bin/envy.bat: its platform is not in '@envy platforms'
deploy: 7 product script(s) (0 created, 0 updated, 7 unchanged, 7 removed)
```

Every machine writes the same bytes, so `envy install --sync-only` followed by
`git diff --exit-code bin/` checks that a committed bin directory is current on
any of them.

The result is that someone clones the repo and runs `./bin/cmake --version` with
nothing installed. The script calls `bin/envy`. That downloads the pinned envy,
which installs cmake, which runs. There is no bootstrap sequence to document and
no setup step to forget.

A wide toolchain produces a lot of these files. A firmware project with a
compiler, a debugger suite, Python, and a formatter set can commit a hundred
product scripts. They are small and they are stable. A diff over them reads as a
summary of what the project's tool surface gained or lost.

### Git settings

Three settings keep a committed bin directory working in every checkout:

- **Do not ignore the `.exe` files.** C and C++ projects often ignore `*.exe`.
  `install` warns when git ignores a shim it creates:

  ```text
  warning: deploy: git ignores bin/cmake.exe, so commits leave Windows checkouts without it; add '!bin/*.exe' to .gitignore
  ```

  Add the exception it names below the `*.exe` rule.
- **Turn off line-ending conversion.** With `core.autocrlf=true`, git rewrites
  the POSIX scripts with CRLF line endings. Mark the directory as untouched,
  which also keeps the `.exe` files binary:

  ```text title=".gitattributes"
  bin/** -text
  ```

- **Keep the executable bit.** `git ls-files --stage bin/envy` should show
  `100755`. Git cannot record the bit from a Windows checkout, so a POSIX script
  added there arrives as `100644`. `envy install` on macOS or Linux restores it,
  which leaves a mode change to commit. `git add --chmod=+x` sets it from
  Windows.

envy writes each file with the line endings its target needs: CRLF for
`envy.bat`, LF for every POSIX script. It renormalizes in both directions, so a
converted file is rewritten on the next stamp. That churn is harmless but noisy:

```shell-session
$ envy install --sync-only
deploy: 14 product script(s) (0 created, 1 updated, 13 unchanged, 0 removed)
```

## What envy owns

Every product and command name is a path in the bin directory that envy owns. On
every `envy install`:

| File in the bin directory | What happens |
| --- | --- |
| envy's, still backed by a product or command | Rewritten if its content changed, otherwise left alone |
| envy's, backed by nothing | Removed by a whole-manifest `envy install` |
| envy's, for an OS `@envy platforms` leaves out | Removed, launchers included |
| Someone else's file at a product's or command's name | Replaced, with a warning |
| A directory at a product's or command's name | Error |
| A `bin/envy` or `bin\envy.bat` that envy did not write | Error |
| Any other file | Left alone |

A file is envy's when a comment in its first three lines carries the
`envy-managed` marker. A `.exe` carries it in its header.

A query such as `envy install envy.cmake@r0` only adds product scripts. Pruning
needs the whole graph, so only a run with no queries removes anything.

A hand-written `bin\cmake.bat` or `bin\cmake.cmd` is not at a product's name, so
envy leaves it alone. It stops running, though, because Windows runs
`cmake.exe` first. `install` says so when it creates the `.exe`:

```text
warning: deploy: /Users/you/work/app/bin/cmake.bat no longer runs: cmake.exe runs first; give its work to COMMANDS["cmake"]
```

## Your own logic behind a name

A name sometimes needs more than one tool, or a step before the tool runs. Put
that logic in the manifest as a [command](./commands.md), and envy writes the
product script for it:

```lua title="envy.lua"
COMMANDS = {
  build = {
    install = true,
    run = { "{{python3}}", envy.path.join(envy.PROJECT_ROOT, "scripts", "build.py"),
            "--cmake={{cmake}}", "--ninja={{ninja}}", "--" },
  },
}
```

`bin/build` installs the whole project, so a stale checkout repairs itself
before the build runs. Then it passes three products to a project script, with
the caller's arguments after `--`. The same entry works on every OS, since the
`.exe` and the POSIX script both run `envy bin build`.

## Names

A product key or command name becomes a file in the bin directory of every OS
the project serves. So a name with a product script:

- Uses printable ASCII, with no whitespace, quotes, backticks, braces, or
  `$ % \ !`.
- Does not start with `-`.
- Has none of `/ : < > | ? *`.
- Is not a Windows device name: `con`, `prn`, `aux`, `nul`, `com0` to `com9`, or
  `lpt0` to `lpt9`, with or without an extension.
- Does not end in `.`, `.exe`, or `.bat`.
- Is not `envy`, `envy.lua`, or `bash`, in any case. Every POSIX script starts
  through `bash` on `PATH`, so declare a bash product with `script = false` and
  run it as `{{bash}}`.
- Does not start with `.envy-tmp-`.
- Does not differ from another name in the bin directory only by case.

A product with `script = false` writes no file, so only the first rule applies
to it.

## In builds

From envy 0.9.0, a package's build phases find product scripts by bare name too.
envy puts the bin directory on the phase's `PATH`, behind the dependencies'
[`ENV`](./package-env.md#in-builds). A Makefile that calls `ninja` then runs the
ninja the manifest pins.

A product script inside a phase runs what [`{{ninja}}`](/concepts/specs/products)
would, in the phase's environment. It installs nothing and applies no
activation. A name the phase may not use, such as a product outside its
dependencies, is whatever `PATH` holds past the bin directory. So is a name that
only `COMMANDS` declares.

This needs `@envy platforms` and the envy that `@envy version` pins. Spec
fetches and SETUP pairs never get the bin directory.

A build that records where it found a tool records the bin directory. Pass that
build the product's path instead, such as `-DCMAKE_MAKE_PROGRAM={{ninja}}`.

## What gets no script

Products declared `script = false` get no product script. A header path, a
library file, and a data directory are not things to execute. Consumers ask
[`envy product <name>`](/reference/cli/product) or `envy.product(name)` for the
value instead. See [Products](/concepts/specs/products).

## See also

- [`envy install`](/reference/cli/install) for writing and pruning the bin directory.
- [`envy bin`](/reference/cli/bin) for what each product script runs.
- [Project Commands](./commands.md) for names with your own logic.
- [Shell Hooks](./shell-hooks.md) and [`envy run`](./envy-run.md), which put the bin directory on `PATH`.
- [Starting a Project](/guides/new-project) for what else to commit.
