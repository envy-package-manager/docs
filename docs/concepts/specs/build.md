---
sidebar_position: 5
title: BUILD
---

# BUILD

Transform the staged tree: compile, configure, generate. Prebuilt-binary specs
skip it, which is most specs.

Scripts run with the working directory set to the staging tree, `work/stage/`,
where the unpacked sources are. The files as downloaded are in `../../fetch`.

## The three shapes

| Shape | Meaning |
| --- | --- |
| omitted | No build step. |
| string | A shell script. |
| function `BUILD(install_dir, stage_dir, fetch_dir, tmp_dir, opts)` | Programmatic build. If it returns a string, that string runs as a shell script. |

There is no table form. A build is either a script or code that produces one.

### string

```lua
BUILD = "./configure && make -j"
```

Enough when nothing in the command depends on options, platform, or paths.

### function returning a script

The common middle ground: compute the script and return it.

```lua
BUILD = function(install_dir, stage_dir, fetch_dir, tmp_dir, opts)
  return "./configure --prefix=" .. install_dir .. "\nmake -j"
end
```

`install_dir` matters here. An autotools package has to be configured with its
final location, because that path is baked into the binaries. A package
configured for the staging directory and then moved is broken.

### scripts using dependency products

This is the standard way to put another package's tool into a script. Declare
the dependency, then name the product as `{{name}}`. From envy 0.9.0, envy
replaces each placeholder with the provider's absolute path before the script
runs:

```lua
DEPENDENCIES = { { product = "ninja" }, { product = "cmake" } }

BUILD = function(install_dir, stage_dir, fetch_dir, tmp_dir, opts)
  return [[
{{cmake}} -S llvm -B out -G Ninja -DCMAKE_MAKE_PROGRAM={{ninja}} -DCMAKE_BUILD_TYPE=Release
{{ninja}} -C out ]] .. table.concat(opts.tools, " ")
end
```

Nothing in the script mentions a cache path. Two rules govern a placeholder:

- The name has to be **reachable**. It is a product of this spec or of a package
  in its dependency closure. An unreachable name is an error rather than a
  lookup, because the dependency edge is what guarantees cmake exists before
  this build runs.
- The dependency's `needed_by` has to be at or before the current phase. The
  default is `build`, which is why the placeholders above work in `BUILD`. To
  name a product inside `FETCH`, declare it
  `{ product = "jf", needed_by = "fetch" }`. Without that, envy reports
  `product 'jf' needed_by 'build' but accessed during 'fetch'`.

`{{` always starts a product name, so other text that uses `{{x}}` is written
`{{{{x}}}}`. See [Naming products in scripts](./products.md#naming-products-in-scripts)
for quoting, command products, and custom shells.

The build also finds products by bare name. When the project stamps product
scripts, its bin directory is on the build's `PATH`, so a Makefile that calls
`ninja` runs the same ninja. See [Bare names on `PATH`](./products.md#bare-names-on-path).

From Lua code, `envy.product(name)` returns the same path as a string under the
same rules. `envy.package(identity)` returns a direct dependency's package
directory, for a dependency whose author never named a product.

### function doing the work directly

Return nothing and drive the build with `envy.run`. Prefer this when you need
output, exit codes, or conditional logic partway through:

```lua
BUILD = function(install_dir, stage_dir, fetch_dir, tmp_dir, opts)
  local jobs = envy.run("getconf _NPROCESSORS_ONLN", { capture = true }).stdout
  envy.run("make -j" .. jobs:gsub("%s+", ""))
end
```

See [Shells & Scripts](../shells.md) for `envy.run`'s options and for choosing
the interpreter that runs your strings.

### defined conditionally

Whether a spec builds at all can be a platform decision: build from source
where no binaries are published, and use prebuilt archives elsewhere.

```lua
if envy.PLATFORM == "darwin" then
  BUILD = function(install_dir, stage_dir, fetch_dir, tmp_dir, opts)
    return "./configure --prefix=" .. install_dir .. "\nmake -j"
  end
end
```

### On Windows

A string `BUILD` runs under PowerShell, not bash, so a script written for one
platform is not portable by accident. Three ways out, in increasing order of
commitment:

```lua
-- 1. Branch, and write both dialects.
BUILD = function(install_dir, stage_dir, fetch_dir, tmp_dir, opts)
  if envy.PLATFORM == "windows" then
    return "cmake --build . --config Release --target install"
  end
  return "make -j && make install"
end

-- 2. Pick the interpreter per call.
BUILD = function(install_dir, stage_dir, fetch_dir, tmp_dir, opts)
  envy.run("nmake install", { shell = ENVY_SHELL.CMD })
end

-- 3. Do the work in Lua, which is the same everywhere.
BUILD = function(install_dir, stage_dir, fetch_dir, tmp_dir, opts)
  envy.copy(envy.path.join(stage_dir, "bin"), envy.path.join(install_dir, "bin"))
end
```

A project that wants one dialect everywhere sets
[`DEFAULT_SHELL`](../shells.md#default_shell), which is the manifest-wide version
of option 2. `check`, on by default, works differently per platform: bash gets
`-e`, while envy adds fail-fast checks to PowerShell and cmd scripts. See
[How each built-in is invoked](../shells.md#how-each-built-in-is-invoked).

## Failure

A non-zero exit fails the verb, which fails the package. envy leaves the entry
unmarked and removes its `pkg/` and `work/` trees, so the next run starts the
build over. Downloads pinned with `sha256` are reused. Anything else downloads
again.

envy prints the script and everything it wrote:

```text
error: Build shell script failed for local.tool@r0 (exit code 2)
Command: make -j
--- stdout ---
cc -c main.c
--- stderr ---
main.c:3:10: fatal error: 'zlib.h' file not found
error: failed: local.tool@r0 (BUILD)
```

A script that fails takes the processes it left in the background with it. So
does pressing Ctrl-C.

## See also

- [STAGE](./stage.md) for the tree `BUILD` starts from.
- [INSTALL](./install.md) for turning the build result into the package.
- [Declaring Dependencies](../dependencies/declaring.md) for making a product name reachable.
