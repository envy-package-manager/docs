---
sidebar_position: 2
title: The Package Lifecycle
---

# The Package Lifecycle

What happens between "listed in the manifest" and "ready to use". Every verb
plugs into one slot of this pipeline, and most slots are usually empty.

```
spec acquired → check cache → depot import → FETCH → STAGE → BUILD → INSTALL → SETUP pairs
                     │             │
                     │             └─ prebuilt artifact found: skip to SETUP
                     └─ finished package already in cache: skip everything
```

The two short circuits matter more than the verbs. On a warm machine most
packages are cache hits, and in a project with a [depot](../depots.md) most
misses are downloads rather than builds.

## The phases

| Phase | What it does |
| --- | --- |
| **spec fetch** | Acquire the spec from disk, a URL, git, or a [bundle](../dependencies/bundles.md), then execute it and validate its globals. `OPTIONS` runs here, so a bad option fails before anything is downloaded, and [`DISPLAY`](../../reference/spec-globals.md#display) is resolved right after it, so every later row can carry it. |
| **check** | Hash the package identity: `identity`, serialized `options`, and the hash of every [dependency](../dependencies/index.md), as blake3. A project's [`DEFAULT_SHELL`](../shells.md#default_shell) counts too when the package can run scripts (envy 0.10.0+). The hash names the cache entry. A completed entry ends the run for this package. On a miss, envy checks the `{{name}}` placeholders in the spec's string verbs before anything downloads. |
| **import** | Ask the depot for a prebuilt artifact matching that hash. A hit is downloaded, verified against its sha256, and unpacked into place whole or not at all. No fetch, no build. A corrupt or truncated download falls back to the source build. |
| **FETCH** | [Get the bytes.](./fetch.md) |
| **STAGE** | [Arrange a working tree.](./stage.md) |
| **BUILD** | [Transform it.](./build.md) |
| **INSTALL** | [Produce the final package directory.](./install.md) From envy 0.9.2, envy then checks that every [product](./products.md#envy-checks-that-products-exist) exists. |
| **SETUP** | [Adjust the host machine](./setup.md), for the pairs a manifest entry selected, and only when their `CHECK` reports the host is not already correct. |
| **export** | Only during [`envy export`](../../reference/cli/export.md): archive the finished package and print its index line. |
| **vendor** | Only when the manifest asked: [copy the package](../vendoring.md) into the project tree, or confirm the copy already there still matches. [`envy vendor`](../../reference/cli/vendor.md) runs the ladder for the sake of this step. Requires envy 0.4.0. |

## The directories a spec sees

envy creates one cache entry per package, at
`<cache>/packages/<identity>/<platform>-<arch>-blake3-<hash>/`:

| Directory | Passed to verbs as | Lifetime |
| --- | --- | --- |
| `fetch/` | `fetch_dir` | Downloads. After a failed attempt, the next one reuses the files whose `sha256` matches. Deleted once the package completes, unless the spec is not `EXPORTABLE`, in which case the artifacts are kept for a depot to publish. |
| `work/stage/` | `stage_dir` | Scratch working tree. Deleted on success and on failure. |
| `work/tmp/` | `tmp_dir` | Scratch space for anything a verb writes and does not keep. Deleted with `work/`. |
| `pkg/` | `install_dir` | The package. Products resolve into it, other projects share it, and a depot ships it. |

Paths arrive with a trailing separator applied, so `fetch_dir .. "tool.tar.gz"` is
correct. The separator is the platform's, so that concatenation produces
`.../fetch/tool.tar.gz` on macOS and Linux and
`C:\...\fetch\tool.tar.gz` on Windows. Prefer
[`envy.path.join`](../../reference/lua-api.md#paths) when the result goes into a
script, and never hardcode `/`.

### Where extraction lands

Every form of `STAGE` writes to `work/stage/`, and `BUILD` and `INSTALL` run
there. What becomes `pkg/` depends on the verbs after it:

- With no `INSTALL`, envy renames the staged tree to `pkg/`. A spec that only
  downloads and unpacks pays for no second copy.
- When a `BUILD` wrote to `install_dir` and there is no `INSTALL`, envy keeps
  what the build put there.
- An `INSTALL` function fills `pkg/` itself. An `INSTALL` script that leaves
  `pkg/` empty gets the staged tree, as if it were omitted.

```lua
-- The unpacked tree is the package.
STAGE = { strip = 1 }

-- One file out of the unpacked tree is the package.
STAGE = { strip = 1 }
INSTALL = function(install_dir, stage_dir) envy.copy(stage_dir .. "bin/tool", install_dir) end
```

From envy 0.10.0, a spec that stages and builds nothing and has no `INSTALL` is
an error. See [INSTALL](./install.md#omitted).

### Where scripts run

A string verb, or a string returned from a function verb, is a shell script.
Each verb starts it in a specific directory:

| Verb | Script's working directory |
| --- | --- |
| `STAGE` | `work/stage/` |
| `BUILD` | `work/stage/` |
| `INSTALL` | `work/stage/` |
| `SETUP` `CHECK` and `INSTALL` | the project root, because they act on host state |

From `work/stage/`, the downloads are in `../../fetch`.

Scripts name products as `{{name}}`. When the project stamps product scripts,
`FETCH` through `INSTALL` also find them by bare name on `PATH`. SETUP pairs do
not. See [Naming products in scripts](./products.md#naming-products-in-scripts).

## Parallelism and ordering

Packages run concurrently, each on its own thread. Only a declared dependency
serializes them. A dependency can demand readiness as early as "before I can
fetch", which is how a spec that needs a download tool gets one. See
[Phase Ordering](../dependencies/ordering.md) and
[`needed_by`](../projects#package-entries).

Concurrent envy processes are also safe. Cache entries are file-locked, so two
`envy install` runs in two terminals cooperate.

## Completion is final

A completed entry carries an `envy-complete` marker, and envy never
re-validates it. No timestamps, no re-hashing, no revalidation pass. A package
stays done until either its identity changes, which names a different entry, or
you delete the cache.

That is why [`envy install`](../../reference/cli/install.md) is cheap to run
repeatedly, and why deleting the [cache](../cache.md) is always safe.

## When something fails

| Outcome | What happens to the entry |
| --- | --- |
| Success | `work/` is removed and the marker is written. `fetch/` is removed too, unless the spec is not `EXPORTABLE`. |
| A verb fails | `pkg/` and `work/` are removed. Downloads with a matching `sha256` are reused by the next attempt. The entry stays unmarked, so the next run redoes the work. |
| Nothing had happened yet | The whole entry is removed. |
| A `SETUP` pair | There is no entry. Host state has no cache, and the pair's `CHECK` is the only re-run gate. |

A partially installed package is never left where a consumer can resolve into
it. envy writes the marker last, after `INSTALL` reports success.

One failure does not stop the packages that do not depend on it. envy prints
each error when it happens and ends with a summary of what failed, in which
phase, and what was skipped because of it:

```text
error: failed: local.zlib@r0 (BUILD); skipped: local.app@r0
```

Some leftovers resist removal, such as a file another process holds open or a
read-only file. envy warns and names the path:
`cache: could not remove <path>: <reason>`. A `pkg/` or `work/` left by an
earlier attempt that still will not clear fails the next attempt with
`cache: cannot clear <dir> left by an earlier attempt`, because its files would
otherwise end up in the package.

## See also

- [Anatomy of a Spec](./index.md) for the verbs themselves.
- [The Cache](../cache.md) for entry layout and why deletion is safe.
- [Package Depots](../depots.md) for how the import phase gets a hit.
