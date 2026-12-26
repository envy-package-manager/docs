---
sidebar_position: 11
title: Platforms
---

# Platforms

envy installs for the machine it is running on. There is no cross-building and
no target triple. A cross-platform repo gets its coverage from a CI matrix, and
every machine resolves its own packages.

Platform filters decide which packages a given machine instantiates.

## Vocabulary

| Form | Example | Matches |
| --- | --- | --- |
| OS | `"linux"` | that OS, any architecture |
| OS and arch | `"darwin-arm64"` | that pair only |

The OS names are `darwin`, `linux`, and `windows`. The architectures are `arm64`
and `x86_64`. In Lua:

| Name | Value on an Apple-silicon Mac |
| --- | --- |
| `envy.PLATFORM` | `"darwin"` |
| `envy.ARCH` | `"arm64"` |
| `envy.PLATFORM_ARCH` | `"darwin-arm64"` |
| `envy.EXE_EXT` | `""`, and `".exe"` on Windows |

An empty or absent filter means everywhere. A filter list matches if any entry
matches.

envy checks the names in every filter. A misspelling is an error instead of a
package that installs nowhere:

```text
error: /home/you/proj/envy.lua: PACKAGES[1]: platforms: unknown platform 'macos'; one is darwin, linux or windows, optionally with -x86_64 or -arm64
```

Filters in a spec are checked from envy 0.10.0.

## The four places filters apply

| # | Where | Decides |
| --- | --- | --- |
| 1 | Manifest entry `platforms = { ... }` | Whether this machine installs the package. |
| 2 | Spec `PLATFORMS = { ... }` | Which platforms have the package's products. |
| 3 | [SETUP](./setup.md) pair `PLATFORMS = { ... }` | Whether this machine runs the pair. |
| 4 | [Product](./products.md) `platforms = { ... }` | Which platforms have one product. |

Only (1) decides whether a package installs. A spec's `PLATFORMS` does not stop
that, and it does not stop a selected SETUP pair from running. To keep a package
off a machine, filter the manifest entry.

```lua title="envy.lua: (1) the project only wants apt on Linux"
PACKAGES = {
  { spec = "acme.apt@r0", source = specs .. "acme.apt.lua",
    platforms = { "linux" },
    options = { packages = { "libudev-dev" } },
    setup = { "packages" } },
}
```

```lua title="acme.jlink.lua: (2) and (3)"
PLATFORMS = { "darwin", "linux", "windows" }     -- (2) all three, explicitly

SETUP = {
  udev_rules = {
    PLATFORMS = { "linux" },                     -- (3) kernel rules are Linux-only
    CHECK = ..., INSTALL = ...,
  },
}

PRODUCTS = function(opts)
  local products = { JLinkExe = exe("JLink") }
  if envy.PLATFORM == "linux" then
    products.jlink_udev_rules = { value = "99-jlink.rules", script = false }  -- Linux hosts only
  end
  return products
end
```

### How (1), (2) and (4) combine

envy intersects the entry's list, the spec's list, and the product's list. The
result decides which product scripts [`envy install`](../../reference/cli/install.md)
writes for that product: the POSIX script if it names `darwin` or `linux`, the
Windows `.exe` if it names `windows`. Only OSs the manifest's `@envy platforms`
declares get scripts, so a project declared `"posix"` gets no Windows files at
all. If the lists share nothing, the product gets no script, with no error.

An OS entry covers its architectures, so lists of different granularity meet at
the narrower entry. Since envy 0.7.1.

| Entry `platforms` | Spec `PLATFORMS` | Intersection |
| --- | --- | --- |
| absent | absent | every platform |
| `{ "linux" }` | absent | `linux` |
| absent | `{ "windows" }` | `windows` |
| `{ "linux", "darwin" }` | `{ "darwin" }` | `darwin` |
| `{ "darwin", "linux" }` | `{ "darwin-arm64", "linux-x86_64" }` | `darwin-arm64`, `linux-x86_64` |
| `{ "linux" }` | `{ "darwin" }` | none, so no product scripts |

Product scripts come in two kinds, so the scripts themselves only tell POSIX from
Windows. A product limited to `linux` still gets its POSIX script on a Mac. From
envy 0.10.0, running that script on the Mac is an error, and so is asking for
the product by name:

```shell-session
$ envy product ql
error: product: no package on this host provides 'ql'
```

A `{{ql}}` in another spec's script fails the same way. `envy product` with no
name still lists the product, because the list covers every platform.

Naming a package that its entry excludes is different. `envy install acme.apt@r0`
on macOS is an error, because you asked for something specific that cannot
happen.
A filter that does less is fine. A query that silently does nothing is not.

## Switching inside a spec

Platform logic is ordinary Lua, and it can define different verbs per platform:

```lua
if envy.PLATFORM == "windows" then
  FETCH = "https://github.com/PolarGoose/Ragel-for-Windows/releases/download/ragel-6.10/Ragel.zip"
  PRODUCTS = { ragel = "Ragel.exe" }
else
  FETCH = "https://www.colm.net/files/ragel/ragel-6.10.tar.gz"
  STAGE = { strip = 1 }
  BUILD = function(install_dir) return "./configure --prefix=" .. install_dir .. "\nmake -j" end
  INSTALL = "make install"
  PRODUCTS = { ragel = "bin/ragel" }
end
```

Two smaller patterns:

```lua
-- Fail loudly on a platform the vendor does not publish for.
FETCH = function(tmp_dir, opts)
  local key = ({ darwin = "macos", linux = "linux", windows = "win64" })[envy.PLATFORM]
  assert(key, "unsupported platform: " .. envy.PLATFORM)
  return base .. "tool-" .. opts.version .. "-" .. key .. ".tar.gz"
end

-- Vendor arch naming rarely matches envy's, so normalize once.
local arch = (envy.ARCH == "arm64") and "aarch64" or envy.ARCH
```

## Not the same thing: `@envy platforms`

The manifest header's `@envy platforms` names the OSs the project's bin
directory serves: `"posix"`, `"windows"`, or `"all"`. `envy install` writes the
bootstrap scripts and product scripts for each declared OS, from whatever
machine it runs on, and deletes its own files for any other.

```lua title="envy.lua"
-- @envy platforms "all"
```

It says nothing about which packages install. A macOS machine still installs
macOS packages. The directive exists so a cross-platform repo can commit working
product scripts for colleagues on other systems. A machine whose OS the
directive leaves out may not change the project, so `envy install` there is an
error. See [Product Scripts](../environment/product-scripts.md).

## See also

- [Anatomy of a Spec](./index.md#specs-run-on-the-host) for why everything is host-relative.
- [Package Entries](../projects#package-entries) for the `platforms` field.
- [SETUP](./setup.md) and [Products](./products.md) for the other two filter sites.
