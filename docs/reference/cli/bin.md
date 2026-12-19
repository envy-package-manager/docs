---
sidebar_position: 3
title: envy bin
---

# `envy bin`

Run a name from the project's bin directory. Every
[product script](/concepts/environment/product-scripts) calls it: `bin/cmake`
is `envy bin cmake`, and `bin\cmake.exe` hands off to the same command. Requires
envy 0.9.0.

A name runs its [command](/concepts/environment/commands) if the manifest's
`COMMANDS` declares one, and its [product](/concepts/specs/products) otherwise.
Either way envy installs what the tool needs, then runs it in the project's
activation.

## Usage

```
envy bin [--product|--command] [--manifest=<path>] <name> [-- <args>...]
```

## Arguments and flags

| Argument or flag | Meaning |
| --- | --- |
| `name` | A product or `COMMANDS` name. Required. |
| `args` | Arguments for the tool, after `--`. |
| `--manifest <path>` | Use this manifest instead of [discovery](/concepts/projects#manifest-discovery). |
| `--product` | Run the product, never a command. Excludes `--command`. |
| `--command` | Run the command, never a product. Fails where the name would mean a product. |

Which one runs:

| `COMMANDS` declares the name | Unqualified | `--product` | `--command` |
| --- | --- | --- | --- |
| no | the product | the product | error |
| yes | the command | the product | the command |
| yes, but not on this OS | nothing, exit 0 | the product | nothing, exit 0 |
| yes, and the same command is already running above this call | the product | the product | error |

So a wrapper that ends up calling its own name, such as a `cmake` command whose
script runs a build that calls `cmake`, reaches the real tool rather than
itself.

A name that is neither is an error:

```text
error: bin: 'nope' is neither a command nor a product on this host
```

## Running a product

envy installs the provider and its dependencies, then runs the tool with the
arguments after `--`:

- **In the project's activation.** The tool gets the bin directory on `PATH`,
  `ENVY_PROJECT_ROOT`, and every installed package's
  [`ENV`](/concepts/environment/package-env). A caller already in this project's
  activation keeps its environment, plus any of the tool's own `ENV` it lacks.
  Any other caller gets a fresh activation for the tool.
- **With stdout to itself.** envy's messages, and anything a spec prints while
  installing, go to stderr. A cache hit prints nothing, so `$(cmake --version)`
  captures only what cmake prints.
- **With its own exit code.** On macOS and Linux envy replaces itself with the
  tool. On Windows it waits and returns the tool's code. A `.bat` or `.cmd`
  program runs through `cmd.exe`.
- **On host packages only**, as [`install`](./install.md) resolves them.

A [command product](/concepts/specs/products#commands) runs its argv with your
arguments appended. A program given as a relative path, such as a user-managed
value, is resolved from the project root. A bare name is searched on `PATH`,
skipping the bin directory's own entry for that name.

## Running a command

A command first runs its `install` pass, if it declares one, and installs every
product it names. The tool then runs in the project's activation with the `ENV`
of those packages. stdout and the exit code are the command's. A string command
runs in the manifest's [`DEFAULT_SHELL`](/concepts/shells), so its exit code is
the shell's. See [Project Commands](/concepts/environment/commands) for the
forms and fields.

## Inside a build

Under `@envy deploy "true"`, a package's build steps find product scripts by
bare name, because envy puts the bin directory on their `PATH`. Called from a
build step, `envy bin` runs what `{{name}}` would expand to in that step, with
the caller's environment and working directory. It activates nothing and
installs nothing.

Commands never run inside a build. A name the step may not use, such as one
outside the package's dependencies, is whatever `PATH` holds past the bin
directory, as if no product script were there. See
[Products](/concepts/specs/products) for which names a build step may use.

## Examples

### To run a tool when the shell hook is off

```bash
./bin/envy bin cmake -- --version
```

The same as `./bin/cmake --version`, which is the usual spelling.

### To run the product behind a command of the same name

```bash
envy bin --product cmake -- --version
```

When `COMMANDS` overrides `cmake` with a wrapper, this skips the wrapper and
runs cmake itself.

### To capture a tool's output

```bash
VERSION="$(cmake --version)"
```

```powershell
$version = cmake --version
```

Only the tool writes to stdout, so the capture holds nothing from envy, even
when the first call installs cmake.

## See also

- [Product Scripts](/concepts/environment/product-scripts) for the bin directory entries that call `envy bin`.
- [Project Commands](/concepts/environment/commands) for `COMMANDS`.
- [`envy product`](./product.md) for a product's path or command line, without running it.
- [`envy run`](./run.md) for running your own script with the bin directory on `PATH`.
