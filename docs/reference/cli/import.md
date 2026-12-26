---
sidebar_position: 18
title: envy import
---

# `envy import`

Put exported package archives into the cache by hand. During a normal
[`install`](./install.md) a configured depot does this automatically. `import`
is the manual path, for sneakernet transfers, pre-seeding a build machine,
air-gapped networks, and checking that an artifact you published is usable.

## Usage

```
envy import <archive.tar.zst> [--checksums=<file>]
envy import <index.txt> [--manifest=<path>]
envy import --dir <dir> [--checksums=<file>] [--manifest=<path>]
```

## Arguments and flags

| Argument or flag | Meaning |
| --- | --- |
| `archive` | A single `.tar.zst` package archive, or a `.txt` depot index. Mutually exclusive with `--dir`, and one of the two is required. |
| `--dir <dir>` | Treat a directory of `.tar.zst` archives as a depot. |
| `--checksums <file>` | Check every archive against an index file, by filename, before importing anything. Not for a `.txt` index, which has its own hashes. |
| `--manifest <path>` | Use this manifest instead of [discovery](/concepts/projects#manifest-discovery). |

## Three modes

**A single archive** needs no manifest and no project. The
`<identity>-<platform>-<arch>-blake3-<hash>.tar.zst` filename tells envy where
the bytes belong, including a `~label` after the name from a spec's `DISPLAY`
(envy 0.6.0+). It unpacks them into that cache entry, marks it complete, and
prints the resulting package path to stdout. An archive of a non-`EXPORTABLE` spec
restores its `fetch/` tree instead and prints `fetch-only import: <path>`. A
cache entry that already exists is left alone and reported as `cached`.

From envy 0.9.0, an import lands whole or not at all. envy unpacks the archive
into a scratch directory and moves it into place only once it is complete. A
truncated or corrupt archive leaves nothing behind. In single-archive mode that
is an error, and so is an archive that holds neither `pkg/` nor `fetch/`.

**An index file or a directory** is treated as a depot for one run. envy builds
an index from it, then installs the manifest's packages through it. Both modes
therefore perform a full `install`. Packages whose artifacts match are satisfied
locally, and the rest build from source.

Hash verification follows the index. A `.txt` index always carries a sha256 per
entry, so those imports are always verified. A mismatch there is a warning rather
than a failure. envy declines the artifact and builds that package normally, so a
corrupt archive costs time rather than correctness. A truncated or unreadable
archive gets the same treatment.

`--dir` and a single archive carry no hashes, so pass `--checksums` to verify
them. From envy 0.10.0, a mismatch is then an error, and so is an archive the
file does not list. envy names every bad archive and imports none:

```text
error: import: --checksums lists no SHA256 for acme.tool@r1-darwin-arm64-blake3-507b8c8dec71f65a.tar.zst
```

The index and directory modes load the manifest, so they refuse on a host
whose OS [`@envy platforms`](../manifest.md) leaves out. They first write any
product scripts the bin directory is missing for the packages they install. They
never update or delete one.

## Examples

### To load one artifact into the cache

```bash
envy import exports/envy.cmake@r0-darwin-arm64-blake3-49a9b2620de8c380.tar.zst
# /Users/you/Library/Caches/envy/packages/envy.cmake@r0/darwin-arm64-blake3-49a9b2620de8c380/pkg
```

No manifest is consulted, so this works on a machine with no envy project at all.
Use it to pre-warm a cache or a container image.

### To install a whole project from a USB stick

```bash
envy import --dir /media/usb/envy-artifacts
```

Every archive on the stick becomes an available depot entry, and the manifest's
packages install from it. Anything not on the stick falls back to a normal build,
so a partial artifact set still produces a working project.

### To check artifacts as they are imported

```bash
envy import --dir ./exports --checksums exports/packages.txt
```

`--checksums` supplies the expected sha256 per filename, so an archive corrupted
in transit stops the import instead of landing in the cache. Use it for anything
that travelled by USB stick.

### To install from a published index without configuring a depot

```bash
curl -O https://packages.acme.example/envy/packages.txt
envy import packages.txt
```

A one-off equivalent of adding the depot to `PACKAGE_DEPOTS`, useful for testing
a depot before committing it to the manifest.

### To confirm an export round-trips

```bash
ENVY_IGNORE_DEPOT=1 envy export -o /tmp/x
rm -rf "$(envy cache | head -1 | cut -d' ' -f2)/packages"
envy import --dir /tmp/x
```

Clear, import, and confirm nothing rebuilds from source. Run this before pointing
a team at a new depot.

## On Windows

An archive only imports on the platform it was exported for, since the platform
is part of the cache key encoded in its filename. Importing a
`...-darwin-arm64-...` archive on Windows resolves to a cache entry nothing will
ever look for.

An archive that holds a symlink needs a Windows account that may create one:
Developer Mode on (Settings > System > For developers), or an elevated prompt.
Without it, `import` fails naming the package, the link, and that fix. A cache
on a volume without links, such as FAT, exFAT, or some network shares, fails
the same way and names the directory. A depot import that hits this fails the
package rather than building it from source, because the source build makes the
same link.

## See also

- [Package Depots](/concepts/depots) for how a configured depot does this automatically.
- [`envy export`](./export.md) for the producer end.
- [Running a Package Depot](/guides/package-depots)
