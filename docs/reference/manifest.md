---
sidebar_position: 2
title: Manifest Reference
---

# Manifest Reference

Terse companion to [Projects & Manifests](/concepts/projects).

## `@envy` header directives

| Directive | Default | Meaning |
| --- | --- | --- |
| `bin "<relpath>"` | **required** | Project bin directory, relative to the manifest. |
| `platforms "posix\|windows\|all"` | none | The OSs the bin directory serves. `posix` is macOS and Linux. Required by `envy install`. Requires envy 0.9.0. |
| `version "x.y.z"` | resolved dynamically | Pinned envy release, `MAJOR.MINOR.PATCH`. Without it, the bootstrap script takes the latest it can resolve. |
| `sha256sums "<64 hex>"` | none | sha256 of the release's `SHA256SUMS` file. Requires `version`. |
| `mirror "<url>"` | GitHub releases | Where to download envy itself. `https://`, `s3://`, and `file://` all work. |
| `root "true\|false"` | `true` | Whether [discovery](/concepts/projects#manifest-discovery) stops here. |
| `cache-local "<path>"` | none | Project-local cache tree, relative to the manifest. Declaring it makes local the project's default. Requires envy 0.2.0. |
| `cache-mode "local\|shared"` | implied by `cache-local` | Overrides that implication. Requires envy 0.2.0. |
| `state-dir "<path>"` | manifest's directory | Where `envy cache --local/--shared` writes its marker. Requires envy 0.2.0. |
| `schema "N"` | none | Manifest schema version, a positive integer. |

From envy 0.9.0, every reader parses the header the same way: envy, both
bootstrap scripts, and the four shell hooks. envy rejects anything another
reader could see differently.

- A directive is one form: `--`, a blank, `@envy`, a blank, a key of `a-z`,
  `0-9` and `-`, a blank, and a quoted value. Blanks are spaces or tabs.
  Anything after the closing quote is ignored.
- There are no escapes. The value is every byte up to the next `"`.
- A value may not be empty, start or end with a space, hold a non-ASCII or
  control byte, or hold `!`.
- A key may appear once.
- `version` is `MAJOR.MINOR.PATCH`. `root` is `"true"` or `"false"`.
- A comment that starts `@envy` in any other form, such as `--@envy` or an
  unquoted value, is an error rather than a comment.
- A directive is a comment line before the manifest's first line of Lua. The
  first line of code ends the header, and a `-- @envy` comment below it is just a
  comment.
- An unknown key is an error under the envy release that `version` pins, since
  the manifest was written for it. Any other envy warns and reads past it, so an
  older envy can still re-exec into a newer pin. The bootstrap scripts and hooks
  ignore unknown keys.
- `cache-local` and `state-dir` are relative literals anchored to the manifest's
  directory, never to your working directory. No expansion of any kind: `..`, a
  leading separator, a drive letter, `~`, `$VAR` and `%VAR%` are all rejected. An
  absolute cache root is `ENVY_CACHE_ROOT`'s job. See
  [The Cache](/concepts/cache#where-the-root-lives).
- `bin` is anchored the same way, and validated the same way: no drive letter,
  no leading separator, no `~`, `$` or `%`. `.` and `..` stay legal, because
  `bin "."` is a supported flat layout and an escaping bin directory is the
  design under `root "false"`. [`envy install`](./cli/install.md) judges whether
  a given escape is safe.
- `platforms` takes `"posix"`, `"windows"`, or `"all"`. A machine whose OS it
  leaves out may read the project but not change it. See
  [Projects & Manifests](/concepts/projects#one-manifest-three-platforms).
- `cache-posix`, `cache-win`, and `package-depot` raise an error naming what to
  use instead: `cache-local`, and a `PACKAGE_DEPOTS` global.
- `sha256sums` without `version` is an error. A sums pin names one release, so it
  is meaningless when the version is resolved dynamically.

Errors name the manifest:

```text
error: /src/app/envy.lua: unknown '@envy' directive 'cache-locl'
error: /src/app/envy.lua: '@envy root' appears twice; give it once
error: /src/app/envy.lua: malformed '@envy' directive (blank at an end of value): '-- @envy root " true"'; the form is: -- @envy <key> "<value>"
error: /src/app/envy.lua: '@envy version' must be MAJOR.MINOR.PATCH, got '0.9'
```

The bootstrap scripts refuse a malformed, empty, or repeated directive, and a
`version` that is not `MAJOR.MINOR.PATCH`, before they download anything.

## Globals

| Global | Type | Meaning |
| --- | --- | --- |
| `PACKAGES` | array | Package entries. Required. |
| `BUNDLES` | table | Alias to `{ identity, source, ref, submodules, sha256 }`. |
| `PACKAGE_DEPOTS` | array | Depot index URIs, or `{ DEPENDS, FETCH }` tables. Root manifest only. |
| `DEFAULT_SHELL` | constant, table, or function | Shell for string verbs. See [Shells & Scripts](/concepts/shells). Root manifest only. |
| `VENDOR_ROOT` | string | Project-relative directory that `vendor = true` entries land under. See [Vendoring](/concepts/vendoring). Root manifest only. Requires envy 0.4.0. |
| `COMMANDS` | table | Bin directory names mapped to what they run: an argv, a function returning one, or a script. See [Project Commands](/concepts/environment/commands). Root manifest only, and a subproject's is ignored until the root assigns it. Requires envy 0.9.0. |

Manifests are Lua, so `envy.subproject`, `envy.extend`, and `envy.abspath` are
all available. See [Lua API](./lua-api.md).

## Package entry fields

| Field | Type | Notes |
| --- | --- | --- |
| `spec` | string | Required. `namespace.name@revision`. |
| `source` | string | URL, path, or git URL. Mutually exclusive with `bundle`. A `{ fetch, dependencies }` table is rejected here, because nothing could call the function. See [Fetch Dependencies](/concepts/dependencies/fetch-dependencies#where-it-can-be-declared). |
| `bundle` | string or table | A `BUNDLES` alias, or an inline bundle table. Requires `spec`. |
| `sha256` | string | Pins a spec file. Cannot be empty. |
| `ref` | string | Required for a git source, and an error on any other. A full commit sha, or a branch or tag name. A short sha is an error from envy 0.5.0. |
| `submodules` | boolean or array of strings | Git sources only. Check out the spec repository's submodules: `true` for all, or path selectors. Part of the spec's cache key. See [Submodules](/concepts/specs/fetch#submodules). Requires envy 0.5.0. |
| `options` | table | Part of the package identity. Functions and numbers that are not finite are rejected. |
| `platforms` | array of strings | Skip this entry on other platforms. Each name is `darwin`, `linux`, or `windows`, optionally with `-x86_64` or `-arm64`. From envy 0.9.0 any other name fails the load. |
| `setup` | array of strings | Select [`SETUP`](/concepts/specs/setup) pairs by name. |
| `needed_by` | string | One of `check`, `import`, `fetch`, `stage`, `build`, `install`. Defaults to `build`. |
| `product` | string | Makes this a [product dependency](/concepts/dependencies/declaring#product). |
| `vendor` | boolean, string, or table | Copy this package into the project tree. See [the forms below](#vendor-forms). Manifest entries only. Requires envy 0.4.0. |
| `weak` | table | Not accepted on a manifest entry. Declare weak references in a spec's [`DEPENDENCIES`](/concepts/dependencies/declaring#weak). |

An entry is always a table. There is no bare-string shorthand, and every entry
needs a `source` or a `bundle`.

Since envy 0.3.1 an unknown key is an error rather than an inert field, and the
message lists what the entry shape accepts:

```text
error: /src/app/envy.lua: PACKAGES[2]: Package: unknown key 'platfroms'; allowed keys are ENVY_BASE, ENVY_BUNDLES, needed_by, options, platforms, product, ref, setup, sha256, source, spec, submodules, vendor
```

The wrapper names the file and the index, so a typo in a fifty-entry manifest
points at one line.

A `nil` inside a list is an error too, from envy 0.10.0. Lua would otherwise drop
the entries after it:

```text
error: /src/app/envy.lua: PACKAGES must not have holes: [2] is nil
```

## `vendor` forms

Copies the package's installed files into the project tree. See
[Vendoring](/concepts/vendoring) for the whole feature.

| Form | Meaning |
| --- | --- |
| `vendor = true` | Copy to a derived name under `VENDOR_ROOT`. |
| `vendor = false` | Do not copy. Same as omitting the key, so the setting toggles without being deleted. |
| `vendor = "deps/cobs"` | Copy to exactly that directory, relative to the root manifest. Needs no `VENDOR_ROOT`. |
| `vendor = { path = "deps/cobs", auto_sync = false }` | The same two settings written out. Both keys are optional, and any other key is an error. |
| `vendor = {}` | Same as `vendor = true`. |

`auto_sync` defaults to `true`, which means a destination that no longer matches
the package is replaced with a new copy. `false` reports the mismatch as a warning
and leaves the directory alone, until
[`envy vendor --force`](./cli/vendor.md) is run against it.

A derived name is `name`, escalating to `namespace.name`, then
`namespace.name@revision`, then that plus a hash of the options, and only as far
as it must to stay unique across the manifest. An explicit path never escalates.

Paths must be relative, with no leading separator, no drive letter, no `.` or
`..` component, and no `~`, `$` or `%`.

```lua
VENDOR_ROOT = "third_party"

PACKAGES = {
  { spec = "local.nanocobs@r3", source = envy.abspath("envy/nanocobs.lua"),
    vendor = true },                                  -- third_party/nanocobs
  { spec = "acme.armgcc@r1", source = "https://specs.acme.example/armgcc.lua",
    sha256 = "e3b0c442...52b855", vendor = "toolchains/armgcc" },   -- exactly there
  { spec = "local.patched@r1", source = envy.abspath("envy/patched.lua"),
    vendor = { auto_sync = false } },                 -- report drift, do not repair
}
```

An entry that takes its spec from a `bundle` is its own narrower shape, without
`source`, `sha256`, `ref`, or `submodules`, since the bundle declaration carries
those. It can carry `vendor` from envy 0.4.6 on. Before that the key was
rejected there as unknown, which took vendoring away from any spec that moved
into a bundle.

## Bundle entry fields

| Field | Notes |
| --- | --- |
| `identity` | Required. The bundle's `BUNDLE` value, `namespace.name@revision`. |
| `source` | Required. Git URL, archive URL, local path, or a `{ fetch, dependencies }` table for a [custom fetch](/concepts/dependencies/fetch-dependencies). |
| `ref` | Required for a git source. A full commit sha, since a branch or tag name moves. |
| `submodules` | Git sources only. `true` or path selectors, for a bundle whose specs live in submodules. Part of the bundle's cache key. Requires envy 0.5.0. |
| `sha256` | For an archive source, a URL or a local file. An error on a directory. |

Declaring the same bundle identity twice with different sources or refs is an
error.

## `PACKAGE_DEPOTS` forms

```lua
PACKAGE_DEPOTS = {
  "s3://acme-envy-packages/packages.txt",     -- plain URI

  { DEPENDS = { "tools.registry-cli@r1" },    -- fetched through a tool
    FETCH = function(ctx)
      local cli = envy.path.join(ctx.deps["tools.registry-cli@r1"].pkg_path, "bin", "reg")
      local index = envy.path.join(ctx.tmp_dir, "packages.txt")
      envy.run(cli .. " download envy-packages/packages.txt " .. index)
      return index
    end },
}
```

`FETCH(ctx)` gets `ctx.tmp_dir` and `ctx.deps[identity].pkg_path`, and returns
index text, a path to an index file, or an array of `{ url, sha256 }`. See
[Package Depots](/concepts/depots).

## A complete manifest

```lua title="envy.lua"
-- @envy schema "1"
-- @envy version "0.10.0"
-- @envy bin "bin"
-- @envy platforms "all"
-- @envy root "true"

BUNDLES = {
  ["first-party"] = {
    identity = "envy.package-specs@r3",
    source = "https://github.com/envy-package-manager/package-specs.git",
    ref = "ded36a39bbf13744f5a0e539f2f4741fecb61dd0",
  },
}

PACKAGE_DEPOTS = { "s3://acme-envy-packages/packages.txt" }

PACKAGES = {
  -- From the bundle, pinned by option.
  { spec = "envy.cmake@r0", bundle = "first-party", options = { version = "4.4.0" } },
  { spec = "envy.ninja@r0", bundle = "first-party", options = { version = "1.13.2" } },

  -- A local spec file next to this manifest.
  { spec = "local.mytool@r1", source = envy.abspath("envy/mytool.lua") },

  -- A spec fetched from a URL, pinned by hash.
  { spec = "acme.protoc@r2",
    source = "https://specs.acme.example/protoc.lua",
    sha256 = "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
    options = { version = "35.1" } },

  -- Linux-only, and it mutates the host, so a SETUP pair is selected.
  { spec = "acme.apt-packages@r1", bundle = "first-party",
    platforms = { "linux" }, setup = { "build_essential" } },
}
```

## Errors you will meet

| Message | Cause |
| --- | --- |
| `Manifest missing required '@envy bin' directive.` | No `bin`. |
| `manifest lacks '@envy platforms'; declare the OSs its bin dir serves` | `envy install` writes the bin directory and the header names no OSs. Add `-- @envy platforms "all"`, or `"posix"` or `"windows"`. |
| `install: '@envy platforms "windows"' excludes this host's OS (darwin)` | This machine's OS is not one the project serves. Widen the directive to work on the project here. |
| `unknown '@envy' directive 'x'` | A misspelled key, under the envy the manifest pins. Another envy only warns. |
| `'@envy x' appears twice; give it once` | Each key may appear once. |
| `malformed '@envy' directive (...)` | The line starts `-- @envy` but breaks the one form. The reason is in parentheses. |
| `'@envy bin' must be relative, with no leading separator: '/opt/bin'` | The bin path has a leading separator, a drive letter, or a `~`, `$` or `%`. |
| `Package cannot specify both 'source' and 'bundle' fields` | Pick one. |
| `Package: unknown key 'x'; allowed keys are ...` | A typo, or a field that belongs on a different entry shape. |
| `Package 'source' cannot be a { fetch = ... } table` | Move the declaration into a spec's `DEPENDENCIES` or a `BUNDLES` table. |
| `manifest PACKAGES entries cannot be weak` | Weak references belong in a spec's `DEPENDENCIES`. |
| `Package with 'bundle' field requires 'spec' field` | A bundle entry needs the spec identity. |
| `Bundle alias 'x' not found in BUNDLES table for spec '...'` | Typo, or the alias is declared in a different manifest. |
| `'@envy sha256sums' requires '@envy version'` | Add the version, or drop the pin. |
| `'@envy deploy' directive removed: install always stamps product scripts; delete it` | The header still has a `deploy` line. From envy 0.9.2, `envy install` always writes product scripts. Delete the line. Another envy only warns. |
| `PACKAGES[1]: platforms: unknown platform 'macos'` | A platform name envy does not know. Use `darwin`, `linux`, or `windows`, optionally with `-x86_64` or `-arm64`. |
| `PACKAGES must not have holes: [2] is nil` | A `nil` in the list, often a misspelled variable. |
| `Spec: ref requires a git source, not <source>` | `ref` on a URL or a path. Drop it, or point `source` at a git repository. |
| `ENVY_CACHE_MODE_OVERRIDE must be "local" or "shared", got: 'x'` | The variable in your environment, not the manifest. Fix it or unset it. |
| `vendor: 'x' vendors to bin, which would erase bin` | The destination is the bin directory, `.git`, or `envy.lua`. Pick another path. |
| `package 'x' asks to be vendored, but the manifest sets no VENDOR_ROOT` | `vendor = true` with no `VENDOR_ROOT`. Add the global, or give the entry a path. |
| `vendor destination collision: 'a' and 'b' both vendor to <dir>` | Two explicit paths naming one directory. Derived names escalate instead. |
| `nested vendor destinations: ... one would be erased by the other` | One destination sits inside another, and vendoring replaces a destination whole. |
| `Package 'vendor' must be a boolean, a project-relative path, or a table of { path, auto_sync }` | A number, or some other type. |
| `Package 'vendor' path cannot be empty; use vendor = true to derive one` | `vendor = ""`. |
| `package 'x' is declared USER_MANAGED, which has no cached payload to vendor` | A host-mutating package has nothing to copy. |

## See also

- [Projects & Manifests](/concepts/projects) for the concepts
- [Spec Reference](./spec-globals.md)
- [`envy init`](./cli/init.md), which writes a minimal manifest for you
