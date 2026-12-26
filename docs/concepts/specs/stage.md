---
sidebar_position: 4
title: STAGE
---

# STAGE

Turn fetched files into a working tree. That usually means unpacking an archive,
and the default already does it, so most specs never write this verb.

## The four shapes

| Shape | Meaning |
| --- | --- |
| omitted | Extract every archive in `fetch/` and copy everything else. |
| table | Extraction options: `{ strip = N, only = { ... } }`. |
| string | A shell script, run in `work/stage/`. |
| function `STAGE(fetch_dir, stage_dir, tmp_dir, opts)` | Full control: conditional extraction, per-platform handling, `envy.extract` and `envy.extract_all`. |

### omitted

```lua
FETCH = "https://vendor.example/tool-1.2.tar.gz"
-- no STAGE: the archive is extracted, and that is the package
```

Fetched files unpack in name order. When two archives hold the same path, the
later one wins. A fetched directory is copied whole.

If `fetch/` holds no files, staging does nothing. That happens with an
imperative `FETCH` that committed nothing, and with a git clone, which lands in
the staging tree already.

### table

```lua
STAGE = { strip = 1 }
```

Most release tarballs nest everything under one directory such as
`cmake-4.4.0-macos-universal/`. `strip = 1` removes it, so `bin/cmake` lands at
the top of the package.

```lua
STAGE = { strip = 1, only = { "bin/clang-format", "lib/**/include/*.h", "LICENSE*" } }
```

`only` extracts just what you name. Unselected entries are never written.
Pulling two binaries out of a 10 GB toolchain tarball costs one streaming pass
instead of 10 GB of disk.

| Field | Meaning |
| --- | --- |
| `strip` | Leading path components to remove. Must be 0 or greater. |
| `only` | Archive-relative paths or globs. Must list at least one entry if present. A leading `!` excludes. |
| `archives` | Fetched filenames or globs to unpack whatever their extension. A leading `!` keeps a file whole. Since envy 0.4.9. See [Archive formats](#archive-formats). |

Glob rules:

- An inclusion that matches nothing is an error, and so is a malformed pattern.
  An exclusion that matches nothing is not, because it names something the
  archive did not ship.
- With several fetched files, `only` covers all of them. Each inclusion has to
  match in one of them, not in every one. A file envy copies whole is matched
  by its filename, and is left out unless something selects it.
- A leading `!` excludes rather than includes, and an exclusion beats an
  inclusion, so `{ "**", "!**/*.pdb" }` means everything but the symbols. Since
  envy 0.4.0.
- A selector naming a directory takes its whole subtree.
- `*` and `?` stay inside one path component. `**` spans components and must
  occupy a component by itself, so `lib/**/include` is valid and `lib/**x` is
  not.
- `[a-z]` and `[!a-z]` are character classes. Write `[*]`, `[?]`, and `[[]` for
  literals.
- Matching is case-sensitive on every platform, including Windows.
- Paths are archive-relative. No leading `/`, no `..`.
- A git source is checked out whole, so `only` beside one is an error. So is
  `strip` when the spec fetches no archive. Prune the checkout in a function.

These are the same rules a spec's [`VENDOR`](../vendoring.md#what-gets-copied)
list follows, because both go through the same matcher.

To test a selector list outside a spec, use
[`envy extract --only`](../../reference/cli/extract.md), which runs the same
code.

### string

```lua
STAGE = "unzip -q ../../fetch/payload.zip"
```

The script runs in `work/stage/`, and the fetched files are in `../../fetch`. It
replaces the default extraction rather than following it, so if you write
`STAGE`, unpacking is your job. A product goes in as `{{name}}`, as in
`{{7z}} x ../../fetch/payload.7z`. See
[Naming products in scripts](./products.md#naming-products-in-scripts).

### function

```lua
-- The prebuilt archives carry a whole toolchain, but only the requested tools
-- are wanted. macOS builds from source, so it needs the full tree.
STAGE = function(fetch_dir, stage_dir, tmp_dir, opts)
  local only
  if envy.PLATFORM ~= "darwin" then
    only = {}
    for i, tool in ipairs(opts.tools) do
      only[i] = "bin/" .. tool .. envy.EXE_EXT
    end
  end
  envy.extract_all(fetch_dir, stage_dir, { strip = 1, only = only })
end
```

`envy.extract_all(src_dir, dest_dir, opts?)` extracts every archive in a
directory. `envy.extract(archive, dest_dir, opts?)` extracts one and returns the
file count. Both accept the table form's `strip` and `only`, and
`envy.extract_all` also takes `archives`.

A function `STAGE` can also do nothing, which is how a spec says "this platform
needs no staging":

```lua
STAGE = function(fetch_dir, stage_dir, tmp_dir, opts)
  if envy.PLATFORM ~= "windows" then return end
  -- Windows ships an installer that has to be unpacked by a tool we also fetched
  envy.run('Start-Process -Wait -FilePath "' .. fetch_dir .. '7z2600-x64.exe" ' ..
           '-ArgumentList "/S","/D=' .. stage_dir .. '7z"')
end
```

## Where staging writes

Every form of `STAGE` writes to `work/stage/`, and `BUILD` and `INSTALL` run
there too. When a spec has no `INSTALL`, envy renames the staged tree to `pkg/`,
so a download-and-unpack spec never pays for a second copy. See
[The Package Lifecycle](./lifecycle.md#where-extraction-lands).

## Archive formats

Everything libarchive reads: `tar`, `tar.gz`, `tar.xz`, `tar.bz2`, `tar.zst`,
`zip`, `7z`, `rar`, `iso`, and bare compressed streams. envy detects the format
from content rather than the filename. A `.tgz` that is really a zip still works.
Permissions, timestamps, and symlinks are preserved. See
[Symlinks](./fetch.md#symlinks) for Windows.

A bare compressed stream is a `.gz`, `.bz2`, `.xz`, `.zst`, or `.lzma` whose
name does not end in `.tar` before the suffix. envy decompresses it to one file
named without the suffix, whatever that file holds. `tool.gz` becomes `tool`,
even when `tool` is a tarball. To unpack a tarball shipped that way, extract the
result a second time. Since envy 0.7.1.

Whether envy unpacks a fetched file at all depends on its extension, such as
`.tar.gz`, `.zip`, or `.7z`. envy copies any other file into the package whole.
A Python wheel, a `.jar`, and a `.nupkg` are zips under another name. To unpack
one, name it in `archives`:

```lua
STAGE = { archives = { "*.whl" } }
```

An `archives` entry that matches no fetched file is an error. When an `only`
list matches nothing, the error names any file that envy copied whole but could
have read as an archive.

## See also

- [FETCH](./fetch.md) for where the bytes come from.
- [BUILD](./build.md) for what happens to the staged tree next.
- [`envy extract`](../../reference/cli/extract.md) for the same extractor from the CLI.
