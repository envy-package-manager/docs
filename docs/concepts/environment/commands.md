---
sidebar_position: 1.5
title: Project Commands
---

# Project Commands

Every [product](/concepts/specs/products) already runs by name from the bin
directory. From envy 0.9.0, a root manifest's `COMMANDS` table gives the bin
directory more names, or puts project logic in front of a product's name.

```lua title="envy.lua"
PACKAGES = {
  { spec = "envy.cmake@r0", bundle = "envy", options = { version = "4.4.0" } },
  { spec = "envy.ninja@r0", bundle = "envy", options = { version = "1.13.2" } },
  { spec = "envy.ruff@r0", bundle = "envy", options = { version = "0.16.0" } },
}

COMMANDS = {
  cmake = { install = true },
  configure = {
    run = { "{{cmake}}", "-S", ".", "-B", "build", "-G", "Ninja",
            "-DCMAKE_MAKE_PROGRAM={{ninja}}" },
    cwd = ".",
  },
  lint = [[
{{ruff}} check .
{{ruff}} format --check .
]],
}
```

Each `{{name}}` is a product. The three entries show the three common jobs:

- `cmake` has no `run`, so it runs the cmake product. `install = true` installs
  the whole project first, so a fresh clone's first `cmake` call sets up
  everything the build will look for. See [Install before the build
  starts](/guides/integrations/build-systems#install-before-the-build-starts).
- `configure` is a new name for one cmake invocation. `cwd = "."` runs it at the
  project root, wherever the caller stands.
- `lint` is a script in the manifest's shell. It stops at the first step that
  fails.

`envy install` writes a [product script](./product-scripts.md) for each name, so
a command runs like any tool:

```shell-session
$ configure
-- The C compiler identification is AppleClang 21.0.0.21000334
-- Detecting C compiler ABI info
-- Detecting C compiler ABI info - done
-- Check for working C compiler: /usr/bin/cc - skipped
-- Detecting C compile features
-- Detecting C compile features - done
-- Configuring done (0.2s)
-- Generating done (0.0s)
-- Build files have been written to: /Users/you/work/app/build
$ lint
All checks passed!
1 file already formatted
```

The command's output and exit code are its own. envy writes only to stderr, and
a cache hit writes nothing.

## Forms

`run` takes four forms:

| `run` | What runs | For |
| --- | --- | --- |
| A list | One process, with the caller's arguments appended. | A wrapper around one tool |
| A function `(args)` | The list it returns for these arguments, with the caller's arguments appended. | A wrapper that branches on its arguments |
| A string | A script in the manifest's [`DEFAULT_SHELL`](/concepts/shells). The caller's arguments are the shell's own, `"$@"` in bash and `$args` in PowerShell. | A task with several steps |
| Absent | The product of the same name. | Install policy for a product |

A bare list, function, or string is short for `{ run = ... }`.

A list names products the way a [command product](/concepts/specs/products)
does. A path product may sit inside an element, as in
`-DCMAKE_MAKE_PROGRAM={{ninja}}`. A command product fills a whole element. On
macOS and Linux envy replaces itself with the process. On Windows envy waits for
it and returns its exit code.

A function returns a prefix. envy appends the caller's arguments, so the list it
returns never includes them. `args` is a copy:

```lua
COMMANDS = {
  test = function(args)
    if #args == 0 then return { "{{ctest}}", "--test-dir", "build" } end
    return { "{{ctest}}", "--test-dir", "build", "-R" }
  end,
}
```

`test` runs every test, and `test parser` runs the ones matching `parser`.

## Fields

| Field | Meaning |
| --- | --- |
| `run` | What runs. See [Forms](#forms). |
| `install` | What to install before the command runs. See [Installing first](#installing-first). |
| `env` | Variables for the tool. A value may name a path product as `{{name}}`. Names starting with `ENVY_` are reserved. |
| `cwd` | Where the tool runs. A relative path starts at the project root, and an absolute one is taken as written. Default: the caller's directory. |
| `platforms` | Where the command runs: `darwin`, `linux`, or `windows`, each optionally with `-x86_64` or `-arm64`. |

Any other field is an error.

A relative program, such as `scripts/gen.sh` as a list's first element, starts
at the project root. A bare program is searched on `PATH`, skipping the bin
directory's entries for the command itself and for its product, so a command
never runs itself by accident. Other relative arguments, such as `-S .`, resolve
against the tool's working directory.

### `platforms`

Off its platforms, a command's name exits 0 having done nothing. It does not
fall back to a product of the same name. One project then serves every OS:

```lua
COMMANDS = {
  lint = { run = [[{{ruff}} check .]], platforms = { "darwin", "linux" } },
}
```

To fall back to the product on some OS, declare the entry conditionally:

```lua
if envy.PLATFORM ~= "windows" then
  COMMANDS.cmake = { install = true }
end
```

An unknown platform name fails the load, so a typo cannot turn a command into a
silent no-op:

```text
error: /Users/you/work/app/envy.lua: COMMANDS["fmt"].platforms: unknown platform 'Windows'; one is darwin, linux or windows, optionally with -x86_64 or -arm64
```

## Installing first

A command always installs the products it names, with their dependencies. That
covers what a list, a string, or `env` mentions, and a function's result once it
returns. A command with no `run` installs its own product. `install` adds more:

| `install` | Before the command runs |
| --- | --- |
| Absent, `false`, or `{}` | Nothing more. |
| `true` | All of [`envy install`](/reference/cli/install). |
| A list of queries | `envy install <query>...`: each package, its dependencies, and its selected [SETUP](/concepts/specs/setup) pairs. |

A query list covers what a command runs without naming it, such as a compiler
the build finds on `PATH`. Queries match the way `envy install`'s do. A query whose
package's `platforms` leave out the host drops out quietly, so one list serves
every OS. A query that matches several packages is an error that lists them. A
query that matches nothing is an error on every host:

```text
error: /Users/you/work/app/envy.lua: COMMANDS["cmake"].install: query 'envy.ninjaa' not found in manifest
```

The install is a real `envy install`. It waits while another `envy install` of
the same manifest runs, and a failure stops the command. A command run from
inside that command's tool skips an install the outer one already covered, until
a manifest changes.

The tool runs in the project's [activation](./package-env.md#activation). It
also gets the [`ENV`](./package-env.md) of the packages it names, of its shell's
dependencies, and of what its install covered.

## Scripts and shells

A string is a script in one shell's language. One that only calls tools, like
`lint` above, runs the same in bash and PowerShell. For scripts that differ,
choose per platform in Lua.

- **bash and sh** run the script with `-e`, so it stops at the first failing
  command. `$0` is the command's name and `"$@"` its arguments.
- **PowerShell**, the default on Windows, runs the script whole and stops at the
  first statement that fails, returning its exit code. Windows PowerShell 5.1
  drops empty arguments and strips embedded quotes when it passes `$args` to a
  native program. A command that forwards arguments to one tool should be a
  list.
- **cmd** is refused, built in or custom. It parses arguments as code.
- **A custom shell** should be a file shell, which runs a copy of the script.
  An inline shell gets the script and then the arguments, and a `-c`
  interpreter evaluates those arguments as code. See [Shells](/concepts/shells).

## Rules

- **Root only.** envy reads `COMMANDS` from the root manifest. A
  [subproject's](/concepts/projects) table does nothing until the root takes
  some of it:

  ```lua
  local lib = envy.subproject("lib")
  COMMANDS = lib.COMMANDS                  -- all of them
  COMMANDS = { hi = lib.COMMANDS.hi }      -- or some
  ```

  A subproject's relative programs and `cwd` still start at the root project.
  Build its paths from the subproject's `envy.PROJECT_ROOT`.
- **A command's name wins in the bin directory.** `bin/cmake` and
  [`envy bin cmake`](/reference/cli/bin) run the command. `{{cmake}}` and
  `envy product cmake` still mean the product.
- **Inside a command, its own name runs the product.** A `ruff` command whose
  script calls `ruff` reaches the real ruff, once.
- **Builds never see commands.** A package's phases run products only. A name
  that only `COMMANDS` declares is whatever `PATH` holds past the bin directory,
  so a project's commands never change what lands in the cache.
- **`envy product` answers for products.** It lists products only. Asked for a
  command's name, it says how to run it:

  ```text
  error: product: no package on this host provides 'lint'; COMMANDS["lint"] is a command, not a product: run it with envy bin lint -- <args>
  ```

## Checks

envy checks every entry when it loads the manifest. Names follow the
[bin directory name rules](./product-scripts.md#names). Fields, placeholders,
platform names, and install queries must all be valid:

```text
error: /Users/you/work/app/envy.lua: COMMANDS["lint"] has unknown field 'platform'; fields are cwd, env, install, platforms and run
```

A whole-manifest `envy install` also refuses what would fail on every run: a
`{{name}}` that no package provides on any platform, a command product that does
not fill a whole argument, and a script its shell cannot run. The packages
install first, then the run fails:

```text
error: /Users/you/work/app/envy.lua: COMMANDS["lint"] runs '{{rufff}}', which no package provides
```

A function's result is checked each time it runs.

## In the bin directory

`envy install` writes a product script for every command, for each OS that
`@envy platforms` declares. A command's own `platforms` do not change which
files exist. Off its platforms the file is there and does nothing. Two names
that differ only by case are an error, since macOS and Windows file systems
would keep one file for both. `envy bin <name>` runs the command too.

## See also

- [Product Scripts](./product-scripts.md) for the files in the bin directory.
- [`envy bin`](/reference/cli/bin) for running a name by hand, and for
  `--command` and `--product`.
- [Products](/concepts/specs/products) for `{{name}}` and command products.
- [Shells](/concepts/shells) for `DEFAULT_SHELL`.
