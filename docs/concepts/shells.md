---
sidebar_position: 4
title: Shells & Scripts
---

# Shells & Scripts

Whenever a verb is a string, or a function returns one, envy runs it as a shell
script. This page covers which interpreter runs it, how the script reaches that
interpreter, and how to make the interpreter itself a package the project pins.

## Where scripts come from

| Source | Example |
| --- | --- |
| A string verb | `INSTALL = "make install"` |
| A function verb returning a string | `BUILD = function(...) return "make -j" end` |
| A [`SETUP`](./specs/setup.md) pair's `CHECK` or `INSTALL` | `CHECK = "brew --version"` |
| An explicit call | `envy.run("make -j")` |

All four go through the same machinery, so everything below applies equally to
each. From envy 0.9.0, envy first replaces each `{{name}}` in the text with a
product, before any interpreter sees it. See
[Generating scripts](#generating-scripts).

A [project command](./environment/commands.md) written as a string also runs in
`DEFAULT_SHELL`.

## The default interpreter

| Platform | Default |
| --- | --- |
| macOS, Linux | `bash` |
| Windows | PowerShell |

The built-in choices are constants rather than strings:

| Constant | Valid on |
| --- | --- |
| `ENVY_SHELL.BASH` | macOS, Linux |
| `ENVY_SHELL.SH` | macOS, Linux |
| `ENVY_SHELL.CMD` | Windows |
| `ENVY_SHELL.POWERSHELL` | Windows |

Asking for one on the wrong platform is an error, not a silent fallback:

```text
shell option must be 'powershell' or 'cmd' on Windows
shell option must be 'bash' or 'sh' on POSIX
```

A manifest that wants a per-platform choice makes it explicitly, with a
[function](#a-function). All four constants exist on every platform, so a spec
can name `ENVY_SHELL.POWERSHELL` inside an `envy.PLATFORM == "windows"` branch
that never runs elsewhere.

## Working directories

A script always starts somewhere useful, so relative paths work:

| Verb | Working directory |
| --- | --- |
| [`STAGE`](./specs/stage.md) | the staging destination: `work/stage/`, or `pkg/` for a fully declarative spec |
| [`BUILD`](./specs/build.md) | `work/stage/` |
| [`INSTALL`](./specs/install.md) | `work/stage/` |
| [`SETUP`](./specs/setup.md) `CHECK` and `INSTALL` | the project root, because they act on host state |

## `DEFAULT_SHELL`

`DEFAULT_SHELL` is a manifest global. It sets the interpreter for the whole
project, and it takes four shapes.

### A built-in constant

```lua title="envy.lua"
DEFAULT_SHELL = ENVY_SHELL.SH
```

### A file-based interpreter

envy writes the script to a temporary file and runs the interpreter on it:

```lua title="envy.lua"
DEFAULT_SHELL = { file = "/usr/bin/tclsh", ext = ".tcl" }
```

`file` is the interpreter. A string is shorthand for a one-element argv array,
and the array form carries flags:

```lua
DEFAULT_SHELL = { file = { "/usr/bin/python3", "-u" }, ext = ".py" }
```

`ext` is required. It names the temporary script's extension. That matters on
Windows, where interpreters and the shell often key on it.

### An inline interpreter

The script is passed as the final command-line argument instead of a file:

```lua title="envy.lua"
DEFAULT_SHELL = { inline = { "/usr/bin/python3", "-c" } }
```

### A function

Called lazily, the first time something needs a shell:

```lua title="envy.lua"
DEFAULT_SHELL = function()
  if envy.PLATFORM == "windows" then return ENVY_SHELL.POWERSHELL end
  return ENVY_SHELL.BASH
end
```

A bare function cannot name a package, because it has no dependency to
authorize against. To point at an interpreter envy installs, use the
`{ DEPENDS, SHELL }` form in [the next section](#bootstrapping-a-custom-shell).

## How a custom shell is invoked

The two custom modes differ only in how the script reaches the interpreter:

| Mode | What envy runs | Use it when |
| --- | --- | --- |
| `file` | `<argv...> <temp-script-path>` | The interpreter takes a script file, like `tclsh script.tcl`. |
| `inline` | `<argv...> <script text>` | The interpreter has a "run this string" flag, like `python3 -c`. |

Built-in shells behave like `file` mode. envy writes the script out and runs
`bash <path>`.

Two consequences worth knowing. In `file` mode the script exists on disk while
it runs, so `$0` and traceback line numbers refer to a real file. In `inline`
mode the whole script is one argv element, so very large generated scripts can
run into the platform's argument-length limit.

## Bootstrapping a custom shell

The point of a custom shell is to stop assuming anything about the host. A
project that writes its build logic in Python should not care which Python the
machine has, or whether it has one at all.

Package the interpreter, then name it with the `{ DEPENDS, SHELL }` form:

```lua title="envy.lua"
-- @envy schema "1"
-- @envy version "0.9.0"
-- @envy bin "bin"
-- @envy platforms "all"
-- @envy deploy "true"

BUNDLES = {
  envy = {
    identity = "envy.package-specs@r3",
    source = "https://github.com/envy-package-manager/package-specs.git",
    ref = "ded36a39bbf13744f5a0e539f2f4741fecb61dd0",
  },
}

PACKAGES = {
  { spec = "envy.python@r1", bundle = "envy",
    options = { version = "3.13.14", release = "20260623", provide_python3 = true } },

  { spec = "acme.codegen@r0", source = envy.abspath("envy/acme.codegen.lua") },
}

DEFAULT_SHELL = {
  DEPENDS = { "envy.python@r1" },
  SHELL = function()
    return { file = { envy.product("python3") }, ext = ".py" }
  end,
}
```

Every string verb in the project now runs under the pinned interpreter, so a
spec's verbs are Python:

```lua title="envy/acme.codegen.lua"
-- @envy schema "1"
IDENTITY = "acme.codegen@r0"

FETCH = "https://vendor.example/codegen-2.1.tar.gz"
STAGE = { strip = 1 }

BUILD = [[
import pathlib, sys
for src in pathlib.Path("templates").glob("*.in"):
    out = src.with_suffix(".c")
    out.write_text(src.read_text().replace("@VERSION@", "2.1"))
    print(f"generated {out}", file=sys.stderr)
]]
```

### The rules

- **`DEPENDS` names packages the manifest already declares.** Entries are
  [queries](../reference/cli/index.md#package-queries) against `PACKAGES`, the
  same matching the CLI uses. An entry that matches nothing is an error that
  names it, and so is one matching two different packages. Two `PACKAGES` entries
  that collapse onto one package, as `envy.subproject` composition produces,
  count once.
- **`DEPENDS` requires `SHELL` to be a function.** A value form is read before
  any package exists, so it could never name one, and envy says
  `DEFAULT_SHELL DEPENDS requires SHELL to be a function`. A wrapper carrying
  `DEPENDS` with no `SHELL` at all gets the same error from envy 0.3.1 on.
  Earlier versions read the wrapper's own keys as a custom shell and dropped
  `DEPENDS`, so a misspelled `SHELL` silently changed what every verb ran under.
- **Root manifest only.** `DEFAULT_SHELL` is read from the root manifest's
  globals, so a subproject that sets one is an error unless the root assigns
  the same value:

  ```text
  error: envy.subproject: /src/libs/common/envy.lua sets DEFAULT_SHELL, which
         is read only from the root manifest; assign it there (e.g.
         DEFAULT_SHELL = envy.subproject(...).DEFAULT_SHELL)
  ```

  `VENDOR_ROOT` works the same way. `PACKAGE_DEPOTS` is also root-only, but a
  subproject's is ignored instead of failing. See
  [`envy.subproject`](../reference/lua-api.md#envysubprojectdir).
- **`envy.product` and `envy.package` both work inside `SHELL`.** envy
  synthesizes a consumer for the manifest-wide shell, holding an edge to each
  `DEPENDS` entry. It shows up in traces as `envy.DEFAULT_SHELL@v1`. A bare
  function with no `DEPENDS` has no such edges, so `envy.product` there fails.
- **The interpreter is installed first.** The first string verb that needs a
  shell waits for the whole `DEPENDS` closure to complete, then the shell
  resolves once, and only then does that verb run.
- **Resolution happens once, lazily.** The function is called on the first
  request for a shell, not while the manifest loads. Since envy 0.3.1 the
  `DEPENDS` closure is installed just as lazily, so a command that runs no
  string verb never installs the interpreter. `envy install --sync-only` is the
  usual case: it resolves the graph, validates `DEPENDS`, and writes product
  scripts without fetching a byte of Python.
- **Strong references only.** A weak or product reference inside the `DEPENDS`
  closure is refused with `DEFAULT_SHELL dependency closure must use strong
  dependencies`, because that closure can be needed before the resolution pass
  that would settle it.

:::warning[The bootstrap exception]
The `DEPENDS` closure supplies the shell, so it cannot consume it. The
interpreter package and everything it depends on run their own string verbs under
the platform built-in, transitively. Without that carve-out, installing Python
would require Python.

The same carve-out covers every other package that runs before the manifest
shell can exist:

- A [`source.dependencies`](./dependencies/fetch-dependencies.md) member and its
  closure, which run their phase ladders during resolution.
- A [`PACKAGE_DEPOTS`](./depots.md) `DEPENDS` member and its closure.
- Lua running in the manifest's own state: a manifest bundle's `source.fetch`, a
  `PACKAGE_DEPOTS` `FETCH`, and the `SHELL` function itself.

`envy.run` in any of those gets the platform built-in. Before envy 0.3.1 the
carve-out reached only the `DEPENDS` closure, and the other three could deadlock
against the shell they were needed to produce.
:::

### Overriding one verb instead of the project

`envy.run` takes the same shapes as `DEFAULT_SHELL`, so a single verb can use a
different interpreter without changing the project default:

```lua
DEPENDENCIES = { { product = "python3" } }

BUILD = function(install_dir, stage_dir, fetch_dir, tmp_dir, opts)
  envy.run("print('generating')", {
    shell = { file = { envy.product("python3") }, ext = ".py" },
  })
end
```

Use this for a project that is mostly shell with one Python step, and inside the
interpreter's own spec, where the carve-out applies.

## `envy.run`

For explicit process control from a function verb:

```lua
envy.run("make -j")                                  -- one script
envy.run({ "cd build", "cmake --build ." })          -- array of successive lines

local r = envy.run("git rev-parse HEAD", { capture = true })
envy.info("head is " .. r.stdout)
```

`envy.run` takes shell script text rather than an argv array. An array argument
is joined with newlines into one script. The return value is
`{ exit_code, stdout, stderr }`, and `stdout` and `stderr` are populated only
when requested.

| Option | Default | Effect |
| --- | --- | --- |
| `capture` | `false` | Return `stdout` and `stderr` as strings. |
| `check` | `true` | A non-zero exit raises. Set `false` to inspect `exit_code` yourself. |
| `quiet` | `false` | Do not log the command or its output. |
| `interactive` | `false` | Give the child the terminal and stream its output, for `sudo` prompts and license agreements. |
| `cwd` | the verb's directory | Run somewhere else. |
| `env` | inherited | Extra environment variables, over the phase's environment. See [Package Environment](./environment/package-env.md#in-builds). |
| `shell` | `DEFAULT_SHELL` | Override the interpreter for this call. |

`check = false` with `capture = true` is the standard way to write a
[`SETUP`](./specs/setup.md) `CHECK`. There, a non-zero exit is an answer rather
than a failure:

```lua
CHECK = function(pkg_dir, opts)
  local r = envy.run("dpkg-query -W " .. table.concat(opts.packages, " "),
                     { capture = true, quiet = true, check = false })
  return r.exit_code == 0
end
```

## Generating scripts

A function verb builds its script with ordinary Lua strings. Products go in as
`{{name}}`, and any other value goes in with `..`:

```lua
DEPENDENCIES = { { product = "cmake" } }

BUILD = function(install_dir, stage_dir, fetch_dir, tmp_dir, opts)
  return "{{cmake}} -S . -B out -DCMAKE_INSTALL_PREFIX=" .. install_dir .. "\n" ..
         "{{cmake}} --build out --target install -j " .. (opts.jobs or 4)
end
```

From envy 0.9.0, envy reads every script for `{{name}}` before any interpreter
does, so placeholders expand the same way in every shell, comments included.
`{{` always starts a product name. To write the text `{{x}}`, as a Go template
or a `docker --format` string needs, write `{{{{x}}}}`. A name the spec cannot
reach is an error rather than an empty string:

```text
error: acme.tool@r0 BUILD: pkg 'acme.tool@r0' does not declare product dependency on 'cmake'; for the braces themselves write '{{{{cmake}}}}'
```

A custom shell has no quoting rules envy knows. There, a path product and the
`{{{{x}}}}` escape expand, and a [command product](./specs/products.md#commands)
is an error:

```text
error: acme.tool@r0 BUILD: '{{yarn}}' is a command product, and a custom shell has no quoting envy knows; only path products expand there
```

See [Naming products in scripts](./specs/products.md#naming-products-in-scripts)
for how each kind of product is written into the text.

## How each built-in is invoked

envy writes the script to a temporary file and runs an interpreter over it. The
exact invocation matters when a script behaves differently than it does in your
terminal:

| Constant | Command | Temp file |
| --- | --- | --- |
| `ENVY_SHELL.BASH` | `bash -e`, or `$BASH -e` when that is set | no extension |
| `ENVY_SHELL.SH` | `/bin/sh -e` | no extension |
| `ENVY_SHELL.POWERSHELL` | `%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe -NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File` | `.ps1` |
| `ENVY_SHELL.CMD` | `%SystemRoot%\System32\cmd.exe /D /V:ON /S /C` | `.cmd` |

From envy 0.9.0, envy runs both Windows interpreters by their System32 path, so
a `powershell.exe` or `cmd.exe` in the working directory or on `PATH` never
stands in for them. PowerShell here is Windows PowerShell 5.1, not `pwsh`.

Two consequences on Windows worth knowing up front. `-NoProfile` means your
PowerShell profile does not run, so a function or alias you defined there is not
available to a spec. `-NonInteractive` means a script that prompts fails instead
of hanging, which is what `envy.run(..., { interactive = true })` is for.

### Fail-fast is arranged differently per platform

POSIX gets `-e` from the interpreter itself, so a failing command stops the
script no matter what `check` says. `check` only decides whether envy raises.

Windows has no `-e`, so envy adds it. With `check = true`, which is the default:

- **PowerShell** runs the whole script as one script block, so here-strings, an
  `else` on its own line, and backtick continuations parse as written. envy sets
  `$ErrorActionPreference = 'Stop'`, so an uncaught cmdlet error stops the
  script. An error the script catches with `try` or silences with
  `-ErrorAction SilentlyContinue` does not. envy also uses PowerShell's own
  parser to add an exit-code check after every statement, so a native program
  that exits non-zero stops the script with that code. Statements inside a
  `class` body or a `data` section get no check. A script that does not parse
  runs none of its statements.
- **cmd** gets `@echo off`, `setlocal enabledelayedexpansion`, and
  ` || exit /b !errorlevel!` appended to every line that is not blank, a label, a
  `rem` or `::` comment, an `@echo off`, or an `exit`.

With `check = false` envy adds no checks, so a Windows script keeps going after
a failing statement while the POSIX one still stops at it. If a multi-line script
has to behave identically on both, write the error handling yourself rather than
relying on the interpreter.

## Failure semantics

- A non-zero exit fails the verb, which fails the package, unless it came from
  `envy.run` with `check = false`.
- A signal always fails, and the error names it.
- The failure message carries the script text and captured output. A build that
  dies on line 30 of a generated script shows you the script.
- On failure envy removes `pkg/` and `work/` and keeps `fetch/`. The next run
  starts the verb over. See
  [the lifecycle](./specs/lifecycle.md#when-something-fails).

## See also

- [BUILD](./specs/build.md) and [INSTALL](./specs/install.md) for the verbs most likely to be scripts.
- [SETUP](./specs/setup.md) for scripts that run against the host.
- [Projects & Manifests](./projects.md) for where `DEFAULT_SHELL` lives.
- [Lua API](../reference/lua-api.md) for the full `envy.*` surface.
