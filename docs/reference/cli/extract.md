---
sidebar_position: 15
title: envy extract
---

# `envy extract`

Extract an archive the way a spec's [`STAGE`](/concepts/specs/stage) verb would:
everything libarchive reads, permissions and symlinks preserved, and the same
selective-extraction globs. Use it to look inside a vendor tarball before
writing a spec, and to test `only` patterns before committing them.

Formats come from libarchive, so the list is long: `tar`, `tar.gz`, `tar.xz`,
`tar.bz2`, `tar.zst`, `zip`, `7z`, `rar`, `iso`, and bare compressed streams.
envy detects the format from content rather than the filename. The exception is
a bare `.gz`, `.bz2`, `.xz`, `.zst`, or `.lzma` that is not a `.tar.*`. envy
decompresses it to one file named without the suffix, whatever it holds. See
[Archive formats](/concepts/specs/stage#archive-formats).

## Usage

```
envy extract <archive> [<destination>] [--only=<path|glob>]...
```

## Arguments and flags

| Argument or flag | Meaning |
| --- | --- |
| `archive` | Archive to extract. Required, and it must exist. |
| `destination` | Output directory. Defaults to the current directory. Created if missing. |
| `--only <path\|glob>` | Extract just this archive-relative path or glob. A leading `!` excludes instead. Repeatable. Defaults to everything. |

`--only` keeps large archives cheap. Unselected entries are never decompressed to
disk. Pulling two binaries out of a 10 GB toolchain tarball costs one streaming
pass instead of 10 GB. A selector naming a directory takes its whole subtree.

Selector rules:

- A leading `!` excludes rather than includes, and an exclusion beats an
  inclusion. Since envy 0.4.0. This is envy's one selector language, shared with
  a spec's [`VENDOR`](/concepts/vendoring#what-gets-copied) list and
  [`envy hash --tree --only`](./hash.md#subtree-hashing).
- An *inclusion* that matches nothing is an error, because it is a typo. An
  exclusion that matches nothing is fine, because it names a thing the archive
  did not have. A malformed pattern and a bare `!` are both errors.
- Patterns are archive-relative: no leading `/`, no `..`. envy normalizes `\` to
  `/` and ignores a leading `./` and trailing slashes.
- `*` and `?` stay within one path component. `**` spans components and must
  occupy a component by itself, so `lib/**/include` is valid and `lib/**x` is
  not.
- `[a-z]` and `[!a-z]` are character classes. Write `[*]`, `[?]`, and `[[]` for
  literals. An unterminated `[` is an error.
- Matching is case-sensitive on every platform, including Windows.
- A selected hard link needs its target selected too.

## Symlinks

envy recreates an archive's symlinks as symlinks on every platform. It never
writes a stand-in file, and it never drops one. From envy 0.9.0, an entry that
sits beneath one of the archive's own symlinks is refused before any directory
is made through the link, so an archive cannot write outside the destination
that way.

On Windows a symlink needs an account that may create one: Developer Mode on
(Settings > System > For developers), or an elevated prompt. Without it,
`extract` fails naming the link and the fix. A destination on a volume without
links, such as FAT, exFAT, or some network shares, fails the same way.

## Progress

The progress row counts files. When the archive states its contents without
being decompressed, the row counts against those totals, as in
`3/12 files 1.00KB/4.00KB`. A plain `tar`, a `zip`, and a `.tar.zst` written by
[`envy export`](./export.md) state their contents. A compressed tarball does
not, so its row shows `3 files` and the bar follows how much of the archive envy
has read. Since envy 0.7.1.

The same row appears under a package's identity when `STAGE` unpacks a download
or a depot archive is imported.

## Examples

### To see what is inside a vendor archive

```bash
envy extract vendor-sdk-3.1.tar.xz /tmp/peek
find /tmp/peek -maxdepth 2
```

This is the first thing you need when writing a spec: the real top-level
directory name, which is what `STAGE`'s `strip` has to account for.

### To pull two tools out of a large toolchain tarball

```bash
envy extract clang+llvm-20.1.0.tar.xz out \
  --only 'clang+llvm-20.1.0/bin/clang-*' \
  --only 'clang+llvm-20.1.0/lib/**/include/*.h'
```

Seconds instead of minutes, and the disk cost is what you asked for rather than
what the vendor shipped.

### To test a spec's `only` list before committing it

```bash
envy extract sdk.zip /tmp/try --only 'sdk/bin' --only 'sdk/LICENSE'
```

`sdk/bin` is a directory, so its whole subtree comes along. If either selector is
wrong you get an error here, rather than a spec that stages nothing.

### To take everything except one thing

```bash
envy extract sdk.tar.gz out --only '**' --only '!**/*.pdb'
```

`**` includes the whole archive and the exclusion drops the symbols. Writing only
the exclusion works too: with no inclusions at all, everything is selected except
what `!` removes.

### To extract into the current directory

```bash
envy extract packages/envy.cmake@r0-darwin-arm64-blake3-49a9b2620de8c380.tar.zst
```

Omitting the destination means here, which is convenient for inspecting a depot
artifact from [`envy export`](./export.md).

### To unpack something envy just downloaded

```bash
envy fetch https://vendor.example/sdk-3.1.tar.zst /tmp/sdk.tar.zst
envy extract /tmp/sdk.tar.zst /tmp/sdk
```

## See also

- [STAGE](/concepts/specs/stage) for `strip`, `only`, and how staging feeds `BUILD`.
- [`envy fetch`](./fetch.md)
- [Writing a Spec](/guides/writing-a-spec)
