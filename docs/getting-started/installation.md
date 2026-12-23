---
sidebar_position: 1
title: Installation
---

# Installation

envy has no installation of its own. A project commits a small bootstrap script,
and that script downloads the exact envy version the project pins, the first
time something needs it.

## Joining an existing project

Clone the repo and run the tool you came for:

```bash
git clone https://github.com/acme/firmware
cd firmware
./bin/cmake --version
```

Running a tool needs no setup step. The first call does the work:

1. `bin/cmake` is a committed [product script](/concepts/environment/product-scripts)
   that hands the call to `bin/envy`.
2. `bin/envy` is a committed bootstrap script. It downloads the pinned envy
   release into the cache.
3. envy installs cmake, and cmake runs.

Later calls skip straight to the last step. On its own, a product script
installs only what its tool needs, not the whole manifest, so trying one tool in
an unfamiliar repo is cheap.

Building the project is up to the project. [`envy install`](/reference/cli/install)
installs every package the manifest requests, and each project decides when it
runs. Many projects run it from the build tools' own names, so `./bin/cmake`
installs everything before it configures. Others expect you to run it before you
build, and some never run it. Follow the project's own build instructions.
When unsure, run `./bin/envy install` (`bin\envy.bat install` on Windows). It
does nothing when everything is already installed. See [Install before the build
starts](/guides/integrations/build-systems#install-before-the-build-starts).

To run a repo script with the project's tools on `PATH`, use
[`envy run`](/reference/cli/run):

```bash
./bin/envy run ./scripts/build.sh
```

Same story. The bootstrap script fetches the pinned envy, and each tool installs
the first time the script calls it.

## Starting a new project

You need one throwaway envy binary, once. Download the latest release, run
[`envy init`](/reference/cli/init), commit the result, and delete the binary:

```bash
curl -fsSL -O https://github.com/envy-package-manager/envy/releases/latest/download/envy-darwin-arm64.tar.gz
tar -xzf envy-darwin-arm64.tar.gz -C /tmp
/tmp/envy init . ./bin --platform all --pin-sums
```

Releases ship archives rather than bare binaries:
`envy-{linux,darwin}-{x86_64,arm64}.tar.gz` and
`envy-windows-{x86_64,arm64}.zip`. The archived binary keeps its executable bit,
so no `chmod` is needed.

The project is self-bootstrapping from then on. See
[Starting a Project](/guides/new-project) for the full walkthrough.

`init` writes the `envy.lua` manifest, the `bin/envy` and `bin/envy.bat`
bootstrap scripts, and a `.luarc.json` for editor support. `--platform all`
declares that the bin directory serves macOS, Linux, and Windows. Commit all of
it, along with the product scripts `envy install` writes later.

## Where envy keeps its data

One cache, shared by every project on the machine unless a project asks for its
own tree:

| Platform | Default location |
| --- | --- |
| macOS | `~/Library/Caches/envy` |
| Linux | `$XDG_CACHE_HOME/envy`, or `~/.cache/envy` |
| Windows | `%LOCALAPPDATA%\envy` |

Override it with `ENVY_CACHE_ROOT` or `--cache-root`. A project can also keep
its packages inside its own tree with `@envy cache-local`, and you can switch
either way per project with `envy cache --local` / `--shared`. Deleting the
cache is always safe. See [The Cache](/concepts/cache).

## Supported platforms

macOS, Linux, and Windows, on arm64 and x86_64. Windows is a supported target
rather than a WSL footnote, with its own `bin\envy.bat` bootstrap script and
native `.exe` product scripts. On Linux, envy needs glibc 2.38 or later.

## Private networks and air-gapped machines

A project can point bootstrap at your own mirror instead of envy's GitHub
releases, with `@envy mirror` in the manifest or `ENVY_MIRROR` in the
environment. Populate the mirror with
[`envy mirror-envy`](/reference/cli/mirror-envy). See
[Reproducibility](/concepts/reproducibility) for the trust chain that keeps a
mirror from needing extra trust.
