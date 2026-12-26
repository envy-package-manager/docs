---
sidebar_position: 5
title: envy product
---

# `envy product`

Resolve a named product to its concrete path or value. This is envy's
integration primitive. Build systems consume it, and CI scripts use it instead
of hardcoding cache paths.

Naming one product installs its provider on demand and prints the resolved value
to stdout. Naming none lists every product in the manifest with its provider.
To run a product instead of printing it, use [`envy bin`](./bin.md).

## Usage

```
envy product [<product>] [--manifest=<path>] [--json]
```

## Arguments and flags

| Argument or flag | Meaning |
| --- | --- |
| `product` | Product name, spelled as the spec's `PRODUCTS` table spells it. Omit to list all. |
| `--manifest <path>` | Use this manifest instead of [discovery](/concepts/projects#manifest-discovery). |
| `--json` | Print every product as a JSON object, name to resolved value, on stdout. |

The forms differ in stream and in effect:

| Form | Goes to | Installs |
| --- | --- | --- |
| `envy product cmake` | stdout, one line, safe to capture | yes, the provider and its dependencies |
| `envy product` | stderr, an aligned table | no |
| `envy product --json` | stdout | no, paths are computed rather than created |

A cache hit prints nothing to stderr, so `$(envy product cmake)` stays quiet in
a log. An install still reports its row.

`--json` resolves the graph without running it, so it answers "where will
everything be" immediately. The paths it prints do not exist until something
installs them. Run [`install`](./install.md) first if a consumer needs the files
on disk.

Naming a product resolves this host's packages, as `install` does. An unknown
name is an error. So is a product limited to other
[platforms](/concepts/specs/platforms#how-1-2-and-4-combine), whether by the
manifest, the spec, or the product itself. The listing still shows that one, since
it covers every platform the project declares:

```text
error: product: no package on this host provides 'nope'
```

`envy product` answers for products only. A name the manifest's
[`COMMANDS`](/concepts/environment/commands) also declares prints the product.
A name only `COMMANDS` declares is an error that says how to run it:

```text
error: product: no package on this host provides 'hi'; COMMANDS["hi"] is a command, not a product: run it with envy bin hi -- <args>
```

A [command product](/concepts/specs/products#commands) prints as a command line,
quoted for the platform's shell, with its program resolved the way
[`envy bin`](./bin.md) resolves it:

```shell-session
$ envy product yarn
/Users/you/Library/Caches/envy/packages/acme.node@r0/darwin-arm64-blake3-.../pkg/bin/node /Users/you/Library/Caches/envy/packages/acme.yarn@r0/darwin-arm64-blake3-.../pkg/lib/yarn.cjs
```

`--json` lists a command as an array of arguments, or `null` on a platform its
`platforms` leave out. The listing shows a command as declared. A command given
as a function lists the argv it returns, or `(function)` on a platform its
`platforms` leave out.

## Examples

### To get the absolute path of a tool

```bash
envy product cmake
# /Users/you/Library/Caches/envy/packages/envy.cmake@r0/darwin-arm64-blake3-49a9b2620de8c380/pkg/CMake.app/Contents/bin/cmake
```

The package installs first if it is not cached, so the path always points at
something real.

### To point a build system at project tools

```bash
CC="$(envy product arm-none-eabi-gcc)"
CMAKE="$(envy product cmake)"
"$CMAKE" -DCMAKE_C_COMPILER="$CC" -S . -B build
```

```powershell
$env:CMAKE = (bin\envy.bat product cmake)
& $env:CMAKE -S . -B build
```

No `PATH` manipulation and no product script in between. The resolved path is
native to the platform you ask on. A Windows answer ends in `.exe`, because the
spec built its product value with `envy.EXE_EXT`.

### To locate a header-only library, which has no executable

```bash
envy product doctest_cpp_h    # .../pkg/doctest.h
envy product doctest_cpp_dir  # .../pkg
```

Products with `script = false` never get a product script, so `envy product` is
the only way to reach them. Both forms are common: the include directory for a
compiler flag, and the file itself for a dependency edge.

### To see everything the project offers

```bash
envy product
# cmake          bin/cmake          envy.cmake@r0{["version"]="4.2.3"}
# ctest          bin/ctest          envy.cmake@r0{["version"]="4.2.3"}
# doctest_cpp_h  doctest.h          envy.doctest-cpp@r0
# python3        bin/python3        envy.python@r1{["version"]="3.13.14"}
```

Product name, the spec-relative value, and the canonical key of the providing
package. User-managed packages are marked `(user-managed)`, and their value is
whatever the spec resolved on this machine rather than a cache path.

### To feed a whole toolchain into a generator

```bash
envy product --json > build/envy-products.json
```

One object, one process, no per-tool invocation. This is the recommended shape
for CMake, Bazel, and Meson glue. See
[Build Systems](/guides/integrations/build-systems).

### To check what a product script will run

```bash
tail -1 bin/cmake    # . "$ENVY_SCRIPT_DIR/envy" bin "cmake" -- "$@"
envy product cmake   # the path that runs
```

The script names the product, and `envy product` prints what it resolves to
today. A `COMMANDS` entry of the same name runs instead of the product. See
[`envy bin`](./bin.md).

## See also

- [Products](/concepts/specs/products) for declaring them in a spec.
- [`envy bin`](./bin.md) for running a product rather than printing it.
- [`envy package`](./package.md) for a package's whole tree instead of one entry point.
- [Build Systems](/guides/integrations/build-systems)
