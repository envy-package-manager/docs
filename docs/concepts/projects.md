---
sidebar_position: 2
title: Projects & Manifests
slug: /concepts/projects
---

# Projects & Manifests

A project is a directory containing an `envy.lua` manifest. The manifest pins
the version of envy that runs, names every package the project needs, and sets
the project's bin directory. There is no lockfile and no state directory. Every
pin lives in the manifest or in the specs it references. See
[Reproducibility](./reproducibility.md).

`envy.lua` is real Lua, executed by envy's interpreter. Conditionals, locals,
functions, and file composition all work, so one manifest can serve a laptop, a
CI runner, and a Docker build.

## The `@envy` header

The file starts with comment directives. envy reads them, and so do the
committed bootstrap scripts and the shell hooks. Those are plain shell and
batch, and they read the directives as text to learn which envy to download and
where the bin directory is.

```lua title="envy.lua"
-- @envy schema "1"
-- @envy version "0.10.0"
-- @envy sha256sums "a17e9c4f...c93f"
-- @envy mirror "https://envy-mirror.acme.example"
-- @envy bin "bin"
-- @envy platforms "all"
-- @envy root "true"
```

| Directive | Required | Meaning |
| --- | --- | --- |
| `schema "N"` | no | Manifest/spec schema version. |
| `version "x.y.z"` | recommended | The envy release this project runs. If absent, the project [floats](./reproducibility.md#what-happens-without-a-version-pin): it runs the newest envy in the cache, or downloads the latest release. |
| `sha256sums "<64 hex>"` | no | The sha256 of that release's `SHA256SUMS` file. Bootstrap verifies every envy binary it downloads against it. Requires `version`. A pin names one release, so envy rejects the combination rather than stop verifying when the version is resolved dynamically. |
| `bin "<relpath>"` | yes | The project's bin directory, relative to the manifest. Holds the committed bootstrap scripts and any [product scripts](./environment/product-scripts.md). |
| `platforms "posix\|windows\|all"` | yes, for `envy install` | The OSs the bin directory serves. `envy install` writes the bootstrap script, [product scripts](./environment/product-scripts.md), and [command](./environment/commands.md) entries for each, and deletes envy's own for any other. See [one manifest, three platforms](#one-manifest-three-platforms). Requires envy 0.9.0. |
| `root "true\|false"` | no (default: true) | Superproject boundary. `false` means discovery keeps searching upward. See [discovery](#manifest-discovery). |
| `mirror "<url>"` | no | Where to download envy releases from, `https://` or `s3://`. `ENVY_MIRROR` overrides it. |
| `cache-local "<path>"` | no | Keep this project's packages in a tree inside it, relative to the manifest. See [The Cache](./cache.md#where-the-root-lives). |
| `cache-mode "local\|shared"` | no | Override what `cache-local`'s presence implies. Your own [`ENVY_CACHE_MODE_OVERRIDE`](./cache.md#choosing-for-every-project) outranks it. |
| `state-dir "<path>"` | no | Where `envy cache --local/--shared` records your override. |

Header rules:

- A directive is a comment in one form: `--`, a blank, `@envy`, a blank, the
  key, a blank, then a quoted value. There are no escapes, and each key appears
  once. The [Manifest Reference](../reference/manifest.md) lists every rule.
- The first line of Lua code ends the header. Blank lines and ordinary comments
  do not. A directive-shaped comment below the first statement is only a
  comment, and envy will not read it.
- A misspelled key is an error under the envy release the manifest pins. Any
  other envy warns and reads past it.
- Directives are data, not code. `envy use` and `envy cache` read them as text
  without executing the manifest, so they still work when the pinned envy cannot
  be downloaded.

## Globals

| Global | Type | Meaning |
| --- | --- | --- |
| `PACKAGES` | table | **Required.** The array of [package entries](#package-entries). |
| `BUNDLES` | table | Alias → [bundle](./dependencies/bundles.md) declaration. Lets many entries share one pin. |
| `PACKAGE_DEPOTS` | table | Prebuilt-artifact indexes. URI strings, or `{ DEPENDS, FETCH }` tables for depots that need credentials or a tool to reach. Read from the root manifest only. See [Depots](./depots.md). |
| `DEFAULT_SHELL` | constant, table, or function | Which shell runs string verbs project-wide ([Shells & Scripts](./shells.md)). Read from the root manifest only. |
| `VENDOR_ROOT` | string | Project-relative directory that `vendor = true` entries are copied into. See [Vendoring](./vendoring.md). Read from the root manifest only. Needs envy 0.4.0. |
| `COMMANDS` | table | Names in the bin directory that run a command line or a script, and what each installs first. See [Project Commands](./environment/commands.md). Read from the root manifest only. Needs envy 0.9.0. |

These helpers are available in manifest code:

| Helper | What it does |
| --- | --- |
| `envy.abspath("p")` | Resolves `p` against the directory of the file that calls it, not the current directory. |
| `envy.subproject("libs/common")` | Runs the `envy.lua` in that directory in a sandbox and returns its globals. Its entries keep resolving paths and bundle aliases against it. Needs envy 0.7.0. |
| `envy.loadenv("a.b")` | Loads `<caller's dir>/a/b.lua` in a sandbox and hands back what it returned. For shared helper files. |
| `envy.loadenv_bundle("alias", "a.b")` | The same, for a file inside a [bundle](./dependencies/bundles.md) the manifest declares. Fetches the bundle on the spot. Needs envy 0.4.6. |
| `envy.extend(t, ...)` | Appends the array items of each argument onto `t`. Use it to add entries to an inherited `PACKAGES` list. |

## Package entries

Every element of `PACKAGES` is a table describing one requested package. A bare
identity string is an error: an entry always has to say where the spec comes
from.

| Field | Type | Meaning |
| --- | --- | --- |
| `spec` | string | **Required.** The spec identity: `namespace.name@revision`. |
| `source` | string \| table | Where the spec file comes from. A URL, a local path, a git URL, or a table `{ fetch = function, dependencies = { ... } }` for a spec that has to be fetched by code. See [fetch dependencies](./dependencies/fetch-dependencies.md). Mutually exclusive with `bundle` and with `weak`. |
| `bundle` | string \| table | Take the spec from a [bundle](./dependencies/bundles.md). Either a `BUNDLES` alias or an inline declaration table. Mutually exclusive with `source`. |
| `ref` | string | Commit sha. **Required** when `source` is a git URL. |
| `submodules` | boolean \| array of string | Git sources only. Check out the repository's submodules, `true` for all or a list of path selectors. See [Submodules](./specs/fetch.md#submodules). Requires envy 0.5.0. |
| `sha256` | string | Integrity pin for a downloaded spec file. |
| `options` | table | The settings this package is built with. Part of its identity. Functions are rejected, because options have to hash. |
| `platforms` | array of string | Restrict this entry to some platforms, for example `"linux"` or `"darwin-arm64"`. A name envy does not know fails the load. See [Platforms](./specs/platforms.md). |
| `setup` | array of string | Which of the spec's [SETUP](./specs/setup.md) pairs to run. Nothing runs unless named here. |
| `needed_by` | string | How early this package must be ready. One of `check`, `import`, `fetch`, `stage`, `build`, `install`. Defaults to `build`. See [Phase Ordering](./dependencies/ordering.md). |
| `product` | string | Depend on a product name rather than an identity. See [Declaring Dependencies](./dependencies/declaring.md). |
| `vendor` | boolean \| string \| table | Copy this package's files into the project tree. `true` derives a directory under `VENDOR_ROOT`, a string names one outright. See [Vendoring](./vendoring.md). Needs envy 0.4.0. |
| `weak` | table | A fallback entry, used when this one cannot resolve. Mutually exclusive with `source`. |

### Identity syntax

All three parts of `namespace.name@revision` are required. The revision
versions the spec, not the tool the spec installs:

```lua
PACKAGES = {
  { spec = "envy.cmake@r0", bundle = "envy", options = { version = "4.4.0" } }
  --       ^^^^ ^^^^^ ^^                                        ^^^^^^^
  --    namespace name spec revision                    the tool's version
}
```

Going from `@r0` to `@r1` means the spec changed shape, for example new options
or renamed products, in a way that is not backward compatible.

The `local.*` namespace is reserved for project-local specs. A spec outside
`local.*` cannot depend on a `local.*` spec, so a published spec can never reach
into a particular project.

### One spec, several packages

Two entries for the same spec with different `options` are two independent
packages. Both install, and both are usable at once:

```lua
PACKAGES = {
  { spec = "envy.python@r1", bundle = "envy",
    options = { version = "3.13.14", release = "20260623", provide_python3 = true } },

  { spec = "envy.python@r1", bundle = "envy",
    options = { version = "3.14.2", release = "20260623" } },
}
```

The first entry claims the `python3` product name and the second does not, so
the two coexist. Each also provides its own `python3.13` or `python3.14`.

## A complete manifest

Everything above in one file: a firmware project that pulls published specs
from a bundle, project-local specs from disk, and one spec from a URL.

```lua title="envy.lua"
-- @envy schema "1"
-- @envy version "0.10.0"
-- @envy sha256sums "a17e9c4fbb2d1e07c5a9f0d3e8b47c61f2a09d5e4c3b8a7f6e5d4c3b2a1908f7e"
-- @envy mirror "https://envy-mirror.acme.example"
-- @envy bin "bin"
-- @envy platforms "all"
-- @envy root "true"

-- Prebuilt artifacts, when the depot has them for this platform. Optional.
-- If the depot is unreachable, every package still builds from its spec.
PACKAGE_DEPOTS = { "s3://acme-envy-packages/packages.txt" }

local ci = os.getenv("CI")

-- Spec files that live in this repo, named relative to *this file*.
local specs = envy.abspath("envy") .. "/"

BUNDLES = {
  -- One pin covering every spec the bundle ships.
  envy = {
    identity = "envy.package-specs@r3",
    source = "https://github.com/envy-package-manager/package-specs.git",
    -- envy git-resolve https://github.com/envy-package-manager/package-specs main
    ref = "ded36a39bbf13744f5a0e539f2f4741fecb61dd0",
  },
}

PACKAGES = {
  -- Bundle entries: the spec comes from the bundle above, options are ours.
  { spec = "envy.cmake@r0", bundle = "envy", options = { version = "4.4.0" } },

  { spec = "envy.ninja@r0", bundle = "envy", options = { version = "1.13.2" } },

  { spec = "envy.python@r1", bundle = "envy",
    options = { version = "3.13.14", release = "20260623",
                provide_python = true, provide_python3 = true } },

  { spec = "envy.doctest-cpp@r0", bundle = "envy", options = { version = "2.5.3" } },

  -- Standalone entry, spec file in this repo. No pin needed, because the file
  -- is already versioned by the commit you are on.
  { spec = "acme.armgcc@r1", source = specs .. "acme.armgcc.lua",
    options = { version = "15.2.rel1" } },

  -- Standalone entry, spec fetched over https and hash-pinned.
  { spec = "acme.protoc-gen-acme@r0",
    source = "https://specs.acme.example/protoc-gen-acme@r0.lua",
    sha256 = "9f2c1d5b8e47a03f6c2d9b1e4a7f0c3d8b5e2a9f4c1d7b0e3a6f9c2d5b8e1a4f",
    options = { version = "2.1.0" } },

  -- Standalone entry, spec from git. A git source requires a commit sha.
  { spec = "acme.jlink@r1", source = "https://github.com/acme/envy-specs.git",
    ref = "7bc9a0bfe050ef97e1712ff61c6f11952799e951",
    options = { version = "9.30" },
    -- Host state, opted into per project: install udev rules on Linux, but
    -- never on a CI runner nobody owns.
    setup = not ci and { "udev_rules" } or nil },

  -- Linux-only entry driving the host package manager. Nothing is cached; the
  -- SETUP pair adjusts the machine (see User-Managed Packages).
  { spec = "acme.apt@r0", source = specs .. "acme.apt.lua",
    platforms = { "linux" },
    options = { packages = { "libudev-dev", "libusb-1.0-0-dev" } },
    setup = { "packages" } },
}

-- Extra packages only CI needs. `envy.extend` appends to the list above.
if ci then
  envy.extend(PACKAGES, {
    { spec = "acme.coverage-tools@r0", source = specs .. "acme.coverage-tools.lua" },
  })
end
```

The file makes three decisions. The header selects the envy version. `BUNDLES`
and `PACKAGE_DEPOTS` say where things come from. `PACKAGES` says what the
project needs. Nothing else is implied. There is no global install and no
ambient state, and nothing is shared with the next project on the machine except
the [cache](./cache.md).

## Manifest discovery

Commands that need a manifest walk up from an anchor directory. At each level:

1. If `envy.lua` exists, envy reads its header. `@envy root "true"`, or no
   `root` directive, stops the walk. That manifest is the project.
2. `@envy root "false"` marks a component. envy remembers it and keeps climbing.
3. A `.git` directory stops the walk. If only `root = false` manifests were
   found, the one closest to the top wins.
4. Reaching the filesystem root ends the walk the same way.

The bootstrap scripts and the shell hooks walk the same way, so all of them land
on the same manifest.

A subproject checked out on its own therefore still works, because its manifest
is the only candidate. Checked out inside a superproject, the superproject's
manifest wins, and the component's packages arrive through composition instead
of a second project.

### Where the walk starts

The anchor is chosen by this precedence, most specific first:

| Anchor | Set by | Notes |
| --- | --- | --- |
| The manifest itself | `--manifest <path>` | No walk at all. Per-command. |
| A named directory | `--project <dir>` | Global flag, so it goes before the subcommand: `envy --project ~/proj install`. Last value wins. |
| The current directory | default | Also what `--subproject` anchors on, by definition. |

`--subproject` means "the manifest nearest to where I stand", so it ignores an
injected `--project` and stops the walk at the first `envy.lua` it finds,
`@envy root` and all. [`envy run`](../reference/cli/run.md) additionally infers
an anchor from the script it is given, either the script in
`envy run <interpreter> -- <script>` or a first argument that names an existing
file, and `--project` outranks both.

Which project won is a [trace](../reference/observability.md) event rather than
a log line:

```shell-session
$ envy --trace install
manifest_resolved path=/Users/you/src/app/envy.lua anchor=/Users/you/src/app/bin mode=project nearest=false
```

`mode` is `explicit` for `--manifest`, `project` for `--project`, or `cwd`.
`nearest` is `--subproject`. [`envy run`](../reference/cli/run.md) emits nothing,
because it replaces its own process with the child before the trace drains. What
it resolved is visible in the `PATH` the child inherits.

### A bin directory decides its own project

The bootstrap script and every product script inject `--project <their own
directory>` ahead of your arguments. A product script therefore answers for its
own project, not for whichever project the caller is standing in:

```bash
cd ~/unrelated
~/src/firmware/bin/uv run ./script.py   # uv, in ~/src/firmware's activation
```

A product script runs its tool in its own project's activation: that project's
bin directory on `PATH`, its `ENVY_PROJECT_ROOT`, and its packages'
[`ENV`](./environment/package-env.md). A tool that shells out to a sibling
product finds it. Nothing in a product script names the project's location, so
a moved or re-cloned tree still works.

Because those scripts resolve their project by walking up from the bin
directory, [`envy install`](../reference/cli/install.md) checks that the walk
lands back on the manifest that owns them, and refuses a bin directory that
would hand out another project's tools.

One rule keeps everything consistent. The shell hook, the bootstrap script in
the bin directory, the product scripts, and envy itself all resolve the same
manifest. The `PATH` you get therefore belongs to the project envy is about to
act on.

## Superprojects and subprojects

A superproject is one root manifest that loads its subprojects' package lists
instead of letting each subproject form its own project.

```lua title="libs/firmware-common/envy.lua"
-- @envy schema "1"
-- @envy version "0.10.0"
-- @envy bin "bin"
-- @envy platforms "all"
-- @envy root "false"          -- a subproject, not a project boundary

BUNDLES = { envy = { identity = "envy.package-specs@r3",
                     source = "https://github.com/envy-package-manager/package-specs.git",
                     ref = "ded36a39bbf13744f5a0e539f2f4741fecb61dd0" } }

PACKAGES = {
  { spec = "envy.cmake@r0", bundle = "envy", options = { version = "4.4.0" } },
  { spec = "acme.armgcc@r1", source = "envy/acme.armgcc.lua",
    options = { version = "15.2.rel1" } },
}
```

```lua title="envy.lua (the superproject root)"
-- @envy schema "1"
-- @envy version "0.10.0"
-- @envy bin "bin"
-- @envy platforms "all"
-- @envy root "true"

local fwc = envy.subproject("libs/firmware-common")

-- Same toolchain as the subproject, plus one thing only the top level needs.
PACKAGES = envy.extend(fwc.PACKAGES, {
  { spec = "acme.releasetool@r0", source = "envy/acme.releasetool.lua" },
})
```

The subproject's `envy.lua` works both as a manifest on its own and as a file the
root loads. Its `source` paths and its `bundle` aliases resolve against
`libs/firmware-common` in either case, so the root does not re-export `BUNDLES`.
`envy.PROJECT_ROOT` is `libs/firmware-common` in both cases too.
`envy.IS_SUBPROJECT` tells them apart. From inside `libs/firmware-common`,
`envy install` installs the whole superproject, and `envy install --subproject`
installs only that subproject into only its bin directory.

The subproject's header is inert. The root header alone decides the envy
version, the cache tree, the bin directory, and the OSs it serves. See [The
bootstrap boundary](../guides/monorepos.md#the-bootstrap-boundary).

The same goes for the root-only globals. A subproject's `PACKAGE_DEPOTS` and
`COMMANDS` do nothing until the root assigns them, all or in part:

```lua
COMMANDS = { lint = fwc.COMMANDS.lint }
```

## One manifest, three platforms

A manifest is meant to be byte-identical on macOS, Linux, and Windows. Nothing in
it is per-platform except where you say so:

| Concern | Where it belongs |
| --- | --- |
| Which OSs the bin directory serves | `@envy platforms "all"` |
| A package only some platforms need | `platforms = { "windows" }` on the entry |
| Packages kept inside the project rather than the user-wide cache | `@envy cache-local` |
| A different interpreter for string verbs | [`DEFAULT_SHELL`](./shells.md), usually a function that branches on `envy.PLATFORM` |
| A per-platform download URL or hash | inside the spec's `FETCH`, keyed on `envy.PLATFORM_ARCH` |

The bin directory is the one place both platforms appear side by side. Under
`@envy platforms "all"` it holds `envy` and `envy.bat`, plus a POSIX script and
a small `.exe` per product, and all of it is committed:

```text
bin/
├── envy          bash bootstrap
├── envy.bat      batch bootstrap
├── cmake
├── cmake.exe
├── ninja
└── ninja.exe
```

Both bootstrap scripts parse the `@envy` header themselves, in bash and in batch,
using the same rules as envy. Both walk up the directory tree for the root
manifest, and both honor `ENVY_CACHE_ROOT` and `ENVY_MIRROR`. A Windows developer
cloning the repo runs `bin\envy.bat` and gets the same pinned envy from
`%LOCALAPPDATA%\envy`.

`@envy platforms` decides what goes in the bin directory, not the machine that
runs `envy install`. Every machine writes every declared OS's scripts and
deletes envy's own for the rest, so a macOS run keeps `cmake.exe` current. See
[Product Scripts](./environment/product-scripts.md).

A machine whose OS the directive leaves out may read the project but not change
it. `install`, `package`, `product <name>`, `bin`, `export`, `vendor`, `import`,
`use`, `state clean`, and `cache --local` or `--shared` refuse, naming the
directive:

```text
error: install: '@envy platforms "windows"' excludes this host's OS (darwin); declare "posix" or "all" to work on this project here
```

Listings, reports, and activation still run there.

One Lua detail: `envy.abspath` returns a native path, so it produces backslashes
on Windows. Pass its result around, and use
[`envy.path.join`](../reference/lua-api.md#paths) to extend it, rather than
concatenating `"/"` yourself.

## See also

- [Manifest Reference](../reference/manifest.md) for the same tables, terser.
- [Anatomy of a Spec](./specs/index.md) for what a `spec` field points at.
- [Bundles](./dependencies/bundles.md) for one pin covering many specs.
- [Monorepos & Subprojects](../guides/monorepos.md) for the superproject workflow.
- [Starting a Project](../guides/new-project.md) for how this file gets written.
