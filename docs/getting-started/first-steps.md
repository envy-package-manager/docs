---
sidebar_position: 2
title: First Steps
---

# First Steps

A tour from a fresh clone to running project tools, and then the commands worth
knowing.

:::note[How examples are written]

Examples throughout this manual call tools by bare name, `envy install` and
`cmake --version`, which assumes the [shell hook](./shell-integration.md) is
installed. The hook puts the project's bin directory on `PATH` while you are
inside the project.

Without the hook, every one of those commands still works with the bin directory
in front: `./bin/envy install` and `./bin/cmake --version` on macOS and Linux,
`bin\envy.bat install` and `bin\cmake --version` on Windows. That is the form CI
jobs use, since no interactive shell is involved.

:::

## Run a tool

In a project that is already set up, there is nothing to do first:

```shell-session
$ git clone https://github.com/acme/firmware && cd firmware
$ cmake --version
[envy.cmake@r0] installed (8.2s)
cmake version 4.4.0
```

That one line of install output is the whole setup. `bin/cmake` is a committed
product script. It handed the call to `bin/envy`, which downloaded the pinned
envy, and envy installed cmake and ran it. The second call prints only cmake's
own output.

Only what that tool needed was installed, not the whole manifest. See
[Installation](./installation.md).

## Install everything at once

When on-demand is not what you want, `install` installs the whole manifest:

```shell-session
$ envy install
[envy.cmake@r0] installed (8.2s)
[envy.ninja@r0] installed (1.1s)
[envy.python@r1] installed (31.4s)
```

One line per package. Reach for it after editing the manifest, before going
offline, and as the first step of every build. A parallel build that installs
tools on demand mixes their install output into the build log. Installing first
keeps that output out of the build log. See [Install before the build
starts](../guides/integrations/build-systems.md#install-before-the-build-starts).

`install` also keeps the bin directory current. When a manifest edit adds,
removes, or renames a product, it writes or prunes the product scripts before
installing, and adds a summary line:

```shell-session
$ envy install
deploy: 12 product script(s) (1 created, 0 updated, 11 unchanged, 0 removed)
```

It is idempotent and incremental. Run it a second time and it prints nothing:

```shell-session
$ envy install
$
```

That means it succeeded. A package prints a line only if it did something, and
the `deploy:` summary appears only when a product script was written or pruned, so
a project that is already correct has nothing to report. Redirect the output to a
file and every package prints its outcome again, which is what keeps CI logs
complete. See [a run with no work is
silent](../reference/observability.md#a-run-with-no-work-is-silent).

## The bin directory

`install` writes a product script into the bin directory for every product and
[command](/concepts/environment/commands). `@envy platforms` names the operating
systems the bin directory serves, so a macOS run writes the Windows product
scripts too when the project declares `"all"`.

To refresh the bin directory without installing anything, restamp it:

```bash
envy install --sync-only
```

That is the step after [`envy use`](../reference/cli/use.md) moves the pinned
version, after an `@envy platforms` edit, or to restore a bin directory you
cleaned.

A product script resolves its package at call time, so a version bump, a cache
wipe, or a switch to a project-local cache changes nothing in the bin directory.
Adding, removing, or renaming a *product* does, and the next `envy install`
writes the change. See [`envy install`](../reference/cli/install.md).

## Three ways to run project tools

1. **The product scripts.** `cmake`. Committed, zero setup, works in any shell
   and in CI. Each runs its tool with the packages'
   [`ENV`](/concepts/environment/package-env) applied. See
   [Product Scripts](/concepts/environment/product-scripts). A project can also
   give a bin directory name a command of its own, such as a build entry point
   that installs the project first. See
   [Project Commands](/concepts/environment/commands).
2. **[`envy run`](../reference/cli/run.md).** `envy run make -j` puts the bin
   directory on `PATH` for one command and sets `ENVY_PROJECT_ROOT`. Good for
   scripts, git hooks, and CI. `envy run --activate` also applies the packages'
   [`ENV`](/concepts/environment/package-env).
3. **[Shell integration](./shell-integration.md).** `cd` into the project and its
   tools are on `PATH`, with its packages' variables set, until you leave.

All three reach the same packages. Pick by context rather than by preference:
product scripts and `envy run` are deterministic anywhere, hooks are for
interactive work.

## Asking envy questions

```shell-session
$ envy product                      # every product, and who provides it
cmake          bin/cmake     envy.cmake@r0{["version"]="4.4.0"}
ctest          bin/ctest     envy.cmake@r0{["version"]="4.4.0"}
python3        bin/python3   envy.python@r1{["version"]="3.13.14"}

$ envy product cmake                # one product, resolved
/Users/you/Library/Caches/envy/packages/envy.cmake@r0/darwin-arm64-blake3-49a9b2620de8c380/pkg/bin/cmake

$ envy package envy.cmake@r0        # the package's whole tree
/Users/you/Library/Caches/envy/packages/envy.cmake@r0/darwin-arm64-blake3-49a9b2620de8c380/pkg

$ envy cache                        # what is on disk, largest first
Cache: /Users/you/Library/Caches/envy
...
```

`envy product <name>` installs the provider if it is missing, so it doubles as
"install just this one thing".

## Working on a subset

Queries select manifest entries by identity:

```bash
envy install envy.cmake@r0  # this entry and its dependencies
envy install python         # matches any namespace and revision
```

See [query forms](../reference/cli/index.md#package-queries). A query adds the
product scripts its entries are missing and never prunes. A bare `envy install`
reconciles the rest of the bin directory.

## What is safe

- **Deleting the cache.** Everything in it is reconstructible. `rm -rf` is the
  supported cleanup tool.
- **Running `install` repeatedly.** It is incremental, and a no-op when nothing
  changed.
- **Interrupting a run.** A partial install is never marked complete, so the next
  run redoes it. Verified downloads survive, so the retry is cheaper.

## Next

- [Shell integration](./shell-integration.md) for `cd`-based activation.
- [Adding Packages](../guides/adding-packages.md) for editing the manifest.
- [Concepts](/concepts) for how any of this works.
