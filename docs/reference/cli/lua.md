---
sidebar_position: 16
title: envy lua
---

# `envy lua`

Run a Lua script inside envy's runtime, with the full `envy.*` API loaded. Use it
as a scratchpad while authoring specs. Exercise a helper, check what a platform
string resolves to, or prototype a `BUILD` body without waiting on a fetch, a
stage, and a cache lock.

## Usage

```
envy lua <script>
```

## Arguments

| Argument | Meaning |
| --- | --- |
| `script` | Path to a Lua file. Required, and it must exist. There is no REPL. |

## What is in scope

Everything a spec can call that does not need a package behind it:

| Name | Purpose |
| --- | --- |
| `envy.info`, `envy.warn`, `envy.error`, `envy.debug` | Logging at each level, on stderr. `print` is rerouted to `envy.info`. |
| `envy.stdout` | Raw stdout, for scripts whose output is data. |
| `envy.PLATFORM`, `envy.ARCH`, `envy.PLATFORM_ARCH`, `envy.EXE_EXT` | Host identification, as specs see it. |
| `envy.extend`, `envy.loadenv`, `envy.abspath` | Table extension, and paths and modules resolved against the calling file. |
| `envy.path.join`, `.trim`, `.basename`, `.dirname`, `.stem`, `.extension` | Path manipulation, plus `envy.copy`, `envy.move`, `envy.remove`, `envy.exists`, `envy.is_file`, and `envy.is_dir`. `trim` requires envy 0.9.0. |
| `envy.run` | Run a shell script, one string or an array of lines, the way a phase verb does. Returns `{exit_code, stdout, stderr}`. Options include `capture`, `check`, `cwd`, `env`, `shell`, `quiet`. |
| `envy.extract`, `envy.extract_all`, `envy.verify_hash` | The archive and hashing verbs. |
| `ENVY_SHELL.BASH`, `.SH`, `.CMD`, `.POWERSHELL` | Shell constants for string verbs. |

## What is not

There is no package, no phase, and no manifest, so the calls that need one fail
rather than guessing:

| Call | What you get |
| --- | --- |
| `envy.product`, `envy.package` | `not in phase context (missing pkg)`. Both authorize against a dependency edge, and a bare script has none. |
| `{{name}}` in an `envy.run` script | `envy.run: '{{cmake}}' names a product, but no package's phase runs this`. A product placeholder needs a phase. `{{{{x}}}}` still prints the text `{{x}}`. |
| `envy.commit_fetch` | `can only be called from FETCH phase with cache lock active`. |
| `envy.loadenv_spec` | `can only be called within phase functions, not at global scope`. |
| `envy.loadenv_bundle` | `manifest scope only; a spec reaches a bundle it declared with envy.loadenv_spec(identity, module)`. It resolves a `BUNDLES` alias, and a script has no `BUNDLES`. |

`envy.fetch` needs no phase, but it does need `{ dest = <dir> }`, since there is
no `tmp_dir` to default to.

`envy.subproject` is not installed at all. It composes manifests, and `envy lua`
runs a script rather than loading a manifest. `envy.PROJECT_ROOT` and
`envy.IS_SUBPROJECT` are `nil` for the same reason.

A Lua error exits non-zero with the message and traceback, formatted the way a
failing spec's error is.

## Examples

### To check what a spec will see on this machine

```bash
cat > /tmp/probe.lua <<'LUA'
envy.info(envy.PLATFORM_ARCH)                  -- darwin-arm64
envy.info("exe suffix: [" .. envy.EXE_EXT .. "]")
LUA
envy lua /tmp/probe.lua
```

The fastest way to settle a cross-platform naming question, with no manifest and
no package involved.

### To debug a download URL before putting it in a spec

```lua title="/tmp/url.lua"
local url = "https://cdn.example/tool/%s/tool-%s.tar.gz"
for _, v in ipairs({ "1.2.0", "1.3.0" }) do
  envy.info(url:format(v, envy.PLATFORM_ARCH))
end
```

```bash
envy lua /tmp/url.lua
```

The script prints the URL each version would fetch on this machine, with no
download and no spec involved.

### To prototype a build command

```lua title="/tmp/try-build.lua"
local r = envy.run("cmake --version", { capture = true })
envy.info("exit " .. r.exit_code .. ": " .. r.stdout)

envy.run({ "cd build", "cmake --build . --target all" })   -- array of script lines
```

```bash
envy lua /tmp/try-build.lua
```

`envy.run` takes shell script text rather than an argv array, and an array is
joined into successive lines. Output is captured rather than echoed, so pass
`capture = true` to see `stdout` and `stderr`. A non-zero exit raises by default,
which is why a phase stops on a failed command. All of that behaves here as it
does inside a spec.

### To write a small repo utility on envy's runtime

```bash
envy lua tools/gen-hashes.lua > specs/hashes.lua
```

`envy.stdout` writes to stdout while logging stays on stderr, so a generator
script is safe to redirect.

## See also

- [Lua API](../lua-api.md) for the full surface.
- [Spec Reference](../spec-globals.md)
- [Writing a Spec](/guides/writing-a-spec)
