---
sidebar_position: 1
title: Starting a Project
---

# Starting a Project

From an empty repo to a committed, self-bootstrapping toolchain. You need one
throwaway envy binary, once.

## Initialize

Download the latest envy release to a scratch location, extract it, and run
[`envy init`](../reference/cli/init.md):

```shell-session
$ /tmp/envy init . ./bin --platform all --pin-sums
Fetching SHA256SUMS for https://github.com/envy-package-manager/envy/releases/download/v0.9.0/SHA256SUMS
Created bin/envy
Created bin/envy.bat
Created ./.luarc.json
Updated ./.gitignore
Created ./envy.lua
Initialized envy project.
Next steps:
  1. Edit ./envy.lua to add packages
  2. Run bin/envy install
```

Two positional arguments: where the manifest goes, and where the bin directory
goes. `--platform` is required. Then delete the scratch binary. It is never needed again, because
`bin/envy` will download the pinned version on demand.

The version `init` stamps is the version of the binary you ran. To pin a
different one, run [`envy use <version>`](../reference/cli/use.md) afterwards.

## Choosing init options

| Flag | When you want it |
| --- | --- |
| `--platform all` | Always required, as `posix`, `windows`, or `all`. It stamps `@envy platforms`, the OSs the bin directory serves. Pick `all` for a repo with both POSIX and Windows developers. |
| `--pin-sums` | Anything shared. It stamps `@envy sha256sums`, so bootstrap verifies the envy binary it downloads. |
| `--mirror <url>` | A network that cannot reach GitHub releases. See [`envy mirror-envy`](../reference/cli/mirror-envy.md). |
| `--deploy=false` | A project that wants only the bootstrap scripts in its bin directory. The default, `true`, enables [product scripts](/concepts/environment/product-scripts), so `cmake` works. |
| `--root=false` | A component manifest inside a larger tree. See [Monorepos](./monorepos.md). |

`--pin-sums` does its download before creating anything, so a typo or an
unpublished version fails with an untouched directory.

`init` runs once per project. In a directory that already holds an `envy.lua` it
stops:

```text
error: init: ./envy.lua already exists; restamp with 'envy install --sync-only', retarget with 'envy use'
```

## What it wrote

```text
envy.lua        the manifest, header stamped from your flags
bin/envy        POSIX bootstrap script, with --platform posix or all
bin/envy.bat    Windows bootstrap script, with --platform windows or all
.luarc.json     editor config for spec authoring, written only if absent
.gitignore      gets `.envy/` and `.envy-cache-*` appended, inside a git repo
```

The manifest starts nearly empty:

```lua title="envy.lua"
-- envy.lua - Project manifest
-- @envy schema "1"
-- @envy version "0.9.0"
-- @envy bin "bin"
-- @envy platforms "all"
-- @envy sha256sums "e4ae5d39544caafa8d33edacad6a3b7f3d5b314f37ec81c18b85cd6eac87df50"
-- @envy deploy "true"
-- @envy root "true"

PACKAGES = {
}
```

See [Projects & Manifests](/concepts/projects) for what each directive means.

## Add the first package

Point at a bundle of published specs and take cmake from it:

```lua title="envy.lua"
BUNDLES = {
  envy = {
    identity = "envy.package-specs@r3",
    source = "https://github.com/envy-package-manager/package-specs.git",
    -- envy git-resolve https://github.com/envy-package-manager/package-specs main
    ref = "ded36a39bbf13744f5a0e539f2f4741fecb61dd0",
  },
}

PACKAGES = {
  { spec = "envy.cmake@r0", bundle = "envy", options = { version = "4.4.0" } },
}
```

Then install:

```shell-session
$ envy install
[envy.package-specs@r3] installed (0.5s)
deploy: 6 product script(s) (6 created, 0 updated, 0 unchanged, 0 removed)
[envy.cmake@r0] installed (6.8s)
$ cmake --version
cmake version 4.4.0
```

The spec declares three products, cmake, ctest, and cpack. `@envy platforms "all"`
asks for each in two forms, a POSIX script and a Windows `.exe`, so that is six
product scripts.

## What to commit

Commit all of it:

```text
envy.lua
.luarc.json
bin/envy
bin/envy.bat
bin/cmake        the product scripts
bin/cmake.exe
bin/ctest
bin/ctest.exe
bin/cpack
bin/cpack.exe
```

Committing the product scripts is the point. A colleague clones the repo and
runs `cmake` with nothing installed. See
[Product Scripts](/concepts/environment/product-scripts).

Keep git from rewriting the bin directory. The `.exe` files are binaries, and
envy writes each script with the line endings its target needs:

```text title=".gitattributes"
bin/** -text
```

A C or C++ project often ignores `*.exe`. Let the bin directory's `.exe` files
through, or Windows checkouts arrive without their tools:

```gitignore title=".gitignore"
*.exe
!bin/*.exe
```

`envy install` warns when git ignores a `.exe` it writes.

Worth adding to `.gitignore` as well:

```gitignore
# only if you point ENVY_CACHE_ROOT into the workspace, as CI often does
.envy-cache/
```

The cache lives outside the repo by default, so usually there is nothing else to
ignore.

## Conventions worth adopting early

- **Record the resolve command next to every pinned ref.** The comment above
  `ref =` in the example is not decoration. It is how the next person advances
  the pin without guessing which command produced it.
- **Keep project-local specs in one directory**, named after their identity:
  `envy/local.mytool.lua`. Reference them with
  `source = envy.abspath("envy/local.mytool.lua")` so the path works from any
  working directory, and from a superproject that includes this manifest.
- **Turn on `--pin-sums` from the start.** Adding it later is one `envy use`
  away, but a repo that never had it tends never to get it.
- **Install and commit the bin directory in the same commit as a manifest
  change.** A manifest that adds a product and a bin directory that lacks its
  product script are an inconsistent tree.

## Next

- [Adding Packages](./adding-packages.md) for the manifest cookbook.
- [Writing a Spec](./writing-a-spec.md) when no spec exists for the tool you need.
- [Pinning & Updating](./pinning.md) for moving the pins on purpose.
