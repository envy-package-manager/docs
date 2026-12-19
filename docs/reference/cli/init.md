---
sidebar_position: 8
title: envy init
---

# `envy init`

Turn a directory into an envy project: write the manifest, the committed
bootstrap scripts, and the editor config. Run it once with any envy binary you
can get. After that the project bootstraps itself, and nobody who clones it
needs envy installed.

Everything `init` writes is stamped from the running binary's version, so the
`@envy version` it pins is the envy you ran. `--envy-version` initializes at a
different release instead, and [`envy use`](./use.md) retargets afterwards.

## Usage

```
envy init <project-dir> <bin-dir> --platform=posix|windows|all
          [--envy-version=<x.y.z>] [--mirror=<url>] [--pin-sums]
          [--deploy=true|false] [--root=true|false]
```

## Arguments and flags

| Argument or flag | Meaning |
| --- | --- |
| `project-dir` | Where `envy.lua` and `.luarc.json` go. Created if missing. Required. |
| `bin-dir` | Where the bootstrap scripts go. Recorded as `@envy bin`, relative to the manifest. Created if missing. Required. A relative value resolves against `project-dir`, not your working directory, so `envy init proj bin` writes `proj/bin` from anywhere. |
| `--platform posix\|windows\|all` | The OSs the project serves, stamped as `@envy platforms`. `posix` covers macOS and Linux. Decides which bootstrap scripts `init` writes, and which scripts every later `install` keeps in the bin directory. Required, with no default. Requires envy 0.9.0. |
| `--envy-version <x.y.z>` | Initialize the project at this release instead of the running binary's. See [below](#initializing-at-another-version). |
| `--mirror <url>` | Stamp `@envy mirror`, an `https://` or `s3://` prefix to download envy releases from instead of GitHub. Validated before anything is written. Also where `--envy-version` downloads from, since the flag's value is the mirror the project is about to get. |
| `--pin-sums` | Fetch the release's `SHA256SUMS`, hash it, and stamp `@envy sha256sums`, so bootstrap verifies every envy binary it downloads. Runs after the `--envy-version` handoff, so the pin describes the version actually stamped. |
| `--deploy true\|false` | Stamp `@envy deploy`. `true` enables [product script](/concepts/environment/product-scripts) deployment. Defaults to `true`, so a bare `init` stamps `@envy deploy "true"`. Pass `false` for a project that reaches its tools some other way. |
| `--root true\|false` | Stamp `@envy root`. Defaults to `true`. Use `false` for a subproject manifest inside a larger tree. |

## What it writes

| Path | Purpose | Commit |
| --- | --- | --- |
| `<project-dir>/envy.lua` | Manifest, header stamped from the flags above. | yes |
| `<bin-dir>/envy` | POSIX bootstrap script, for `posix` and `all`. | yes |
| `<bin-dir>/envy.bat` | Windows bootstrap script, for `windows` and `all`. | yes |
| `<project-dir>/.luarc.json` | Points lua-language-server at envy's type definitions for spec authoring. Written only if absent. | yes |
| `<project-dir>/.gitignore` | Gets `.envy/` and `.envy-cache-*` appended, so a [cache mode marker](/concepts/cache#picking-the-other-one) and a default local cache tree stay out of commits. Created if absent. | yes |

A run prints what it created and the next step:

```shell-session
$ envy init . bin --platform all
Created bin/envy
Created bin/envy.bat
Created ./.luarc.json
Created ./envy.lua
Initialized envy project.
Next steps:
  1. Edit ./envy.lua to add packages
  2. Run bin/envy install
```

The manifest it writes starts with the header and an empty package list:

```lua title="envy.lua"
-- envy.lua - Project manifest
-- @envy schema "1"
-- @envy version "0.9.0"
-- @envy bin "bin"
-- @envy platforms "all"
-- @envy deploy "true"
-- @envy root "true"

PACKAGES = {
}
```

Both `@envy deploy` and `@envy root` are always stamped, because both default
to `true`. A hand-written manifest that omits them behaves differently: an absent
`deploy` means deployment is off, and an absent `root` is treated as a root.

`init` runs once per project. A directory that already holds `envy.lua` is an
error, and the message names the commands that change an existing project:

```text
error: init: ./envy.lua already exists; restamp with 'envy install --sync-only', retarget with 'envy use'
```

To serve another OS later, edit `@envy platforms` and run
[`envy install --sync-only`](./install.md). An existing `.luarc.json` is left
alone, and `init` prints the library paths to add to it. `--pin-sums` runs its
download before anything is created, so a typo or an unpublished version fails
with an untouched directory. `envy.lua` is written last, so a failed `init` can
run again.

A bin directory outside the project is a warning rather than a refusal, because
[`install`](./install.md) owns that verdict and only refuses when the upward
walk lands on a *different* `envy.lua`:

```text
warning: init: bin directory outside-bin is outside the project proj; scripts written there resolve whichever project encloses them, not this one. A nested tree that means to defer to its parent says so with '--root false'.
```

A bin directory with no relative path to the project at all, two different
Windows drives, fails before anything is created. There is no `@envy bin` that
could name it.

`.gitignore` is the one file `init` appends to rather than skipping, and only
when `project-dir` holds a `.git` directory. Into a plain directory it writes
nothing, and into a subdirectory of a repo a nested `.gitignore` would be a
surprise. An entry already present in any spelling git treats as equivalent,
including a `!` negation, is left alone, so re-running `init` never duplicates
one. Later commands never touch the file.

## Initializing at another version

`--envy-version` re-execs into the requested release and lets *that* binary do
the init, so the manifest pin, the version stamped into the bootstrap scripts,
and the extracted type definitions all come from it rather than from whichever
envy happened to be on `PATH`:

```bash
/tmp/envy init . ./bin --platform all --envy-version 0.9.0 --pin-sums
```

The release is downloaded if the cache lacks it. The flag is handled by the
parent and stripped from the child's arguments, so the child stamps its own
version, which is the requested one. That also keeps the flag
usable with releases that predate it, which would reject it as an unknown
option.

A dev build (version `0.0.0`) and `ENVY_NO_REEXEC` cannot hand off. `init` warns
and stamps itself instead.

## Examples

### To start a new project with the standard layout

```bash
/tmp/envy init . ./bin --platform all
```

```powershell
C:\Temp\envy.exe init . .\bin --platform all
# then: bin\envy.bat install
```

Then edit `envy.lua`, add packages, and run `envy install`. The throwaway binary
is never needed again.

### To start a project that only runs on macOS and Linux

```bash
/tmp/envy init . ./bin --platform posix
```

This writes `bin/envy` alone, and later installs write no Windows scripts.

### To make bootstrap downloads verified

```bash
/tmp/envy init . ./bin --platform all --pin-sums
```

This stamps `@envy sha256sums`, so every machine that bootstraps the project
verifies the envy binary it downloads against a hash in your git history.
Recommended for anything shared.

### To bootstrap from a private mirror

```bash
/tmp/envy init . ./tools --platform all --mirror s3://acme-envy-mirror --pin-sums
```

For networks that cannot reach GitHub releases. Populate the mirror with
[`envy mirror-envy`](./mirror-envy.md). The mirror lands only in the manifest.
The bootstrap scripts carry no project config and read the directive back out at
run time.

### To add a subproject manifest inside an existing project

```bash
envy init libs/firmware bin --platform all --root=false
```

`@envy root "false"` marks it as a subproject.
[Discovery](/concepts/projects#manifest-discovery) walks past it to the real
root by default, and `envy install --subproject` targets it directly.

## See also

- [Starting a Project](/guides/new-project) for the full walkthrough, including what to commit.
- [Projects & Manifests](/concepts/projects) and the [Manifest Reference](../manifest.md).
- [`envy use`](./use.md) for changing the pinned version afterwards.
