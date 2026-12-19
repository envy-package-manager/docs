---
sidebar_position: 11.5
title: envy state
---

# `envy state`

List and delete the project's package state: the per-package directories under
`.envy/state/` that tools such as Go, Cargo, or npm fill with their own caches.
A package's [`ENV`](/concepts/environment/package-env) points its tool there
through `pkg_state_dir`, as a rust spec does with `CARGO_HOME`. envy names the
directories, and each tool creates and fills its own. Requires envy 0.9.0.

`envy state` lists each entry with its size, largest first, and flags the
entries no package on this host uses. `envy state clean` deletes entries,
whatever their permissions. Go's read-only module cache is the usual reason
`rm -rf` is not enough.

Deleting state is always safe. A tool rebuilds what it needs on its next run.

## Usage

```
envy state
envy state clean [<queries>...]
```

## Arguments

| Argument | Meaning |
| --- | --- |
| `queries` | What `clean` deletes. Each is a package (`rust`, `acme.rust`, `acme.rust@r0`, as in [query forms](./index.md#package-queries)), a product its package provides, or an entry's own directory name. None means all of `.envy/state`. |

## Listing

`envy state` resolves this host's packages the way [`install`](./install.md)
does, then lists `.envy/state` on stdout:

```shell-session
$ envy state
State: /Users/you/proj/.envy/state

  acme.rust  46.25MB
  acme.node   1.19MB  (unused)

  TOTAL      47.45MB
```

An entry is `(unused)` when no package on this host's graph owns it. In a
checkout shared across OSs, another platform's state reads as unused here. A
link lists as `(link)` at its own size, and a stray file as `(file)`. A project
with no state lists `(none)`.

A whole-manifest [`envy install`](./install.md) reports the unused entries in one
line and leaves them in place:

```text
Unused package state: acme.node (./bin/envy state clean <name> removes one)
```

A branch switch can make a live cache look unused for a while, so envy never
deletes state on its own.

## Cleaning

`envy state clean` with queries deletes the named entries:

```shell-session
$ envy state clean acme.node
Removed /Users/you/proj/.envy/state/acme.node
```

Every query resolves before the first deletion, so a typo deletes nothing:

```text
error: state clean: query 'nope' matches no package, product or state entry
```

A query naming two different entries, such as a product and an entry that share
a name, is an error that lists both. A link inside an entry is unlinked in
place, and its target is left alone. One directory serves every revision and
option set of a spec, so the removal line names each package that shared it.

A bare `envy state clean` empties `.envy/state`. It reads only the manifest's
`@envy` header, so it resets a project whose manifest fails to load.

Both forms refuse a `.envy` or `.envy/state` that is a link rather than a real
directory. They also refuse a manifest whose `@envy state-dir` or
`@envy cache-local` points inside `.envy/state`, since the cache would go with
it.

## Examples

### To see what the project's tools have stored

```bash
envy state
```

### To reset one tool's cache

```bash
envy state clean rust
```

A package query, a product such as `cargo`, or the entry name `acme.rust` all
reach the same directory.

### To remove state a removed package left behind

```bash
envy state clean acme.node
```

An orphan has no package or product to name it, so its entry name is the query.

### To start over

```bash
envy state clean
```

## See also

- [Package Environment](/concepts/environment/package-env) for `pkg_state_dir` and how a package's tool finds it.
- [`envy cache`](./cache.md) for the package cache, which holds installed packages rather than tool state.
