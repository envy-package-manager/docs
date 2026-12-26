---
sidebar_position: 0
title: CLI Reference
slug: /reference/cli
---

# CLI Reference

`envy` is one binary with one subcommand per workflow. Most days you need one of
them, [`install`](./install.md). The rest exist for spec authors, depot
publishers, and CI.

## Conventions

These hold for every command, so the per-command pages do not repeat them.

**Examples call `envy` by bare name.** That assumes the
[shell hook](/getting-started/shell-integration) put the project's bin directory
on `PATH`. Without the hook, run the committed bootstrap script directly, as
`./bin/envy` or `bin\envy.bat`. The two are the same program, since the bare name
resolves to that same script.

**Global flags go before the subcommand.** Write `envy --verbose install`. The
reverse, `envy install --verbose`, is a parse error. Per-command flags go after
the subcommand.

**stdout is for machines, stderr is for you.** Progress, summaries, warnings,
and errors go to stderr. The commands whose output is the answer write it to
stdout: [`product`](./product.md), [`package`](./package.md),
[`hash`](./hash.md), [`export`](./export.md),
[`merge-depot`](./merge-depot.md), [`git-resolve`](./git-resolve.md),
[`import`](./import.md) for a single archive, [`cache`](./cache.md),
[`state`](./state.md), [`activate`](./activate.md) and
[`deactivate`](./deactivate.md) (shell code), and `version --licenses`. Piping
never captures decoration. [`bin`](./bin.md) gives stdout to the tool it runs.

**Manifest-aware commands find the manifest by
[discovery](/concepts/projects#manifest-discovery)**, walking up to the project
root from the directory the anchor names. Anchor precedence is `--manifest`,
which names a file outright and skips the walk, then the global `--project
<dir>`, then the current directory. `--subproject` means "the manifest nearest
to where I stand", so it anchors on the current directory even under
`--project`, and stops the walk at the first manifest it finds.

The bootstrap scripts and product scripts in a project's bin directory inject
`--project <their own directory>` ahead of your arguments. That is what lets
`../other-project/bin/uv run ./script.py` operate on the other project rather
than on whatever project your shell is standing in. The option takes the last
value, so a `--project` you type still wins.

**Manifest-aware commands re-exec into the pinned envy.** If the manifest's
`@envy version` names a version other than the running binary, envy downloads
that version and hands off to it before doing any work. You get the version the
project pins, not the one you typed. `install`, `bin`, `vendor`, `product`,
`package`, `run`, `activate`, `export`, `import`, and `state` do this.
[`use`](./use.md) and [`cache`](./cache.md) do not. They read the manifest header as text, so they keep
working when the pinned version cannot run. Set `ENVY_NO_REEXEC` to suppress the
hand-off while debugging. See
[Re-exec](/concepts/reproducibility#re-exec-running-the-version-the-manifest-pins)
for where the release comes from and when the hand-off is refused.

**Exit status is 0 on success and non-zero on failure.** The exceptions are
[`envy run`](./run.md) and [`envy bin`](./bin.md), which return the exit code of
the tool they run.

**Every command works the same on Windows.** Examples here use POSIX shell for
brevity. The Windows equivalents differ in the shell, not in envy:

| POSIX | Windows |
| --- | --- |
| `./bin/envy install` | `bin\envy.bat install` |
| `./bin/cmake` (product script) | `bin\cmake.exe` |
| `~/Library/Caches/envy`, `~/.cache/envy` | `%LOCALAPPDATA%\envy` |
| `PATH` separated by `:` | separated by `;` |
| `envy shell zsh` prints `source "…/hook.zsh"` | `envy shell powershell` prints `. "…/hook.ps1"` |

The manifest's `@envy platforms` directive, which `envy init --platform`
stamps, selects which script flavors the bin directory holds. It does not
depend on the OS you run on. A repo installed on macOS under `"all"` commits
working Windows product scripts. envy also disables Windows-style `/flag`
option prefixes. A POSIX-looking absolute path is never mistaken for a flag.

## Package queries

`install`, `vendor`, `export`, `package`, and `state clean` take queries that
select manifest entries. `state clean` also takes product and entry names. A
query matches an entry's identity by dropping components, not by substring:

| Query form | Matches |
| --- | --- |
| `cmake` | any namespace, any revision, so `envy.cmake@r0` and `local.cmake@r3` |
| `envy.cmake` | that namespace, any revision |
| `cmake@r0` | that revision, any namespace. A dotted revision works too: `gcc@13.2.0` matches `arm.gcc@13.2.0` from envy 0.3.1 on, where earlier versions read the dot as a namespace and matched nothing |
| `envy.cmake@r0` | that identity |
| `envy.cmake@r0{["version"]="4.2.3"}` | one option variant, the full canonical key |

Each query has to match exactly one package this machine installs, and its
dependencies come along automatically. A query that matches several is an error
that lists them. So is one that matches nothing, or only an entry excluded on
the current platform. A filter typo fails instead of silently doing less.

## Global flags

| Flag | Effect |
| --- | --- |
| `--verbose` | DEBUG logging: per-package decision narrative, with timestamp and level. Excludes `-q`. |
| `-q`, `--quiet` | Warnings and errors only. |
| `--trace[=<sinks>]` | Structured machinery events for the scheduler, cache, locks, and IO. Comma-separated sinks: `stderr` for human-readable text, `file:<path>` for JSONL. At most one `file:` sink. Bare `--trace` means `stderr`. Independent of log level. See [Logging & Tracing](../observability.md). |
| `--cache-root <path>` | Override the cache root. Env: `ENVY_CACHE_ROOT`. |
| `--project <dir>` | Walk up from `<dir>` instead of the current directory to find the manifest. Honored by every command that loads one: `install`, `bin`, `vendor`, `product`, `package`, `run`, `activate`, `export`, `import`, `use`, `cache`, `shell`, and `state`. Repeatable, last value wins. The directory must exist. |
| `-v`, `--version` | Print version info. Alias for [`envy version`](./version.md). |
| `-h`, `--help` | Print help. Works per subcommand: `envy install --help`. |

## Commands

### Everyday

| Command | Purpose |
| --- | --- |
| [`envy install`](./install.md) | Install packages and keep the bin directory current. Run it after a manifest edit. |
| [`envy bin`](./bin.md) | Run a product or [command](/concepts/environment/commands) by name. What every product script calls. |
| [`envy vendor`](./vendor.md) | Restore [vendored](/concepts/vendoring) copies in the project tree. |
| [`envy product`](./product.md) | Resolve a product to its path or value, or list all. |
| [`envy package`](./package.md) | Install one package and print its directory. |
| [`envy run`](./run.md) | Run your own script with `envy` resolvable and the project root known. |

### Project management

| Command | Purpose |
| --- | --- |
| [`envy init`](./init.md) | Initialize a project: manifest, bootstrap scripts, editor config. |
| [`envy use`](./use.md) | Retarget the manifest's pinned envy version. |
| [`envy shell`](./shell.md) | Print the shell-profile line that enables shell hooks. |
| [`envy activate`](./activate.md) | Print shell code that activates the project: bin directory, `ENVY_PROJECT_ROOT`, and packages' `ENV`. |
| [`envy deactivate`](./deactivate.md) | Print shell code that restores the environment from before activation. |
| [`envy cache`](./cache.md) | Show cache location and disk usage. |
| [`envy state`](./state.md) | List or delete the project's package state directories. |

### Spec authoring

| Command | Purpose |
| --- | --- |
| [`envy git-resolve`](./git-resolve.md) | Resolve a remote branch or tag to a full commit hash. |
| [`envy hash`](./hash.md) | Print `sha256` lines for fingerprint tables and depot indexes, or `--tree` for one BLAKE3 digest per directory. |
| [`envy fetch`](./fetch.md) | Download one resource the way `FETCH` would. |
| [`envy extract`](./extract.md) | Extract an archive the way `STAGE` would. |
| [`envy lua`](./lua.md) | Run a Lua script inside envy's runtime. |

### Depot publishing

| Command | Purpose |
| --- | --- |
| [`envy export`](./export.md) | Export cached packages as depot artifacts. |
| [`envy import`](./import.md) | Import exported artifacts into the cache. |
| [`envy merge-depot`](./merge-depot.md) | Merge per-platform depot indexes. |

### Administration

| Command | Purpose |
| --- | --- |
| [`envy mirror-envy`](./mirror-envy.md) | Mirror an envy release to a directory or S3. |
| [`envy version`](./version.md) | Print version info and bundled licenses. |
