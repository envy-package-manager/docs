---
sidebar_position: 1
title: envy install
---

# `envy install`

Install every package the manifest requests, and keep the project's bin
directory current. Run it after editing the manifest, and whenever you are
unsure. It is idempotent and incremental, and on a terminal a run with nothing
to do [says nothing](../observability.md#a-run-with-no-work-is-silent).

Running one tool in a fresh clone does not need it. The committed
[product scripts](/concepts/environment/product-scripts) bootstrap envy and
install what they need on first call. Run `install` as the first step of a
build, so every package is in place before the build starts any tools. See
[Install before the build
starts](/guides/integrations/build-systems#install-before-the-build-starts).

A run does the following, in order:

1. Re-exec into the envy version the manifest pins.
2. Wait for any other `envy install` of the same manifest to finish. One install
   of a manifest runs at a time.
3. Stamp the bin directory. envy refreshes the `.luarc.json` type paths, then
   writes the bootstrap scripts and one product script per `script` product for
   each OS that `@envy platforms` declares. It deletes its own files for any OS
   the directive leaves out.
4. Install every target package concurrently, skipping anything already cached.
   A package that installs fresh must contain every
   [product](/concepts/specs/products#envy-checks-that-products-exist) it
   declares for this OS. A package the manifest [vendors](/concepts/vendoring)
   also gets its copy in the project tree made or checked, as the last step of
   its own pipeline.
5. On a whole-manifest run, prune product scripts no product or
   [command](/concepts/environment/commands) names, and report
   [package state](./state.md) no package on this host uses.
6. On a whole-manifest run, check the manifest's
   [`COMMANDS`](/concepts/environment/commands). A command that would fail every
   run is an error, reported after the packages install.

The bin directory is stamped before any package builds, so a build step finds
its dependencies' products by bare name.

Other commands that run a package's phases (`bin`, `product <name>`, `package`,
`export`, `vendor`, and `import`) first create any product script missing for
their graph. Only `install` updates or deletes one.

## Usage

```
envy install [<queries>...] [--manifest=<path>] [--subproject] [--ignore-depot]
envy install --sync-only [--manifest=<path>] [--subproject]
```

## Arguments and flags

| Argument or flag | Meaning |
| --- | --- |
| `queries` | Which manifest entries to install. See [query forms](./index.md#package-queries). No queries means everything. Excludes `--sync-only`. |
| `--manifest <path>` | Use this manifest instead of [discovery](/concepts/projects#manifest-discovery). |
| `--subproject` | Stop discovery at the nearest manifest instead of walking to the project root. Excludes `--manifest`. Requires envy 0.9.0. |
| `--sync-only` | Stamp the bin directory and install nothing, apart from what a spec fetch needs. Requires envy 0.9.0. |
| `--ignore-depot` | Ignore the [package depot](/concepts/depots) and build from source. Env: `ENVY_IGNORE_DEPOT`. |

`install` needs `@envy bin`, which names the directory, and `@envy platforms`,
which names the OSs it serves: `"posix"`, `"windows"`, or `"all"`. envy creates
the directory if it is missing. A manifest without `@envy platforms` is an
error, with or without `--sync-only`:

```text
error: manifest lacks '@envy platforms'; declare the OSs its bin dir serves: '-- @envy platforms "all"' (or "posix", "windows")
```

A query installs the named packages and their dependencies, and only adds
product scripts. Pruning runs only when `install` sees the whole graph: no
queries, and a manifest named `envy.lua`. A variant manifest such as
`--manifest ci.lua` shares the bin directory, so its runs never delete
`envy.lua`'s scripts.

Entries whose `platforms` filter excludes the current machine are skipped,
unless you name one explicitly, which is an error. Their product scripts are
still written for the OSs they serve.

A second `install` of the same manifest waits for the first, and says so:

```text
install: waiting for another envy installing /Users/you/proj/envy.lua
```

When a package fails, `install` prints the error right away and keeps installing
everything that does not depend on it. The last line sums up what failed, in
which phase, and what was skipped:

```text
error: failed: local.zlib@r1 (BUILD); skipped: local.app@r1
```

A cache envy cannot write to works as long as it holds every package the run
needs. See [Read-only caches](/concepts/cache#read-only-caches).

A machine whose OS `@envy platforms` leaves out may not change the project.
`install` refuses before doing anything:

```text
error: install: '@envy platforms "windows"' excludes this host's OS (darwin); declare "posix" or "all" to work on this project here
```

## What envy owns in the bin directory

Every product and command name is a path envy owns. On a stamping run:

| File in the bin directory | What happens |
| --- | --- |
| envy's own, still backed by a product or command | Rewritten if its content changed, otherwise left alone |
| envy's own, backed by nothing | Removed, on a whole-manifest run |
| envy's own, for an OS `@envy platforms` leaves out | Removed, launchers included |
| Someone else's file at a product's or command's name | Replaced, with a warning |
| A directory at a product's or command's name | Error |
| A `bin/envy` or `bin\envy.bat` envy did not write | Error, so a hand-written launcher survives |
| Any other file | Left alone |

The warning names the file it replaced:

```text
warning: deploy: replaced /Users/you/proj/bin/other, which envy did not write: the name is a product's
```

To put your own logic behind a name, declare it in
[`COMMANDS`](/concepts/environment/commands) instead of writing the file.

On Windows a product script is a small `<name>.exe`. A hand-written
`<name>.bat` or `<name>.cmd` beside it stops running, because Windows runs the
`.exe` first. `install` names it when it writes the `.exe`:

```text
warning: deploy: /Users/you/proj/bin/hi.bat no longer runs: hi.exe runs first; give its work to COMMANDS["hi"]
```

It also warns when git ignores a `.exe` it creates, since a commit would then
leave Windows checkouts without the tool:

```text
warning: deploy: git ignores bin/hello.exe, so commits leave Windows checkouts without it; add '!bin/*.exe' to .gitignore
```

See [Product Scripts](/concepts/environment/product-scripts) for committing the
bin directory.

## Bin directory placement

Everything in the bin directory resolves its project by walking up from that
directory, so `install` checks that the walk lands back on the manifest that
owns it.

| What the walk from `@envy bin` finds | Result |
| --- | --- |
| The manifest being installed | Fine, the normal case. |
| A **different** `envy.lua` | **Error.** Every script written there would hand out another project's tools. |
| Nothing (a `.git` in between, or no manifest above) | Warning. Those scripts fail loudly at run time, naming the anchor. |
| A manifest not named `envy.lua`, from `--manifest ci.lua` | Warning. Discovery only ever looks for `envy.lua`, so the walk cannot see a variant manifest. |

The error names the three usual causes: a `.git` between the manifest and the
bin directory, a `..` in `@envy bin`, or a `--manifest` outside the bin
directory's own tree.

`@envy root "false"` opts out of the check. It declares that the walk
continues past this manifest, so its bin directory resolving the enclosing
project is the design. Nothing stamped into a bin directory names its own tree.
A superproject checkout can therefore restamp a nested submodule's committed bin
directory in place, byte for byte identical to a standalone clone.

## Examples

### To install everything up front

```bash
envy install
```

Running a tool would install it on demand. This installs the whole manifest
now, which is what a build's first step wants.

### To pick up a package you just added to the manifest

```bash
envy install
```

The same command. Cached packages are skipped, the new one installs, and the new
product's script appears in the bin directory.

### To install one package while iterating on its spec

```bash
envy install envy.cmake@r0
```

Dependencies come along. Unrelated packages are left alone, and so are their
product scripts.

### To restamp the bin directory without installing

```bash
envy install --sync-only
```

Run this after [`envy use`](./use.md), which changes the pin but leaves the
bootstrap scripts stamped with the old version. Run it after editing
`@envy platforms`, too. Widening `"posix"` to `"all"` adds `envy.bat` and a
`.exe` per product, and narrowing it deletes them:

```shell-session
$ envy install --sync-only
Removed /Users/you/proj/bin/envy.bat: its platform is not in '@envy platforms'
deploy: 3 product script(s) (0 created, 0 updated, 3 unchanged, 3 removed)
```

`--sync-only` resolves the graph to learn the product names. It installs only
what a spec fetch needs, so it is quick.

### To assert in CI that the committed bin directory is current

```bash
./bin/envy install --sync-only
git diff --exit-code bin/
```

Every host the manifest declares writes every declared OS's scripts, so this
check means the same on a Linux, macOS, or Windows runner. A missing or stale script fails the job.

### To install only the subproject you are standing in

```bash
cd libs/firmware && envy install --subproject
```

In a [superproject](/concepts/projects#manifest-discovery), discovery normally
walks up to the root manifest. `--subproject` stops at the nearest manifest
instead, installing that subproject's packages into its own bin directory.

### To rebuild from source rather than from the depot

```bash
ENVY_IGNORE_DEPOT=1 envy install envy.cmake@r0
```

Or pass `--ignore-depot`. This bypasses the depot and any published artifact,
running the spec's real `FETCH`, `STAGE`, `BUILD`, and `INSTALL` pipeline. It
is the usual nightly check that a spec has not rotted.

### To see why a package rebuilt

```bash
envy --verbose install
envy --trace=file:/tmp/install.jsonl install
```

`--verbose` narrates each package's decisions. `--trace` records the machinery
underneath. Both are [global flags](./index.md#global-flags), so they go before
the subcommand.

### To warm a CI cache

```bash
./bin/envy install
```

Pair it with a cache action keyed on the manifest's hash. A committed bin
directory that is current comes out byte-identical, so a later `git status` in
the job still means something. A manifest that vendors also writes those
directories. They stay clean when the copies already match.

### To build one package's Docker layer

```dockerfile
RUN ./bin/envy install envy.python@r1
```

This installs python and its dependencies only, so editing an unrelated package
in the manifest does not invalidate the layer.

## See also

- [Product Scripts](/concepts/environment/product-scripts) for what lands in the bin directory, and how to commit it.
- [Project Commands](/concepts/environment/commands) for names that run more than one product.
- [`envy vendor`](./vendor.md) for running the vendor step alone, with `--force` or `--dry-run`.
- [`envy state`](./state.md) for the package state a whole-manifest run reports as unused.
- [The Cache](/concepts/cache) for where installed packages live and why deleting the cache is safe.
