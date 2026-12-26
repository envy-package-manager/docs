---
sidebar_position: 7
title: SETUP
---

# SETUP

Post-install work on the host machine, for things that cannot live inside an
immutable package directory: udev rules, OS packages, license activation, a
system daemon.

`SETUP` is a table of named CHECK/INSTALL pairs. `CHECK` asks whether the host
is already correct. `INSTALL` makes it correct. Nothing in `SETUP` runs unless a
manifest entry names the pair.

```lua
SETUP = {
  udev_rules = {
    PLATFORMS = { "linux" },
    CHECK = function(pkg_dir, opts)
      local r = envy.run("cmp -s " .. pkg_dir .. "99-jlink.rules /etc/udev/rules.d/99-jlink.rules",
                         { quiet = true, check = false })
      return r.exit_code == 0
    end,
    INSTALL = function(pkg_dir, opts)
      envy.run({
        "sudo cp " .. pkg_dir .. "99-jlink.rules /etc/udev/rules.d/",
        "sudo udevadm control -R",
      }, { interactive = true })
    end,
  },
}
```

```lua title="envy.lua: the pair runs only because the entry selects it"
PACKAGES = {
  { spec = "acme.jlink@r1", source = specs .. "acme.jlink.lua",
    options = { version = "9.30" },
    setup = { "udev_rules" } },
}
```

## Pair fields

| Field | Required | Meaning |
| --- | --- | --- |
| `CHECK` | yes | Is the host already satisfied? |
| `INSTALL` | yes | Make it satisfied. |
| `PLATFORMS` | no | Restrict the pair, for example `{ "linux" }`. A pair that does not match is skipped rather than failed. |
| `DEPENDS` | no | Names of sibling pairs that must complete first. Unknown names and cycles are rejected when the spec loads. |

Any other field is an error, and so is a top-level `CHECK` outside a pair. Pair
names may contain alphanumerics, `_`, `.`, and `-`.

## Verb shapes

| Verb | string | function |
| --- | --- | --- |
| `CHECK` | Shell command. Exit 0 means already satisfied. | `CHECK(pkg_dir, opts)` returning `true` or `false`, or a string that runs as a shell command whose exit status decides. |
| `INSTALL` | Shell script. | `INSTALL(pkg_dir, opts)` returning nothing, or a string that runs as a shell script. |

From envy 0.9.0, a pair's strings name products as `{{name}}`, the same as a
string verb. envy checks them for every selected pair before any pair runs. A
pair probes the host, so its scripts do not get the project's bin directory on
`PATH`. See [Naming products in scripts](./products.md#naming-products-in-scripts).

`pkg_dir` is the installed package directory, with a trailing separator, for a
cache-managed package. It is `nil` for a [user-managed](./user-managed.md) one,
which has no package tree.

Both verbs run with the working directory set to the project root rather than a
cache directory, because host state is the subject.

A `CHECK` as a bare string is often enough:

```lua
SETUP = {
  brew = {
    CHECK = "brew --version",
    INSTALL = function(pkg_dir, opts)
      envy.run({
        "sudo -v",
        'curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh | bash',
      }, { env = { NONINTERACTIVE = "1" }, interactive = true })
    end,
  },
}
```

Pass `interactive = true` to `envy.run` when the command needs the terminal, for
example a `sudo` password prompt or a license agreement. Output streams through
instead of being captured.

envy gives the child the terminal for as long as it runs, and prints nothing
else meanwhile. Without `interactive`, a script has no standard input, so one
that waits for an answer fails instead of hanging.

## How a pair executes

1. Platform filter. A `PLATFORMS` mismatch skips the pair.
2. `CHECK`. If satisfied, nothing runs.
3. Lock. envy takes a cross-process lock for this `(package, pair)`, so two
   concurrent `envy install` runs cannot both install the same udev rule.
4. `CHECK` again, because the other process may have just done the work.
5. `INSTALL`.
6. `CHECK` once more, from envy 0.10.0. If it still says no, envy warns:

   ```text
   warning: [acme.jlink@r1] SETUP.udev_rules.CHECK is still not satisfied after INSTALL; every install will run it again
   ```

A pair is therefore idempotent, and `CHECK` is the only re-run gate. Nothing
about a pair is cached, so every `install` re-asks the question. Keep `CHECK` a
fast query rather than a full audit.

While `INSTALL` runs, its row shows the package's `[identity]` and the spec's
[`DISPLAY`](../../reference/spec-globals.md#display). On success the row goes
away and the package row says `setup complete`. On failure the row keeps its
last output, and the error names the pair:

```text
error: SETUP.brew.INSTALL shell script failed for acme.brew@r0 (exit code 4)
Command: brew update
--- stderr ---
Error: Another active Homebrew update process is already in progress.
error: failed: acme.brew@r0 (SETUP.brew)
```

## Selection lives in the manifest

Pairs are opt-in per project, by name:

```lua title="nothing runs: the pairs are available but unselected"
PACKAGES = {
  { spec = "acme.jlink@r1", source = specs .. "acme.jlink.lua",
    options = { version = "9.30" } },
}
```

```lua title="udev rules on a developer machine, but not on a CI runner"
PACKAGES = {
  { spec = "acme.jlink@r1", source = specs .. "acme.jlink.lua",
    options = { version = "9.30" },
    setup = not os.getenv("CI") and { "udev_rules" } or nil },
}
```

Selections union across everyone who asks. A spec can demand a pair from one of
its own dependencies:

```lua
DEPENDENCIES = {
  { spec = "acme.brew@r0", source = "acme.brew.lua", setup = { "brew" } },
}
```

So a spec that installs a Homebrew formula can insist Homebrew exists first,
without the project needing to know. Selecting a pair also selects everything it
`DEPENDS` on.

A package envy needs before it has read every spec takes selections from the
manifest only. That covers a [fetch dependency](../dependencies/fetch-dependencies.md),
a `PACKAGE_DEPOTS` or `DEFAULT_SHELL` dependency, and anything those depend on.
From envy 0.4.13 a spec that selects a pair on one is an error naming the spec,
the pair, and why the package is needed early. Select the pair in the package's
`PACKAGES` entry instead.

## Per-platform pairs

One spec can carry a pair per platform and let the filter decide. `PLATFORMS` on
the pair is independent of the spec's own:

```lua
SETUP = {
  udev_rules = {
    PLATFORMS = { "linux" },
    CHECK = "test -f /etc/udev/rules.d/99-acme.rules",
    INSTALL = "sudo cp packaging/99-acme.rules /etc/udev/rules.d/",
  },

  driver = {
    PLATFORMS = { "windows" },
    CHECK = 'pnputil /enum-drivers | Select-String -Quiet "acme.inf"',
    INSTALL = function(pkg_dir, opts)
      envy.run('pnputil /add-driver "' .. envy.path.join(pkg_dir, "driver", "acme.inf") .. '" /install',
               { interactive = true })
    end,
  },
}
```

A manifest can then select `{ "udev_rules", "driver" }` unconditionally, and each
runs only where it applies. Remember that the strings run under the platform
default interpreter, bash on POSIX and PowerShell on Windows, so
`Select-String` and `test -f` never meet each other. Anything needing elevation,
`sudo` or a UAC prompt, wants `interactive = true`.

## Selection does not change identity

A pair selection is not part of the package's identity or hash. The same cached
package, and the same depot artifact, serves a machine that selected
`udev_rules` and one that did not. The selection only decides which host-side
questions get asked.

[Options](./options.md) behave the opposite way. Change an option and you get a
different package. Change a setup selection and you get the same package,
checked differently.

## Pure-setup specs

A spec can be nothing but pairs, with no fetch, no build, and nothing cached.
That is a [user-managed](./user-managed.md) package: Homebrew itself, apt
packages, a kernel module.

## See also

- [User-Managed Packages](./user-managed.md) for specs that are only `SETUP`.
- [Shells & Scripts](../shells.md) for `envy.run` options, including `interactive`.
- [Package Entries](../projects#package-entries) for the `setup = { ... }` field.
