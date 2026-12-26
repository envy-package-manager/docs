---
sidebar_position: 10
title: Products
---

# Products

A product is a named capability a package offers. Consumers ask for the name,
such as `cmake` or `doctest_cpp_h`, and envy answers with a concrete path or
value. Nothing hardcodes a cache path, so the cache can stay content-addressed
and disposable.

```lua
PRODUCTS = {
  cmake = "bin/cmake" .. envy.EXE_EXT,
  ctest = "bin/ctest" .. envy.EXE_EXT,
}
```

Values are relative to the package directory. envy resolves them against `pkg/`
when queried.

:::warning[A product is not necessarily a script]
Executable products get [product scripts](../environment/product-scripts.md)
in the project's bin directory. But a product can be any named value: a header
path for a header-only library, a shared library, a data directory, an apt
package name. Mark those `script = false`. They get no script, and consumers
reach them through `envy product <name>`, `{{name}}` in a script, or
`envy.product(name)`. Header-only packages need no bin-directory tricks.
:::

## Declaring products

### Table with string values, for executables

```lua
PRODUCTS = { gn = "gn" .. envy.EXE_EXT }
```

The string shorthand means `{ value = <string>, script = true }`.

### Table with table values, for everything else

```lua
PRODUCTS = {
  doctest_cpp_dir = { value = ".", script = false },
  doctest_cpp_h = { value = "doctest.h", script = false },
}
```

| Field | Meaning |
| --- | --- |
| `value` | A path relative to the package directory, or a raw value for [user-managed](./user-managed.md) packages. Required unless the product is a [command](#commands). |
| `command` | An argv instead of a path, or a function returning one. See [Commands](#commands). Requires envy 0.8.0, and 0.9.0 for a function. |
| `script` | Write a product script for it into the bin directory. Defaults to `true`. |
| `platforms` | Which platforms have the product, for example `{ "windows" }`. See [Platforms](./platforms.md#how-1-2-and-4-combine). |

From envy 0.10.0 any other field is an error that lists these.

Directory products and file products are both common. A build system usually
wants the include directory, while a dependency edge wants the file.

### Product names

A key is printable ASCII with no whitespace, no quotes, and none of
`` $ % \ ! ` { } ``. A key with a product script also names a file in the bin
directory of every OS the project serves, so from envy 0.9.0 it follows the
file-name rules on [Product Scripts](../environment/product-scripts.md). For
example, it cannot start with `-`, end in `.exe` or `.bat`, or be `envy` or
`bash`. A
`script = false` key skips those rules. A key that breaks one fails when the
spec loads:

```text
error: PRODUCTS key 'gn.bat' ends in '.bat', the bin-dir name of another product's Windows file in spec 'acme.gn@r0'
```

### Function, computed from options

`PRODUCTS(opts)` returns the table. Use it when the layout depends on an option,
or to generate one product per list element:

```lua
-- One product per requested tool.
PRODUCTS = function(opts)
  local result = {}
  for _, tool in ipairs(opts.tools) do
    result[tool] = tool .. envy.EXE_EXT
  end
  return result
end
```

```lua
-- Claim the bare `python3` name only if this project asked for it, so several
-- interpreters can coexist. Each also provides its own `python3.13`.
PRODUCTS = function(opts)
  local python = ((envy.PLATFORM == "windows") and "install/" or "install/bin/")
      .. "python" .. envy.EXE_EXT

  return {
    python = opts.provide_python and python or nil,
    python3 = opts.provide_python3 and python or nil,
    ["python" .. opts.version:match("^(%d+%.%d+)")] = python,
  }
end
```

Setting a key to `nil` omits it, which is how an option turns a product on and
off.

```lua
-- Vendor layout differs enough per platform that the whole table is computed.
PRODUCTS = function(opts)
  local products = ({
    darwin  = { aws = "aws-cli/aws" },
    windows = { aws = "Amazon/AWSCLIV2/aws.exe" },
    linux   = { aws = "bin/aws" },
  })[envy.PLATFORM]
  assert(products, "unsupported platform: " .. envy.PLATFORM)
  return products
end
```

### Commands

From envy 0.8.0, a product can be a command line instead of a path. Use it for
a script that runs under another product's interpreter, or for a tool that
always needs fixed flags. Each `{{name}}` in the list is another product:

```lua
DEPENDENCIES = { { product = "java" } }

PRODUCTS = {
  ["gradle.jar"] = { value = "lib/gradle.jar", script = false },
  gradle         = { command = { "{{java}}", "-Xmx2g", "-jar", "{{gradle.jar}}" } },
}
```

`gradle build` runs `java -Xmx2g -jar .../lib/gradle.jar build`. envy fills
in the names each time the command runs, so nothing is written into the package.

- A command takes `command` in place of `value`. `script` and `platforms` work
  the same as for a path.
- Every `{{name}}` must be a product of this package or of a package it depends
  on, directly or not. envy checks this when it resolves the graph, so a typo
  fails early:

  ```text
  error: Product 'yarn' in spec 'acme.yarn@r0' runs '{{nod}}', but nothing in its dependency closure provides 'nod'
  ```

- A path product can sit inside an element, as in `--node={{node}}`. A command
  product must fill a whole element, and its arguments are spliced in. A command
  that reaches itself is an error.
- The first element is the program. An absolute path runs as is. A bare name is
  searched on `PATH`. A relative path is an error in a cache-managed spec, so
  join the file to `pkg_dir` in a function instead.

From envy 0.9.0, `command` can be a function. It gets the same arguments as
[`ENV`](../environment/package-env.md): `pkg_dir`, `pkg_state_dir`, and a copy
of the options. It returns the list. This is how a command reaches its own
files without declaring them as public products:

```lua
DEPENDENCIES = { { product = "node" } }

PRODUCTS = {
  yarn = { command = function(pkg_dir, pkg_state_dir, opts)
    return { "{{node}}", pkg_dir .. "lib/yarn.cjs",
             "--cache-folder=" .. envy.path.trim(pkg_state_dir) }
  end },
}
```

envy calls the function each time it needs the command: when the tool runs, when
it lists products, and when it validates the graph. That is often before the
package installs, so build strings from the arguments and never read files from
the payload. `pkg_dir` is `nil` for a user-managed package. Trim a directory that
ends an argument with [`envy.path.trim`](../../reference/lua-api.md#paths),
because PowerShell 5.1 cannot pass a trailing `\` next to a space.

`envy product yarn` prints the command line, quoted for the platform's shell.
`envy product --json` lists it as an array. A spec runs it by writing `{{yarn}}`
in a script, as the next section shows. `envy.product` returns paths only, so it
refuses a command product.

## The four consumption surfaces

| Surface | How | Who uses it |
| --- | --- | --- |
| Product script | `cmake` | humans, Makefiles, build steps, anything expecting a normal executable |
| Placeholder | `{{cmake}}` in a script envy runs | other specs' string verbs, SETUP pairs, `envy.run` |
| CLI | [`envy product cmake`](../../reference/cli/product.md), `envy product --json` | build-system glue, scripts, `envy run` users |
| Lua | `envy.product("ninja")` | other specs' Lua code, during `BUILD` and `INSTALL` |

Asking for a product installs its provider on demand, which is why a product
script works on a machine that has never installed anything. The script calls
[`envy bin`](../../reference/cli/bin.md), and the package installs before the
tool runs.

## Naming products in scripts

From envy 0.9.0, a script that envy runs names a product as `{{name}}`. envy
replaces each one before any shell reads the text:

```lua
DEPENDENCIES = { { product = "cmake" }, { product = "ninja" } }

BUILD = [[
{{cmake}} -B out -G Ninja -DCMAKE_MAKE_PROGRAM={{ninja}} -DCMAKE_BUILD_TYPE=Release
{{ninja}} -C out
]]
```

Placeholders work in string `STAGE`, `BUILD`, and `INSTALL` verbs, in a string a
verb function returns, in a [SETUP](./setup.md) pair's `CHECK` and `INSTALL`
strings, and in the script passed to [`envy.run`](../../reference/lua-api.md#processes).
The script never names a cache path, so it works wherever the cache lives.

- **A name resolves the way `envy.product` does.** It is one of the spec's own
  products, or a product of any package in its dependency closure, reached
  through a dependency whose `needed_by` the current phase has reached. The
  default `needed_by` is `build`. A name outside the closure fails, naming it:

  ```text
  error: acme.tool@r0 BUILD: pkg 'acme.tool@r0' does not declare product dependency on 'ninja'; for the braces themselves write '{{{{ninja}}}}'
  ```

- **A path product becomes its path, unquoted.** It reads the same inside a
  word, inside quotes, or in a heredoc, and a trailing separator is dropped. A
  cache path must hold only letters, digits, and `/ : . _ + @ ~ -`, plus `\` on
  Windows, so it needs no quoting. A cache root with a space in it is an error
  that says to move the cache with `--cache-root` or `ENVY_CACHE_ROOT`. On
  Windows, an account name with a space puts one in the default cache root. A
  user-managed value goes in as written.
- **A command product becomes its argv, quoted for the shell.** It has to fill
  whole words, so `{{yarn}} install` and `$({{yarn}} bin)` work, while
  `"{{yarn}}"` and `X={{yarn}}` are errors.
- **`{{{{x}}}}` is the text `{{x}}`.** Use it for a template language that
  shares the syntax, such as `docker ps --format '{{{{.ID}}}}'`. Text that may
  hold `{{` from elsewhere belongs in `envy.run`'s `env`, which envy does not
  expand.
- **A custom shell takes path products only.** envy does not know how to quote
  for a [custom `DEFAULT_SHELL`](../shells.md), so a command product there is an
  error.
- **Mistakes fail early.** When a package is not in the cache, envy checks the
  placeholders in its string verbs before it fetches anything, and checks the
  selected SETUP strings before any pair runs.

To use a product from Lua code rather than from script text, call
`envy.product(name)`. It returns the same path as a string, under the same
rules:

```lua
DEPENDENCIES = { { product = "doctest_cpp_h" } }

BUILD = function(install_dir, stage_dir)
  envy.copy(envy.product("doctest_cpp_h"),
            envy.path.join(stage_dir, "third_party", "doctest.h"))
end
```

### Bare names on `PATH`

A build often runs scripts the spec did not write, such as a Makefile or a
project's own Python, which call tools by bare name. From envy 0.9.0, envy puts
the project's bin directory on `PATH` for `FETCH`, `STAGE`, `BUILD`, and
`INSTALL`, behind the `PATH` of the dependencies' `ENV`. A Makefile calling
`ninja` then runs the ninja that `{{ninja}}` would. It runs in the build's own
environment, with no activation and no install.

A name the phase may not run is whatever `PATH` finds past the bin directory,
as if no script were there. That covers a product outside the closure and the
package's own product before `INSTALL` writes it. Spec fetches, SETUP pairs, and
packages that build during resolution do not get the bin directory. Neither
does a build run from a variant manifest, such as `--manifest ci.lua`, whose bin
directory has no `envy.lua` above it, since every script there would fail.

A build that records where it found a tool records the bin directory. Hand such
a build the path instead:

```lua
BUILD = [[./Configure PERL={{perl}} && make -j]]
```

## envy checks that products exist

From envy 0.9.2, a package that installs must contain its products. After
`INSTALL`, every path product this OS gets must exist in the package directory
as written. On Windows the value includes the extension, which is why
executables add `envy.EXE_EXT`. A missing product fails the package, and
envy names every one it could not find:

```text
error: local.hello@r0: product 'greeting' names share/greeting.txt, which INSTALL did not produce
local.hello@r0: product 'hello' names bin/helo, which INSTALL did not produce
```

The package stays uninstalled, so the next run builds it again. A
[command](#commands) function is checked too: each argument it returns under
`pkg_dir` must exist, unless the argument holds a glob character or a path-list
separator.

envy checks only what it builds. A cache hit, a [depot](../depots.md) import,
and [`envy import`](../../reference/cli/import.md) are trusted. Products for
other OSs and [user-managed](./user-managed.md) values are not checked.

## Resolution rules

- Product names are global within a project. On any one platform, `cmake` means
  one thing.
- Two packages providing the same product name on one platform is an error. There
  are no priority rules and no tie-breaks. Options exist so that a spec can
  decline to claim a generic name, as in the `provide_python3` example above.
- From envy 0.10.0, packages for different platforms can share a name. A package
  whose entry says `platforms = { "darwin" }` and another whose entry says
  `platforms = { "windows" }` can both provide `python`.
- A product exists only on its [platforms](./platforms.md#how-1-2-and-4-combine).
  Elsewhere `envy product`, its product script, and `{{name}}` all refuse it.
- User-managed products are raw values rather than paths, because there is no
  cache directory to resolve against.

## Depending on a product

An entry can name a product instead of an identity, which says "I need whatever
provides `ninja`" without naming a spec:

```lua
DEPENDENCIES = { { product = "ninja" }, { product = "cmake" } }
```

See [Declaring Dependencies](../dependencies/declaring.md).

## See also

- [Product Scripts](../environment/product-scripts.md) for how product scripts are written and pruned.
- [`envy product`](../../reference/cli/product.md) for the CLI surface.
- [Build Systems](../../guides/integrations/build-systems.md) for consuming products from CMake, Bazel, and others.
