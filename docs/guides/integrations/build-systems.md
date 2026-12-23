---
sidebar_position: 2
title: Build Systems
---

# Build Systems

envy resolves tools. Your build system consumes paths. The seam between them is
one command.

## The interface

[`envy product`](../../reference/cli/product.md) is the whole integration
surface. It has three forms, and the differences matter when you wire it into a
generator:

| Form | Output | Installs |
| --- | --- | --- |
| `envy product cmake` | one absolute path on stdout | yes, the provider and its dependencies |
| `envy product` | an aligned table on stderr | no |
| `envy product --json` | every product as one JSON object on stdout | no, paths are computed rather than created |

The table form is for humans:

```shell-session
$ ./bin/envy product
cmake            CMake.app/Contents/bin/cmake  envy.cmake@r0{["version"]="4.4.0"}
cpack            CMake.app/Contents/bin/cpack  envy.cmake@r0{["version"]="4.4.0"}
ctest            CMake.app/Contents/bin/ctest  envy.cmake@r0{["version"]="4.4.0"}
doctest_cpp_dir  .                             envy.doctest-cpp@r0{["version"]="2.5.3"}
doctest_cpp_h    doctest.h                     envy.doctest-cpp@r0{["version"]="2.5.3"}
ninja            ninja                         envy.ninja@r0{["version"]="1.13.2"}
```

`--json` is for generators. One process gives you every path:

```shell-session
$ ./bin/envy -q product --json
{
  "cmake": "/Users/you/Library/Caches/envy/packages/envy.cmake@r0/darwin-arm64-blake3-49a9b2620de8c380/pkg/CMake.app/Contents/bin/cmake",
  "cpack": "...",
  "ctest": "...",
  "doctest_cpp_dir": "/Users/you/Library/Caches/envy/packages/envy.doctest-cpp@r0/darwin-arm64-blake3-1a46f3b186252763/pkg/.",
  "doctest_cpp_h": "/Users/you/Library/Caches/envy/packages/envy.doctest-cpp@r0/darwin-arm64-blake3-1a46f3b186252763/pkg/doctest.h",
  "ninja": "/Users/you/Library/Caches/envy/packages/envy.ninja@r0/darwin-arm64-blake3-846f6979e3402fea/pkg/ninja"
}
```

Two things to know about that output:

- **`-q` matters.** Progress lines like `[envy.cmake@r0] installed (8.2s)` go to
  stderr, so JSON on stdout parses either way. `-q` keeps them out of your build
  log. A cache hit prints nothing.
- **`--json` does not install.** It computes where each product will be from the
  resolved graph. [Install before the build
  starts](#install-before-the-build-starts) so the files exist.

## CMake

Read the products at configure time and hand the paths to targets:

```cmake title="CMakeLists.txt"
cmake_minimum_required(VERSION 3.19)
project(demo CXX)

set(ENVY "${CMAKE_SOURCE_DIR}/bin/envy")
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
             "${CMAKE_SOURCE_DIR}/envy.lua")

execute_process(
  COMMAND "${ENVY}" -q product --json
  OUTPUT_VARIABLE envy_products
  OUTPUT_STRIP_TRAILING_WHITESPACE
  RESULT_VARIABLE envy_result)
if(NOT envy_result EQUAL 0)
  message(FATAL_ERROR "envy product --json failed: ${envy_result}")
endif()

string(JSON doctest_dir GET "${envy_products}" doctest_cpp_dir)

add_executable(tests tests.cpp)
target_include_directories(tests PRIVATE "${doctest_dir}")
```

`string(JSON)` needs CMake 3.19. The `CMAKE_CONFIGURE_DEPENDS` line keeps this
correct over time. Bump a version in `envy.lua` and CMake reconfigures, so the
next build uses the new paths.

Configuring and building with the project's own CMake and Ninja:

```shell-session
$ ./bin/cmake -S . -B out -G Ninja -DCMAKE_MAKE_PROGRAM="$(./bin/envy -q product ninja)"
-- The CXX compiler identification is AppleClang 21.0.0.21000101
-- Configuring done (0.9s)
-- Generating done (0.0s)
-- Build files have been written to: /path/to/project/out
$ ./bin/ninja -C out
[2/2] Linking CXX executable tests
```

On Windows the same commands are `bin\cmake` and `bin\ninja`.

### Products that are not programs

`doctest_cpp_dir` above is a directory, not an executable. Its spec declares
`script = false`, so nothing lands in `bin/` and the only way to reach it is
`envy product`. Header-only libraries, include directories, sysroots, and linker
scripts all work this way. See [Products](/concepts/specs/products).

## GN

GN can run a script at generation time and parse its output, which is the same
`--json` ingestion with one wrinkle: GN identifiers cannot contain `-` or `+`, so
sanitize the keys.

```python title="gntools/envy_tools.py"
import argparse, json, pathlib, re, subprocess, sys

parser = argparse.ArgumentParser()
parser.add_argument("--envy-bin", type=pathlib.Path, required=True)
envy = str(parser.parse_args().envy_bin.resolve())

tools = json.loads(
    subprocess.run([envy, "-q", "product", "--json"],
                   capture_output=True, text=True, check=True).stdout)

sanitize = re.compile(r"[^a-zA-Z0-9_]").sub
collapse = re.compile(r"_+").sub
json.dump({collapse("_", sanitize("_", k)): v for k, v in tools.items()},
          sys.stdout, indent=2)
```

```python title="build/BUILDCONFIG.gn"
envy_inputs = [ "//envy.lua" ]

declare_args() {
  envy_tools = exec_script("//gntools/envy_tools.py",
                           [ "--envy-bin", rebase_path("//bin/envy${script_ext}") ],
                           "json",
                           envy_inputs)
}
```

Passing `envy_inputs` as the fourth argument to `exec_script` is the important
part. It tells GN that the script's output depends on those files, so editing a
manifest re-runs generation instead of leaving a stale toolchain wired in.

Then use the paths, and list the manifests as inputs on any action that runs an
envy-provided tool:

```python title="gntools/protoc.gni"
template("protoc") {
  action(target_name) {
    script = "//gntools/run.py"
    inputs = envy_inputs + invoker.sources
    args = [ envy_tools.protoc, "--cpp_out", rebase_path(target_gen_dir) ]
    # ...
  }
}
```

Without `inputs = envy_inputs`, a protobuf version bump changes the compiler and
nothing rebuilds.

## Make

```makefile title="Makefile"
ENVY := ./bin/envy
CMAKE := $(shell $(ENVY) -q product cmake)
NINJA := $(shell $(ENVY) -q product ninja)

out/build.ninja: CMakeLists.txt envy.lua
	$(CMAKE) -S . -B out -G Ninja -DCMAKE_MAKE_PROGRAM=$(NINJA)

.PHONY: build
build: out/build.ninja
	$(NINJA) -C out
```

`:=` runs each `envy product` once when the makefile is read, not once per use.
Listing `envy.lua` as a prerequisite reconfigures after a version bump. For more
than a handful of tools, generate an include file from `--json` instead of
running one process per variable.

## Builds that need files in the tree

Everything above hands the build system an absolute path into the cache. Make and
CMake take one without complaint, and so does anything else that accepts a path
as a string.

GN and Bazel do not. Every input is a label relative to the workspace root,
`//third_party/nanocobs/include`, and there is no way to spell
`~/Library/Caches/envy/packages/...` in that language. A source file has to be
inside the project to be a build input at all.

[Vendoring](/concepts/vendoring) is the answer. The manifest asks for a package's
files to be copied into the project tree, and envy keeps the copy matching the
package on every `envy install`:

```lua title="envy.lua"
VENDOR_ROOT = "third_party"

PACKAGES = {
  { spec = "local.nanocobs@r3", source = envy.abspath("envy/nanocobs.lua"),
    vendor = true },
}
```

```python title="third_party/nanocobs/BUILD.gn"
static_library("nanocobs") {
  sources = [ "src/cobs.c" ]
  public = [ "include/nanocobs/cobs.h" ]
  include_dirs = [ "include" ]
}
```

Two things to decide once:

- **Where the build file lives.** Vendoring wipes and recopies a destination
  whenever it stops matching the package, so a hand-written `BUILD.gn` inside one
  would be deleted. Put it in a sibling directory, or have the spec install it as
  part of the package.
- **Whether to commit the tree.** Commit it when a build has to work without
  running envy first, which is the usual reason for wanting vendoring at all.
  Ignore it when everyone runs `envy install` before building. A committed tree that
  matches its package is adopted rather than recopied, so it does not churn in
  diffs.

A spec narrows what gets copied, so a repo takes the headers and not the debug
symbols:

```lua title="envy/nanocobs.lua"
VENDOR = { "include/**", "src/**", "LICENSE" }
```

## Install before the build starts

Run [`envy install`](../../reference/cli/install.md) before the build system
starts any tools.

Product scripts install their packages on demand, so a build that skips this
step can still work. A parallel build makes that messy. Ninja, Siso, and
`make -j` start several tools at once. On a cold cache, each of those calls
installs its own package, and their download and install lines land in the build
log mixed with each other and with compiler output. A build that reads paths
from `envy product --json` can fail outright. That form installs nothing, so the
build can call a tool before its package exists.

An `envy install` with nothing to do takes a fraction of a second and prints
nothing on a terminal. When there is work, it installs every package the
manifest requests before the build starts, so the build log holds only the
build. Run it unconditionally, rather than trying to detect when it is needed.

### Put the install in the build tools' names

Rather than asking everyone to remember `envy install`, give it to the commands
people already type. A root manifest's [`COMMANDS`](/concepts/environment/commands)
can take a product's name, and `install = true` runs a whole `envy install`
before the tool starts:

```lua title="envy.lua"
COMMANDS = {
  cmake = { install = true },
  ninja = { install = true },
}
```

Neither entry has a `run`, so each runs the product of the same name with the
caller's arguments. On a fresh clone, `cmake -S . -B out -G Ninja` installs
every package and then configures. `ninja -C out` does the same before it
builds. CI calls the same names and gets the same install. Requires envy 0.9.0.

CMake finds `ninja` in the bin directory and records it as its make program, so
`cmake --build out` installs first too. A command called from inside another
command's tool skips an install the outer one already covered.

A `run` list can add arguments as it forwards. This `gn` always tells GN which
Python and Ninja to use:

```lua title="envy.lua"
COMMANDS = {
  gn = { install = true,
         run = { "{{gn}}", "--script-executable={{python3}}",
                 "--ninja-executable={{ninja}}" } },
  ninja = { install = true },
}
```

Outside the manifest, put `envy install` on the first line of a build script, or
in its own step at the start of a [CI job](./github-actions.md).

## Build systems inside a spec

A spec that builds from source runs its own build system in a phase. A phase has
the bin directory on `PATH`, behind the `ENV` of the packages it depends on. A
Makefile or CMake script that calls `ninja` by bare name gets the ninja the spec
depends on.

A build that records where it found a tool, as CMake does for its make program,
would record the bin directory. Hand such a build the path with a placeholder
instead, `-DCMAKE_MAKE_PROGRAM={{ninja}}`. See
[Writing a Spec](../writing-a-spec.md).

## On Windows

The bootstrap script has a different name, so anything that spells the path needs
a variable rather than a literal:

```cmake title="CMakeLists.txt"
if(WIN32)
  set(ENVY "${CMAKE_SOURCE_DIR}/bin/envy.bat")
else()
  set(ENVY "${CMAKE_SOURCE_DIR}/bin/envy")
endif()
```

```python title="build/BUILDCONFIG.gn"
script_ext = ""
if (host_os == "win") {
  script_ext = ".bat"
}

envy_tools = exec_script("//gntools/envy_tools.py",
                         [ "--envy-bin", rebase_path("//bin/envy${script_ext}") ],
                         "json",
                         envy_inputs)
```

```makefile title="Makefile"
ENVY := ./bin/envy
ifeq ($(OS),Windows_NT)
ENVY := bin/envy.bat
endif
```

Everything downstream is unchanged. `envy product --json` prints native paths, so
the values you get on Windows contain backslashes and are ready to hand to a
compiler. In CMake they work as-is. In a generated file that also treats `\` as an
escape, convert once at ingestion time:

```cmake
string(REPLACE "\\" "/" cmake_path "${raw_path}")
```

Product scripts and commands are `.exe` files on Windows, so Ninja,
`CreateProcess`, and cmd find `cmake` or `build` by bare name. A build step needs
no `call` and no `.bat` lookup to run one.

## Rules

- **Install first.** Run `envy install` before the build starts any tools, not
  during the build.
- **Never hardcode a cache path.** They contain a hash of the identity and
  options, so they move whenever a version or option changes. Always go through
  `envy product` or [`envy package`](../../reference/cli/package.md).
- **Declare the manifests as inputs.** Whatever your build system calls them,
  `CMAKE_CONFIGURE_DEPENDS`, `exec_script` inputs, or a prerequisite, a manifest
  edit has to invalidate the resolved paths.
- **Resolve at configure time, not per compile.** One `--json` call beats one
  `envy product` per target.
- **Reach for vendoring only when a path will not do.** A copy in the tree is
  more to keep correct than a resolved path. It earns that when the build system
  cannot name a file outside the project.

## See also

- [`envy product`](../../reference/cli/product.md) and [`envy package`](../../reference/cli/package.md)
- [Product Scripts](/concepts/environment/product-scripts) for the bin directory
- [Project Commands](/concepts/environment/commands) for commands that install before a build
- [`envy run`](../../reference/cli/run.md) for running a tool with no product script
- [Vendoring](/concepts/vendoring) for builds that need their inputs in the tree
