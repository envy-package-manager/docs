---
sidebar_position: 2
title: envy for Agents
slug: /agents
---

# envy for agents

> This page is intentionally not prose. It is a low-token, maximal-density summary for AI coding agents. Humans should read the rest of the manual.

envy = per-project package manager. Lua manifest `envy.lua` at project root pins everything incl. envy itself. envy itself needs no install. No server, registry, lockfile. Committed bootstrap `<bin>/envy` + `envy.bat` downloads pinned envy on first run.

**Current release 0.10.0.** `(0.x.y+)` = minimum version, check the project's `@envy version`. Unmarked = 0.3.0+. Newest (0.10.0): git over SSH runs host `ssh`, STAGE always in `work/stage/`, empty package = error, ambiguous query = error, off-platform product refused, `DEFAULT_SHELL` in package hash, `ENVY_CACHE_MODE_OVERRIDE`, read-only caches, unknown spec fields + list holes = errors. 0.9.2: `@envy deploy` REMOVED (every `install` stamps product scripts), install checks products exist, `bundle = true` sibling specs, `envy run` `--` only right after the program.

Release assets under `https://github.com/envy-package-manager/envy/releases/download/v<ver>/`: `envy-{linux,darwin}-{x86_64,arm64}.tar.gz`, `envy-windows-{x86_64,arm64}.zip`, `SHA256SUMS`. Archived binary already 0755. Linux needs glibc 2.38+.

## manifest + spec

```lua
-- @envy version "0.10.0"
-- @envy sha256sums "9f2c...e10b"
-- @envy bin "bin"
-- @envy platforms "all"

BUNDLES = {
  ["first-party"] = {
    identity = "envy.package-specs@r5",
    source = "https://github.com/envy-package-manager/package-specs.git",
    ref = "<full sha from `envy git-resolve <url> main`>",
  },
}

VENDOR_ROOT = "third_party/vendored"   -- only if something below vendors

PACKAGES = {
  -- from a bundle
  { spec = "envy.cmake@r1", bundle = "first-party", options = { version = "4.4.3" } },
  { spec = "envy.ninja@r0", bundle = "first-party", options = { version = "1.13.2" } },
  -- from a URL, pinned
  { spec = "acme.mytool@r0", source = "https://example.com/specs/mytool.lua",
    sha256 = "24ad...37be" },
  -- local file, with options, copied into the tree for a GN/Bazel build
  { spec = "local.nanocobs@r3", source = envy.abspath("envy/nanocobs.lua"),
    options = { version = "0.4.1" }, vendor = true },
}

COMMANDS = {                                   -- 0.9.0+, root only, see [commands](#commands)
  cmake = { install = true },                  -- bin/cmake: whole `envy install`, then cmake
  build = { "{{cmake}}", "--build", "out" },   -- argv, caller's args appended
}
```

- header: before first code line, one per line, exactly `-- @envy <key> "<value>"`. `bin` required. Strict (0.9.0+): no escapes, value non-empty/unpadded/ASCII/no `!`, key once, `version` = `X.Y.Z`, `root` = `true|false`. Unknown key = error under the pinned envy (`unknown '@envy' directive 'cache-locl'`), warn otherwise. `deploy` same, as `'@envy deploy' directive removed: install always stamps product scripts; delete it` (0.9.2+).
- bundle contents NOT discoverable from envy (no `envy bundle list`): read the bundle repo (`package-specs`: `specs/` + README table). `ref` = full sha. Wrong `@rev` = hard error, no fallback.
- list with a hole (`PACKAGES`, `DEPENDENCIES`, `envy.extend` args) = error (0.10.0+): `PACKAGES must not have holes: [2] is nil`, usually a misspelled variable.
- entry `sha256` pins the SPEC file, not what the spec fetches. Bundle entry: no `sha256`/`ref` (`BUNDLES` carries the pin), `vendor` ok (0.4.6+).

```lua
IDENTITY = "acme.mytool@r0"
PLATFORMS = { "darwin", "linux", "windows" }
EXPORTABLE = true

-- plain Lua, file-scope locals ok. Key hashes by EVERY option the payload varies with.
local hashes = {
  ["libusb/hidapi"] = {
    ["1.4.0"] = { ["darwin-arm64"] = "24ad...37be", ["linux-x86_64"] = "8c91...02af" },
  },
}

OPTIONS = {
  version = { required = true, type = "string" },
  repo    = { required = true, type = "string" },
}

-- 0.4.2+. extra label on progress rows (+ cache dir 0.6.0+), for one spec instantiated many times
DISPLAY = function(opts) return opts.repo end

-- 0.6.0+, these args 0.8.0+. see env. pkg_dir = payload, pkg_state_dir = consumer's mutable state.
-- both end in a separator: envy.path.trim (0.9.0+) for env values
ENV = function(pkg_dir, pkg_state_dir, opts)
  return { MYTOOL_HOME = envy.path.trim(pkg_dir), MYTOOL_CACHE = envy.path.trim(pkg_state_dir) }
end

FETCH = function(tmp_dir, opts)
  local ext = (envy.PLATFORM == "windows") and ".zip" or ".tar.gz"
  return {
    source = "https://github.com/" .. opts.repo .. "/releases/download/v"
             .. opts.version .. "/mytool-" .. envy.PLATFORM_ARCH .. ext,
    sha256 = hashes[opts.repo][opts.version][envy.PLATFORM_ARCH],
  }
end

STAGE = { strip = 1 }

-- product NAMES are manifest-global, duplicate = error: derive from an option if
-- instantiated >1x. Runs BEFORE OPTIONS validates: guard every read.
PRODUCTS = function(opts)
  local repo = opts.repo or ""
  return { [repo:match("[^/]+$") or "mytool"] = "bin/mytool" .. envy.EXE_EXT }
end
```

- OPTIONS keys exactly `required`, `type` (`string|int|float|boolean|table|list|semver`), `range` (`">=1 <=64"`, semver: npm grammar `^ ~ || !=`, no hyphen ranges, must parse whole, error shows column (0.4.13+)), `choices` (array), `validate` (fn: `nil`/`true` ok, `false` fail, string = message shown). Or `OPTIONS = function` validator. **No `default`**: omitted option = `nil` in every verb. Unknown schema key = error (0.10.0+).
- `envy.PLATFORM` `darwin|linux|windows`, `envy.ARCH` `arm64|x86_64`, `envy.PLATFORM_ARCH` `darwin-arm64` etc, `envy.EXE_EXT` `.exe`|`""`, `envy.PROJECT_ROOT` (0.6.0+) root manifest dir in specs/phases/SETUP (= SETUP cwd), subproject's own dir in its manifest (0.7.0+, see [superprojects](#superprojects)), `nil` under `envy lua`, never bake into a payload or options. `envy.IS_SUBPROJECT` (0.7.0+) manifest only: `true` in subproject, `false` in root, `nil` in specs.

First binary (only step `init` cannot bootstrap):

```bash
curl -fsSL -O https://github.com/envy-package-manager/envy/releases/latest/download/envy-darwin-arm64.tar.gz
tar -xzf envy-darwin-arm64.tar.gz -C /tmp
/tmp/envy init . ./bin --platform all --pin-sums   # writes envy.lua + bin/, then delete /tmp/envy
```

Commit `envy.lua`, WHOLE bin dir incl. Windows `*.exe` shims (`!bin/*.exe` past a `*.exe` ignore, install warns; `.gitattributes` `bin/** -text`), `.luarc.json` (machine-independent, `~`/`${env:...}` placeholders). `init` gitignores `.envy/`, `.envy-cache-*`.

Existing project: running a tool needs NO setup step. `./bin/<tool>` or `./bin/envy run <cmd>` bootstraps envy + installs that tool's subgraph on demand. Build = project's choice (check README). Best practice: unconditional `envy install` before build starts (no-op ~ms, silent on tty). Usual form: alias build tools in COMMANDS, `ninja = { install = true }` (full install, then forwards to product w/ caller's args), `gn = { install = true, run = {"{{gn}}", "--ninja-executable={{ninja}}"} }`. Else first line of build script / own CI step. Without it, parallel builds (ninja/siso/`make -j`) install per tool on demand → install output interleaved in build log, `product --json` paths (never installs) may not exist yet. Windows `bin\envy.bat`, `bin\<tool>.exe` (0.9.0+). Shell hook activates the project (bin dir on PATH + packages' ENV), so bare `envy install` / `cmake` (the form the rest of the docs use). CI/scripts: explicit path, or `envy run [--activate]`.

## model

- manifest globals: `PACKAGES` (required), `BUNDLES`, `PACKAGE_DEPOTS`, `DEFAULT_SHELL`, `VENDOR_ROOT`, `COMMANDS` (0.9.0+). Real Lua: conditionals, `envy.subproject`, `envy.extend` legal.
- directives: `version` pins envy. `sha256sums` pins release checksums, needs `version`. `bin` REQUIRED, relative to manifest, no drive / leading sep / `~` / `$` / `%` (`.`/`..` legal, `install` judges escape). `platforms "posix|windows|all"` (0.9.0+) = OSs the bin dir serves, REQUIRED by `install` (`--sync-only` too): launcher + product scripts per declared OS from ANY host, envy's own files for other OSs deleted (`Removed .../envy.bat: its platform is not in '@envy platforms'`). Host OS outside it: `install package product <name> bin export vendor import use state clean`, `cache --local/--shared` refuse. Listings, activation run anywhere. `mirror` = release mirror. NO `deploy` (0.9.2+): every `install` stamps product scripts + COMMANDS entries. Pin < 0.9.2 needs `deploy "true"` for them (default false). `root "true|false"` superproject boundary, default true. `cache-local` = cache tree in project, tuned by `cache-mode`, `state-dir` (0.2.0+). `cache-posix`/`cache-win` = errors. `schema`.
- spec = one package recipe. `IDENTITY = "ns.name@rev"` required, `@rev` versions the SPEC not the payload, `local.*` = project-local. Package = `(identity, options, platform)`. Canonical key `ns.name@rev{["k"]=v,...}`, keys quoted + sorted. Option tables: all string keys or contiguous `1..n`, no functions, any depth.
- verbs `FETCH → STAGE → BUILD → INSTALL`, plus `SETUP` (named CHECK/INSTALL pairs). See [verb forms](#verb-forms).
- products: `PRODUCTS = { cmake = "bin/cmake" }`. Consumers name the product, not the identity: `envy product cmake`, `envy.product("cmake")`, `./bin/cmake`. Non-executable (header, data file): `PRODUCTS = { doctest_h = { value = "doctest.h", script = false } }` = no product script, path via `envy product doctest_h`.
- product check (0.9.2+): after INSTALL, every path product this OS gets must exist in `pkg/` exactly (Windows: with `envy.EXE_EXT`), and every command-function arg under `pkg_dir` (globs, path lists skipped). Miss = package fails, entry incomplete, all misses listed: `local.s@r0: product 'tool' names bin/typo, which INSTALL did not produce`. Cache hits, depot/`envy import` trusted.
- command products (0.8.0+): `yarn = { command = { "{{node}}", "{{yarn.cjs}}" } }`, excludes `value`. Or `command = function(pkg_dir, pkg_state_dir, opts)` → argv (0.9.0+, ENV's args, runs at each use + resolution, never read the payload), own files join `pkg_dir` instead of public path products. `{{name}}` = product of this pkg or its dep closure, checked at resolve. Path product may sit mid-element (`--x={{node}}`), command product fills whole element (spliced). Rendered at each use, not in payload. `envy.product` refuses it → `{{yarn}}` in phase text. `envy product yarn` = shell-quoted line, `--json` = argv array, function off its platforms lists `(function)`.
- **`{{name}}` in phase text (0.9.0+)**: string verbs, strings verb fns return, SETUP strings, `envy.run` scripts, expanded before any shell. `BUILD = [[{{cmake}} -B out -G Ninja -DCMAKE_MAKE_PROGRAM={{ninja}}]]`. Path product = text UNQUOTED, trailing sep dropped (cache path must be letters/digits/`/ : . _ + @ ~ -`, else error). Command product = quoted argv, whole words only (`X={{yarn}}`, in quotes, heredoc, custom shell = error). `{{{{x}}}}` = literal `{{x}}`. Scope = `envy.product`'s. Checked on miss before fetch. PowerShell: quoted path needs `&`.
- **bare names in phases (0.9.0+)**: run by the pinned envy (and under `@envy deploy` before 0.9.2), fetch..install phases get the bin dir on PATH behind closure ENV: a Makefile's bare `yarn` runs what `{{yarn}}` would (`ENVY_PHASE`), no activation/install. Unreachable name = whatever PATH holds past bin dir. Not spec fetches, bootstrap closures, SETUP pairs, nor a bin dir whose walk finds no `envy.lua` (lone `--manifest ci.lua`, 0.9.2+). Build recording a tool path → `PERL={{perl}}`. Phases never see COMMANDS.
- platforms: INSTALL gates = entry `platforms` + SETUP pair `PLATFORMS` only. Spec `PLATFORMS` + product `platforms` pick which platforms have the PRODUCTS (scripts ∩ `@envy platforms`), never stop install or a selected SETUP pair. Off them `envy product x`, `envy bin x`, `{{x}}`, `envy.product` refuse (0.10.0+): `'a@r1' does not provide product 'x' on this platform`. One provider per name PER PLATFORM. Entry ∩ spec ∩ product, OS covers its arches (0.7.1+): `{"darwin","linux"}` ∩ `{"darwin-arm64","linux-x86_64"}` = both. Disjoint = product nowhere, no error. Names checked in entries + COMMANDS (0.9.0+), specs, products, SETUP pairs (0.10.0+): `darwin|linux|windows[-x86_64|-arm64]`, else load error (`unknown platform 'macos'`).
- reproducibility: no lockfile. Pins = `@envy version` + `sha256sums`, per-source `sha256`, git `ref` full sha (`envy git-resolve <url> <ref>`, also pins submodules). Unhashed fetch re-downloads every run.
- **re-exec**: every manifest-aware command compares own version to `@envy version` FIRST, mismatch → replaces itself with that release. Invoked binary ≠ acting binary, `envy --version` ≠ project version: read the header. Lookup: project cache tree → user-wide tree (see cache) → download from mirror to temp, checked against `sha256sums` if pinned, runs once as `cache --self-deploy` into the cache, temp deleted, cache copy runs (0.9.0+, launchers too). ONE hop (`ENVY_REEXEC=1`), argv minus envy-choosing options (`init --envy-version`). Unpinned launcher = newest cached envy, else mirror `latest`. Skipped: no pin, match, self `0.0.0` (dev build), `ENVY_NO_REEXEC`. Hard error: resolved cache mode (`cache-local`/`cache-mode`/ `state-dir`/`envy cache --local` marker) + pin `< 0.2.0`. Never re-exec: `use`, `cache`, `version` (read header as text). `--trace=file:` spans the handoff (0.4.4+).
- **bin dir**: launcher per declared OS (`envy`, `envy.bat`), product script per scripted product per declared OS ∩ product platforms, + one per COMMANDS name. Fresh clone: `./bin/cmake` → `bin/envy` → pinned envy → install. POSIX (schema `10`) = `. "$ENVY_SCRIPT_DIR/envy" bin "cmake" -- "$@"`. Windows (0.9.0+) `cmake.exe` = 2 KB x64 shim → `envy.bat` → `envy bin`, found by bare name (CreateProcess, Ninja, cmd without `call`). `envy bin <name>` = COMMANDS entry else product: installs provider closure, runs tool in PROJECT ACTIVATION (bin dir on PATH, `ENVY_PROJECT_ROOT`, installed pkgs' ENV) whoever calls (CI, IDE, other project). Caller already in this activation keeps its env + missing closure ENV. Never stale, names no project path. stdout = tool's, cache hit silent. Schema bump → next install rewrites all. Bootstrap restamped on content change. Symlink to a product script from outside the bin dir = error `... is a link, which envy can't run`, linked bin dir ok.
- **ownership (0.9.0+)**: every product + command name = envy's path: file there replaced (warns), dir = error, foreign launcher refused. Hand-written `cmake.bat` kept, but `cmake.exe` wins → warning `give its work to COMMANDS["cmake"]`. Wrap/pre-step a tool = COMMANDS. Prune: whole `envy.lua` install only, query / `--manifest ci.lua` only add. Git ignoring a new shim → warning `add '!bin/*.exe' to .gitignore`.
- names (product keys with scripts, COMMANDS): no whitespace, quotes, `$ % \ ! { } / : < > | ? *`, Windows device names (`nul`, `com1.txt`), trailing `.`/`.exe`/`.bat`, leading `-` (0.10.0+), `envy`/`envy.lua`/`bash` any case, case-only clashes.
- install walk-back: ROOT manifest whose `@envy bin` walks up to a DIFFERENT `envy.lua` = error (`..` in bin, `.git` between, `--manifest` outside bin tree). Nothing found / not named `envy.lua` = warn. `root "false"` skips it (superproject restamps submodule bin byte-identically). Stamping from an unpinned version (dev build, `ENVY_NO_REEXEC`) warns.
- **manifest discovery**: walk up from anchor to a `.git` dir or `/`, first root manifest, else topmost `root "false"` one (launchers + hooks identical, 0.9.0+). `--manifest <path>` (no walk) > `--project <dir>` > CWD. `--subproject` = nearest to CWD even under `--project`, first `envy.lua`, ignores `@envy root`. `envy run` also anchors on `<interp> -- <script>` or a first arg naming an existing file, `--project` wins. Bootstrap + product scripts inject `--project <own dir>` before argv (typed one still wins), so `../B/bin/uv run x.py` acts on B.

## commands

0.9.0+. Root manifest `COMMANDS = { name = entry }`: bin-dir names that run a wrapper, a task, or a product after an install pass. Every product already is a command running itself. `bin/<name>` → `envy bin <name>`: the command if declared, else the product. Same `{{x}}` renderer + checks as products.

| `run` | runs |
|---|---|
| list `{ "{{python3}}", "tools/gen.py", "--" }` | one process (POSIX exec, Windows wait), caller's args appended |
| `function(args)` → list | prefix chosen per call, args appended, `args` = copy |
| string | `DEFAULT_SHELL` script, args = shell's own (`"$@"`, `$args`) |
| absent | product of the same name |

- bare list/function/string = `{ run = ... }`. Fields `run install env cwd platforms`, other = load error.
- `install`: absent = closure of products it names. `true` = whole `envy install` first. Query list = `envy install <q...>` first, off-host dropped quietly, 0 or 2+ matches = load error. Waits on install lock. Nested commands skip it while manifests + cache root unchanged (`ENVY_RUN_INSTALLED`).
- `env` values: `{{x}}` path products only, `ENVY_*` reserved. `cwd`: relative = project root, default caller's. `platforms`: off them exit 0 doing NOTHING (no product fallback).
- relative program → ROOT project dir, even for a subproject's entry (build from its `envy.PROJECT_ROOT`). Bare → PATH past its own bin entries.
- string: POSIX `bash -c script name args`. PowerShell from `<cache>/commands/<hash>.ps1`, stops at first failing statement, 5.1 mangles empty/quoted args to native tools → use a list. cmd REFUSED. Inline custom shell evals args → file shell.
- tool runs in project activation + ENV of what it names, its shell's DEPENDS, its pass.
- phases never see commands. A running name runs its PRODUCT below it (`ENVY_RUN_COMMANDS`): wrapper calling itself = real tool. Root only: subproject's inert until root takes (`COMMANDS = sub.COMMANDS`). Overrides product in bin dir only: `{{x}}`, `envy product x` stay the product. `envy product <command>` = error `run it with envy bin hi -- <args>`.
- whole `envy install` errors on a command failing every run (unprovided `{{x}}`, command product in `env` or under custom shell, string under cmd). Function results checked when run. Bin entry for every declared OS.

## cache

- content-addressed, safe to delete. Default user-wide shared, or a project-local tree. Root: `--cache-root`/`$ENVY_CACHE_ROOT` (absolute) > `.envy-cache-local`/`.envy-cache-shared` marker (`envy cache --local/--shared`, none written if the project defaults there) > `$ENVY_CACHE_MODE_OVERRIDE` > `@envy cache-mode` > `@envy cache-local` present > default (`~/Library/Caches/envy`, `$XDG_CACHE_HOME/envy`, `%LOCALAPPDATA%\envy`).
- `ENVY_CACHE_MODE_OVERRIDE=local|shared` (0.10.0+): one user's mode for every project. Beats the manifest, loses to a marker. Other value = error, empty = unset.
- read-only cache (0.10.0+): hits work for `install`, `vendor`, `bin`, commands. Miss = `'x@r1' is not in the cache, and the cache is read-only`.
- layout `envy/<ver>/{envy,envy.lua}`, `packages/`, `specs/`, `shell/`, `locks/` (`install.<hash16>.lock`: one install per manifest, 0.9.0+), `activate/` (0.6.0+, per-project marker), `commands/` (0.9.0+). Entry `identity/<platform>-<arch>-blake3-<hash>`. First-run stderr notice for LOCAL tree only. Never prompts. Project side: `.envy/state/` (ENV `pkg_state_dir`, gitignored), `envy state` lists, `envy state clean` deletes (0.9.0+).
- package hash (0.9.0+) folds in every dependency's hash (bundles aside): provider picked differently ANY depth below → new entry. + `DEFAULT_SHELL` (0.10.0+) for packages that can run a script (string/fn STAGE/BUILD/INSTALL, fn FETCH): non-default shell → own entries, shell change → rebuild. Platform default adds nothing.
- self-deploy (0.9.0+): only into the cache the command resolves (`version`/`hash`/`use`/`deactivate`: none). Launchers delete temp downloads.
- spec/bundle key = source (URL + sha256, git URL + ref, local path). In-project paths project-relative (0.8.0+) → clones/worktrees share spec entries.
- DISPLAY label (0.6.0+): `packages/envy.github~hidapi@r1/`, slug `[A-Za-z0-9._-]` ≤32 bytes. Not in hash/depot key, IS in path: DISPLAY edit → reinstall into new dir. Archive names carry it, depot lookup ignores it.
- local tree reads user-wide, never writes it: launchers/re-exec try `<project cache>/envy/<ver>/envy` then `<user-wide>/envy/<ver>/envy`, the second ONLY without `@envy sha256sums`. Never the reverse. Non-regular / empty / non-exec candidate skipped. Borrowed binary self-deploys into project tree. `envy cache --local/--shared` deploys into the mode being established. `envy cache --root` / `--user-wide-root` print the two roots.
- shell hooks: user-wide only (`--cache-root`/`$ENVY_CACHE_ROOT` else default). Written by self-deploy + `envy shell <sh>` (0.9.0+). Local-cache project writes NO hooks, `envy shell` says so. Force: delete `<user-wide>/shell/`, `envy shell <sh>` outside local-cache projects.
- env (0.9.0+): empty/relative `HOME`/`XDG_CACHE_HOME`/`LOCALAPPDATA` = unset, Windows no `USERPROFILE` guess. `ENVY_CACHE_ROOT` absolute, no `..`. Empty `ENVY_MIRROR` = unset. Refresh by content (`_ENVY_HOOK_STAMP=<ver>:<digest>`), never overwrites a hook a NEWER envy wrote. Refresh prints once: `Shell hooks updated (bash, zsh, fish) — restart your shell`.

## shells

- string verbs + strings returned from function verbs run under `DEFAULT_SHELL` (root manifest only). `{{name}}` expands first, custom shells: path products + escapes only (0.9.0+). Default bash (POSIX), PowerShell (Windows). Built-ins `ENVY_SHELL.BASH|SH|CMD|POWERSHELL`, wrong platform = error. No stdin/terminal unless `interactive = true` → `read`, prompts fail. Script failure kills its background children. `{ file = <path|argv>, ext = ".py" }` → `argv <tempfile>`. `{ inline = argv }` → `argv <script text>`. Per call: `envy.run(script, { shell = ... })`.
- envy-installed interpreter REQUIRES the `{ DEPENDS, SHELL }` form (bare function has no edges, `envy.product` fails): `DEFAULT_SHELL = { DEPENDS = { "envy.python@r1" }, SHELL = function() return { file = { envy.product("python3") }, ext = ".py" } end }`. DEPENDS = queries vs PACKAGES (strict matcher, see [dependencies](#dependencies)). SHELL must be a function, either half alone = error. Lazy: all cache hits, or nothing that can run a script → never installed. Hash = function source, its locals, DEPENDS pkgs. An `os.getenv` inside a fn with DEPENDS is not hashed → warning, read it outside. Bootstrap closures (DEPENDS, `source.dependencies`, PACKAGE_DEPOTS DEPENDS, manifest Lua) use the platform built-in.

## env

0.6.0+. Spec `ENV`: table (checked at spec load) or `function(pkg_dir, pkg_state_dir, opts)` → table|nil (0.8.0+, was `(pkg_path, root, opts)`). `pkg_dir` nil if USER_MANAGED. `pkg_state_dir` = `<root>/.envy/state/<ns.name>/`, no rev (bump keeps caches), not created by envy.

- values: `"s"` set, `false` unset, `{ prepend, append, sep }` wrap current (string|list, `sep` default `:`/`;`), `nil` untouched, `true` = error. Names `[A-Za-z_][A-Za-z0-9_]*`, `ENVY_*` reserved.
- applied in (1) activated shell, `<root>` = project root: hook, `eval "$(envy activate zsh)"`, `envy run --activate`. (2) product scripts / `envy bin` (0.8.0+), `<root>` = project root. ENV throwing in the tool's own closure = fatal, elsewhere warns. (3) DEPENDENTS' string verbs, `envy.run`, SETUP pairs, `<root>` = dependent's tmp dir (SETUP: scratch dir): deps the current phase waits on (`needed_by` ≤ phase) + their closure, nearer wins. NOT own verbs, plain `envy run`, Lua `os.getenv`.
- activation: undo prior (any project), then bin dir outermost on PATH + `ENVY_PROJECT_ROOT` + every INSTALLED pkg's ENV (deps too). Earlier in PACKAGES wins, pkg beats its deps. No fetch/install/lock wait: uninstalled pkg / uncached spec skipped SILENTLY (0.7.3+), exit 0. Real failures (unprovided product, Lua error, failing ENV) still warn.
- state in exported `ENVY_ACTIVATE_*` (`VARS`, `ORIG__<NAME>`, `ROOT`, `EXE`, `GEN`, `GENFILE`, `PKGS` (0.8.0+, which pkgs' ENV applied), `SCHEMA`, hook's `KEY`): nested shells inherit, no re-apply. `deactivate` reads only state, restores byte-exact + wholesale (in-project edits to touched vars lost).
- hermetic: verbs + `os.getenv` see PRE-activation env → activated-shell `install` = plain-shell build. `os.execute`/`io.popen` = error `os.execute is unavailable; use envy.run`, everywhere: `envy.run(cmd, { capture = true })`.
- ENV edit = spec content, rebuilds nothing: bump `@rN`.
- hook: enter → `<bin>/envy activate <sh>` (pinned envy, may download first time). Leave last → `$ENVY_ACTIVATE_EXE deactivate <sh>`. cd within project: no envy. `install` (always) + any cmd whose package did work (product script lazy install, SETUP, vendor; 0.7.3+; cache hit = no) touch `<cache>/activate/<digest>` → next prompt refreshes (builtin read). Pinned envy < 0.6.0 (read from header, launcher not run, 0.6.1+), no `bin/envy`, or launcher fails → PATH + `ENVY_PROJECT_ROOT` only. Stderr: `envy: entering proj — 4 variables set` | `refreshed` | `leaving proj — environment restored`.

## windows

Same manifest, specs, cache layout. Not a port.

- `bin\envy.bat` parses the header itself, walks up, honors `ENVY_CACHE_ROOT`/`ENVY_MIRROR`. Product scripts `bin\<tool>.exe` (0.9.0+): envy splits the raw command line by C runtime rules (cmd never parses args), exit code kept, Ctrl-C to tool. `.bat`/`.cmd` programs run via `cmd.exe`.
- newlines per TARGET: CRLF `envy.bat`, LF POSIX, `.exe` binary, POSIX 0755 (install restores lost +x). `core.autocrlf` → every install says "updated": `.gitattributes` `bin/** -text`.
- string verbs: PowerShell (no profile, policy bypassed), one scriptblock (0.9.0+). POSIX gets `bash -e`. Windows `check=true` (default) stops at first failing statement, `check=false` keeps going where POSIX stops. `ENVY_SHELL.CMD` (0.10.0+): batch file, stops at first failing line, `%%i` in loops, `!x!` needs `setlocal enabledelayedexpansion`, `tool || exit /b` = 0 → write `|| exit /b 1`.
- symlinks (0.9.0+): archive + git links stay links. No Developer Mode / not elevated, or FAT/exFAT/share volume → package fails naming link + fix. UTF-8 process code page: non-ASCII paths fine.
- paths native (`envy.path.join`, `envy.abspath`, `envy product` → backslashes). Build filesystem paths with `envy.path.join`. Declarative package-relative strings always `/`: `PRODUCTS` values, `STAGE.only`, `VENDOR`, `vendor`.
- `envy run <name>` finds `bin\<name>.exe` (spawn + wait, forwards exit). PATH sep `;`. Long paths handled.
- AV (0.7.4+): STAGE/INSTALL wait for fetched files to be released, row `awaiting release 3s from MsMpEng.exe (pid 4321)`. Fails past `ENVY_FETCH_RELEASE_BUDGET_MS` (120000) naming holder. Own unclosed `io.open` = immediate error.
- hook PowerShell only: `. "${env:USERPROFILE}/AppData/Local/envy/shell/hook.ps1"` in `$PROFILE`. cmd.exe: no hook, use product scripts / `envy run`, or `bin\envy activate cmd` (0.8.0+, edits session in place, no refresh). `activate`/`deactivate` = `powershell` (`| Out-String | Invoke-Expression`) or `cmd`. ENV names case-insensitive.
- PowerShell `>` = UTF-16: redirect `export`/`hash`/`product --json` via `| Out-File -Encoding ascii|utf8`.
- host mutation: `winget`/`choco` in a USER_MANAGED SETUP pair. Elevation needs `interactive = true`.

## verb forms

| Verb | string | table | function | omitted |
|---|---|---|---|---|
| `FETCH(tmp_dir, opts)` | one URL, unverified | `{source, sha256?, ref?, submodules?, dest?, post_data?}` or array, other key = error (0.5.0+). `sha256` on git, `ref` off git, empty `sha256` = error (0.10.0+) | imperative, or return any declarative form | error unless `USER_MANAGED` |
| `STAGE(fetch_dir, stage_dir, tmp_dir, opts)` | shell, cwd = `work/stage/`, downloads in `../../fetch` (0.10.0+) | `{strip=N, only={globs}, archives={globs}}` | may return string → shell | extract archives, copy the rest |
| `BUILD(install_dir, stage_dir, fetch_dir, tmp_dir, opts)` | shell, cwd = stage | no | may return string → shell | no-op |
| `INSTALL(install_dir, stage_dir, fetch_dir, tmp_dir, opts)` | shell, `pkg/` left empty → stage promoted (0.8.0+) | no | may return string → shell | promote stage. Populated `pkg/` kept only if BUILD wrote it. Nothing staged or built = error `no payload: ...` (0.10.0+), `INSTALL = function() end` = empty on purpose |
| `SETUP.<name>.CHECK(pkg_dir, opts)` | shell, exit 0 = satisfied | no | bool, or string → shell | pair needs CHECK + INSTALL |
| `SETUP.<name>.INSTALL(pkg_dir, opts)` | shell | no | may return string → shell | n/a |

Every shell string above expands `{{name}}` (0.9.0+, see [model](#model)).

- other spec globals: `DEPENDENCIES`, `PLATFORMS` (`darwin|linux|windows[-arch]`, which platforms have the products, see [model](#model)), `USER_MANAGED` (host-mutating: SETUP pairs only, no FETCH/STAGE/BUILD/INSTALL), `EXPORTABLE` (false → depot exports fetched bytes, not install output), `VENDOR` (selectors: what of `pkg/` a vendoring manifest copies), `DISPLAY` (0.4.2+), `ENV` (0.6.0+, see [env](#env)), `BUNDLES`.
- any OTHER ALL-CAPS spec global = error (0.8.0+): `spec 'x@r0' defines unknown globals 'EVN', 'HASHES'; make helpers local`. `local HASHES` ok.
- every STAGE form writes `work/stage/` (0.10.0+), then promote = rename to `pkg/`. String STAGE must unpack `../../fetch/<file>` itself. Archives unpack in name order, later wins. `strip` with no archive, `only` beside a git source = error.
- unknown field in FETCH / PRODUCTS / OPTIONS entry = error listing allowed (0.10.0+).
- SETUP = host work that is NOT part of the package hash. Runs only if selected (`setup = {"pair"}` on the entry). Pair row = `[identity]` + DISPLAY, gone on success (0.4.10+). Fail: `SETUP.<name>.INSTALL shell script failed for <id>`. CHECK re-run after INSTALL (0.10.0+), still no = warning `still not satisfied after INSTALL; every install will run it again`. Bootstrap package (`source.dependencies`, `PACKAGE_DEPOTS`/`DEFAULT_SHELL` DEPENDS, transitive): selection from manifest PACKAGES only, spec selection = error `'<id>' cannot take a SETUP selection from spec ...` (0.4.13+).
- **PRODUCTS runs BEFORE OPTIONS**, gets the entry's options raw: unvalidated, no defaults, `{}` if none. Every key may be nil. `opts.target:lower()` → `attempt to index a nil value (field 'target')`, and `required` does NOT save you (OPTIONS has not run). Guard every read. `DISPLAY` runs AFTER OPTIONS, gets the checked table.
- fetched file = archive by EXTENSION (`.tar.*`, `.zip`, `.7z`, bare `.gz`...), else copied whole, so `.whl`/`.jar`/`.nupkg` stay zipped. `archives` (0.4.9+, table STAGE + `envy.extract_all`): filename globs unpack anyway, `!` keeps whole, unmatched include = error.
- bare `.gz|.bz2|.xz|.zst|.lzma` (not `.tar.*`) → ONE file, suffix dropped, never read as an archive even if it holds a tar (0.7.1+): `tool.gz` → `tool`, extract again to unpack. Other formats detected by content.
- `only` over several fetched files = union: each include must match in ONE of them. Loose (copied-whole) files match by filename, dropped unless selected.
- extract/import progress `3/12 files 1.00KB/4.00KB` when archive states totals (plain tar, zip, `envy export` `.tar.zst`), else `3 files`, bar on archive bytes read (0.7.1+). Exported `.tar.zst` ends in 32-byte zstd skippable trailer (0.7.1+), any zstd/tar reads it.

## git

- SSH (0.10.0+): `ssh://`, `git@host:path` (always git, `.git` optional) run the HOST's `ssh`: `~/.ssh/config`, agent, jump hosts apply. Order `GIT_SSH_COMMAND` > `core.sshCommand` > `GIT_SSH` > `ssh` on PATH > Windows OpenSSH / Git for Windows. Never prompts: load key in agent, accept host key once by hand (CI: `known_hosts`). Refused auth = no retry. Other transports need no host tool.
- line endings = commit + its `.gitattributes`, host git config (`core.autocrlf`) ignored (0.10.0+).
- `ref` REQUIRED on every git source: full sha (the pin) or advertised branch/tag name (moves). Short sha, `HEAD~1` = error `ref not found: ...; a git ref must be a full commit sha or an advertised branch or tag` (0.5.0+).
- fetches the pinned commit only. Depth 1 if a branch/tag points at it (any server) or server takes fetch-by-id (GitHub, GitLab, googlesource), else full history. Local path = full. Only a tag naming the commit comes along: `git describe --tags` works on tagged releases only.
- checkout lands in STAGE dir as URL basename (`grpc.git`), `dest` renames. Default STAGE/INSTALL keep it whole, `.git` incl.
- **submodules (0.5.0+)**: `submodules = true | { selectors }` on git FETCH tables, `envy.fetch` tables, manifest PACKAGES / DEPENDENCIES / `source.dependencies` / BUNDLES entries. Recursive, each at the commit its parent records. No extra pin. `FETCH = { source = "https://github.com/grpc/grpc.git", ref = "<full sha>", submodules = { "!third_party/bloaty" } }`.
- selectors = paths from parent root, envy selector language. `"!a/b"` skips it + everything nested. Include takes it + everything nested, unlisted skipped. Nested include (`a/b/c/d`) also fetches each submodule on its path. Unmatched include = error. `{}` = error (write `true`), `false` = absent. Non-git source + `submodules` = error.
- result = `git clone --recurse-submodules` layout (`.git/modules/<name>`, urls in `.git/config`), `git submodule status` clean. Relative urls vs parent's. `update = none` skipped. `.gitmodules` `branch`/`shallow` ignored. No url in `.gitmodules` = error. Local-path url under a served parent = refused.
- predicate (0.5.1+): `submodules = function(sm)` on FETCH / `envy.fetch` only (manifest/DEPENDENCIES/BUNDLES = error). `sm.name/.path/.url/.sha` → boolean (else error). `false` prunes subtree, `true` → asked about its children, `update = none` never asked. Serialized, FETCH's `envy.*` context.
- cache: on a manifest / DEPENDENCIES / BUNDLES entry = part of the spec cache key. In FETCH = spec content, NOT package key: edit → `cache hit`, old tree. Bump `@rN`.
- ≤8 repos at once, each retries alone. Row `[id] 17/18 submodules 107.54MB grpc.git: 94.4%` + indented row per in-flight submodule, total grows (bar can dip). Trace `git_fetch` per repo: `path` (`""` = parent), `strategy` `tip|oid|full|local`, `depth` (0 = full).
- timeouts (0.5.0+, all platforms): 30s connect, 60s no data (`ENVY_GIT_TIMEOUT_MS`), retried as `timeout`.
- `envy fetch <url> <dir> --ref X --submodules` / `--submodule-filter '!x'` (repeatable, implies `--submodules`) = same tree the spec gets.

## output

- **exit 0 = success, every command.** `envy run` forwards its child's code. Only reliable signal.
- human output → stderr. stdout = machine-readable only, empty unless the command answers: `product` (path, `--json`), `bin` (the tool's), `package` (dir), `hash` (`<sha256>  <name>`), `export`/`merge-depot` (index lines), `git-resolve` (sha), `import` (dir), `cache` (usage), `activate`/`deactivate` (shell code).
- row = `[identity]` + spec `DISPLAY` + status, columns padded.
- `DISPLAY` (0.4.2+): string or `function(options)` → string|nil, after OPTIONS. Adds to identity, reaches the outcome line. Labels cache dir (0.6.0+, see [cache](#cache)). One printable line: any byte `< 0x20` or `0x7f` = error. No spec sets one = no column.
- **no work = no row (0.4.2+).** Rows only for timed outcomes (`installed`, bundles too 0.4.11+, `imported from depot`), a SETUP pair that ran, a vendor copy that wrote. `cache hit`, `setup complete`, `local bundle` silent. Warm `install` writes NOTHING to the terminal (0.4.3+). `deploy:` summary only when a product script changed. **Silence ≠ failure: check exit code.**
- off a TTY every package reports, cache hits too: piped run lists MORE than terminal. `product`/`package`/product scripts: cache hit silent even piped (0.8.0+). `--verbose` narrates all.
- failure: error prints at once, independent packages keep going, dependents `[x] skipped: y failed`, LAST line = summary `error: failed: local.a@r1 (BUILD); skipped: local.d@r1` (0.10.0+). Search up for the id. Script error = exit code, command, stdout/stderr (first 50 + last 200 lines).
- short/empty CI log: stderr not captured (`2>&1`), global `-q`, Windows `>` UTF-16, `platforms` filter. Not the silence rule.
- vendored package's row = `vendored N files to <dir>`, replaces `cache hit` and `installed (2.5s)` alike (0.4.5+). `pkg_outcome` trace keeps the payload verdict. Under `envy vendor` the command reports, not the row.
- vendor destinations shown project-relative with `/`. Absolute only in filesystem-failure errors and "resolves outside the project".

## vendoring

0.4.0+. Copy cached `pkg/` into the project tree for build systems that need in-tree inputs (GN, Bazel `//` labels). Make/CMake: use `envy product`'s absolute path, skip this. Copy, not move/link. Cache stays authoritative.

- manifest asks (`vendor` on a PACKAGES entry, bundle shape 0.4.6+), spec narrows (`VENDOR = { selectors }`, absent/empty = all, bad glob fails at spec_fetch). A spec never requests it. DEPENDENCIES / `source.dependencies` entry with `vendor` = unknown-key error.
- forms: `true` (derived leaf under `VENDOR_ROOT`) | `false`/absent | `"dir"` (project-relative, no VENDOR_ROOT needed) | `{ path, auto_sync }` | `{}` = true. `VENDOR_ROOT` needed ONLY for `true`.
- derived names escalate per colliding group: `name` → `ns.name` → `ns.name@rev` → `ns.name@rev-<options hash>`. Explicit path never escalates.
- path: relative, no leading sep / drive / `.` / `..` / `~` / `$` / `%`. Anchored on ROOT manifest dir, NOT the file that wrote it (unlike `source` in a subproject): a subproject's `vendor` path differs standalone vs loaded. Gate on `envy.IS_SUBPROJECT` or vendor from root.
- whole plan checked before any write: duplicate or nested destinations = error naming both. Platform-excluded entries dropped first. Destination resolved through symlinks, outside project = refused.
- per-package phase of `install`, so `install` writes the work tree when the manifest vendors.
- drift: no project-side state. BLAKE3 tree digest of destination vs same digest of the package's selected files. ANY mismatch (edit, stray/deleted file, empty dir, symlink target, exec bit, package moved) → new copy built beside, swapped in. mtime ignored. Committed vendored tree adopted as-is on a fresh machine.
- `auto_sync = false`: mismatch → warning naming `envy vendor --force`, dir left. Absent destination still copied.
- destination that IS a symlink: link replaced by a real dir. Destination that would erase bin dir, `.git`, `envy.lua` = error (0.10.0+).
- never prunes: moved destination leaves old dir, removed `vendor` leaves dir.
- refusals: `USER_MANAGED` (no payload), `vendor = ""`, bad type, unknown key in table, non-boolean `auto_sync`.
- `VENDOR_ROOT` root-only (see [superprojects](#superprojects)).
- selector language shared by `STAGE.only`, `envy.extract` `only`, `envy extract --only`, `VENDOR`, `envy hash --tree --only`: `/`-separated, case-sensitive, `*`/`?` within a component, `**` spans, `[a-z]`/`[!a-z]`. Leading `!` excludes, beats inclusion. Empty include list = all. Inclusion matching nothing = error, exclusion matching nothing = fine.
- `envy hash --tree <dir>` = the digest vendoring compares (path, kind, exec bit, contents, empty dirs. Not mtimes. Symlinks by stored target. Exec bit 0 on Windows).

## dependencies

- kinds: strong `{spec, source}` | weak (query + `weak = {fallback}`, used only if nothing else provides) | reference-only (query, satisfied elsewhere) | product `{product = "ninja"}`.
- `needed_by` = phase of the DEPENDENT that blocks: `check|import|fetch|stage|build|install`, default `build`.
- entry shapes closed. Unknown key = error listing allowed, prefixed `<manifest>: PACKAGES[2]:` / `spec 'x@r1': DEPENDENCIES[2]:`.
  - manifest PACKAGES: `spec|source|bundle|sha256|ref|submodules|options|platforms|setup|needed_by|product|vendor`. Always a table. No `weak`, no `source = { fetch = ... }`.
  - bundle entry: `spec|bundle|options|platforms|setup|needed_by|product|vendor`.
  - spec DEPENDENCIES: PACKAGES set minus `platforms`/`vendor`, plus `weak`. Gate platforms with `if envy.PLATFORM`.
  - `source.dependencies`: also minus `needed_by` (always spec_fetch). Strong only, whole closure.
  - `weak = {...}` fallback: complete strong decl, no `bundle|setup|weak|needed_by`. Except sibling form (0.9.2+): `{ spec, bundle = true, options? }`.
  - `bundle = true` (0.9.2+): in a spec LOADED FROM A BUNDLE = that bundle, same ref, no restated source. Strong entry or weak fallback. `{ product = "node", weak = { spec = "acme.node@r0", bundle = true, options = {...} } }`. Unbundled spec = error `'bundle = true' requires a spec loaded from a bundle`.
- `envy.product` (0.9.0+): own `PRODUCTS` (before INSTALL = where INSTALL puts it) or ANY provider in the closure behind an edge whose `needed_by` the phase reached (earliest edge's grant). `envy.package` / `envy.loadenv_spec`: DIRECT deps only, transitive = error naming it. Declare it too (same package, built once). Fuzzy match, earliest `needed_by` wins, ties by identity.
- one identity, one option set, per dependency list: same identity + different `options` = error. NOT top-level PACKAGES: N option sets there = N packages (DISPLAY's use case).
- cycle = error naming path (`Dependency cycle detected: a -> b -> c -> a`).
- **fetch dependencies**: installed before the dependent's spec is fetched (Artifactory / auth CLI). `source = { dependencies = {{spec, source}}, fetch = function(tmp_dir, opts) ... end }`. fetch fn commits `spec.lua` (+ helper files) via `envy.commit_fetch`. `envy.product`/`envy.package` work inside. Spec-declared fetch runs as the CHILD: entry's own options + own `source.dependencies`, one spec cache entry per option set. `source` table without `fetch`/`dependencies` = error.
- bundles: one container, many specs. `BUNDLES = { alias = { identity, source, ref, submodules? } }`, entry `bundle = "alias"` instead of `source`. Alias resolves against the DECLARING file's `BUNDLES` (a spec's own, a subproject's own then root's). Lua under `lib/`: see [lua modules](#lua-modules).
- same identity declared with different sources = error naming both files.
- depot (OPTIONAL): `PACKAGE_DEPOTS = { "s3://bucket/packages.txt" }`, index of prebuilt `.tar.zst`. Hit skips fetch + build. Bypass `--ignore-depot` / `ENVY_IGNORE_DEPOT=1`. Unreachable index = warning, builds from source. Import whole or nothing (0.9.0+): sha mismatch / corrupt / truncated → source build, trace `depot_check` `sha_mismatch` | `import_failed`. Publish: `envy export` → `envy merge-depot` → upload. Depot's own DEPENDS closure exempt from the index.
- queries: fuzzy `name` | `ns.name` | `name@rev` | canonical key, dotted rev ok (`gcc@13.2.0`). Every query must match exactly ONE package (CLI 0.10.0+, was first in manifest order): 2+ = `query 'p' is ambiguous: ...` listing keys. DEPENDENCIES reference may add `options` to pick a variant.
- failure: each package's own error, dedup + sorted. Hang → `Deadlock: no task is running while N wait(s) are blocked:` + each wait.

## lua modules

| call | scope | resolves against |
| --- | --- | --- |
| `require(mod)` | spec INSIDE a bundle | bundle root, on `package.path` |
| `envy.loadenv(mod)` | anywhere, incl. `envy lua` | CALLING FILE's dir |
| `envy.loadenv_spec(id, mod)` | spec PHASE functions only | declared dependency's root (bundle root if from one) |
| `envy.loadenv_bundle(alias, mod)` | manifest GLOBAL SCOPE only (0.4.6+) | calling file's `BUNDLES` alias |

- `envy.*` loaders: fresh sandbox, ALWAYS re-execute. `require` caches.
- **returns (0.4.6+)**: module's returned table, else globals it assigned (if it returned nothing), else error naming module. `local M = {} ... return M` works.
- **reads (0.4.8+)**: sandbox falls through to the LOADING file's globals: root manifest, subproject (its `VENDOR_ROOT`, `envy`), spec, outer module. Writes stay in the sandbox.
- `mod` for `loadenv_spec`/`loadenv_bundle`: dot syntax, no separators, no `..`, no leading/trailing `.`, re-checked under load root. `loadenv` allows a separator, cannot escape caller's dir (0.4.6+).
- `loadenv_bundle`: fetches the bundle DURING manifest global scope, so entries go straight into PACKAGES. `BUNDLES` must be assigned ABOVE the call. Fragment: own `BUNDLES` then root's. Local dir bundle read in place (any namespace 0.8.0+, was `local.` only), archive/remote cached once. Row: bar → `installed (Xs)` (0.4.11+), hit silent. Refused: outside manifest scope, unknown alias (names alias + file), custom-fetch bundle. Trace `lua_ctx_loadenv_bundle`.
- returned entries parse like literal ones: `bundle` = CONSUMER's alias (any, even another bundle), `vendor` ok.
- **`ENVY_BUNDLE`** (0.4.7+): `{ identity, alias, root }` in a module that `loadenv_bundle`/`loadenv_spec` loaded out of a bundle. `alias` = caller's name for it, `nil` under `loadenv_spec`. Whole global `nil` elsewhere: manifest, spec, `envy.loadenv` target (incl. a sibling a bundled module loads, never inherited), `require`d module. Not a module global: not handed back, not leaked into `options`.
- bare globals envy installs: `ENVY_SHELL`, `ENVY_BUNDLE`.

Builder pattern, a bundle shipping the helper that writes its consumers' entries:

```lua
-- lib/github.lua, in the bundle
local M = {}
function M.repo(name, repo, ref)
  return { spec = "acme.github@r0", bundle = ENVY_BUNDLE.alias,
           vendor = (VENDOR_ROOT or "vendor") .. "/" .. name,  -- consumer's VENDOR_ROOT
           options = { repo = repo, ref = ref } }
end
return M

-- consumer envy.lua (BUNDLES above)
VENDOR_ROOT = "third_party"
local gh = envy.loadenv_bundle("tools", "lib.github")
PACKAGES = { gh.repo("libb64", "libb64/libb64", "<sha>") }   -- → third_party/libb64
```

Spell the leaf: N entries of one identity with `vendor = true` escalate to options-hash names.

## superprojects

- subproject manifest: `@envy root "false"`. Superproject: `local sub = envy.subproject("libs/common")` + `PACKAGES = envy.extend(sub.PACKAGES, {...})`. Commands walk up to root, `--subproject` stops at nearest (it becomes the run's root).
- `envy.subproject(dir)` (0.7.0+): MANIFEST SCOPE ONLY (not specs, not `envy lua`). `dir` relative to caller, holds `envy.lua`. File path = error. Sandbox, returns its globals. Nesting + diamond ok, cycle = error naming chain.
- `sub.PROJECT_ROOT` = subproject dir, not in `pairs(sub)`. Subproject assigning global `PROJECT_ROOT` = error. Hosted-but-undeclared spec: `source = sub.PROJECT_ROOT .. "/envy/x.lua"`.
- subproject entry stays tied to its file: relative `source` → subproject dir, `bundle` → its `BUNDLES` then root's (no re-export). Provenance (conflict messages) and custom-fetch cache key = subproject file.
- inside subproject manifest: `envy.PROJECT_ROOT` = its dir, `envy.IS_SUBPROJECT` = `true`. Lua it defines keeps both (fn the root calls, modules, `source.fetch`, depot FETCH). Own `envy` table, writes stay inside. Specs, phases, SETUP, SETUP cwd = run root.
- helper fn returning an entry: entry belongs to the CALLER (relative paths, aliases resolve there) → build `source` from `envy.PROJECT_ROOT`.
- only `PACKAGES`/`BUNDLES` tagged, splice others by hand. Root-only `DEFAULT_SHELL`/`VENDOR_ROOT` set in a subproject: root must assign SAME value, else error. `VENDOR_ROOT = sub.VENDOR_ROOT`.
- subproject `PACKAGE_DEPOTS`: ignored until root assigns it. No fetch, no DEPENDS build, no error. Merge: `envy.extend({...}, a.PACKAGE_DEPOTS, b.PACKAGE_DEPOTS)`, nil arg = error. Using a depot = trusting its artifacts.
- `if not envy.IS_SUBPROJECT then` = standalone gate (taken under `--subproject` too).
- subproject `COMMANDS` (0.9.0+): inert until root takes all, some or none. Relative program anchors at ROOT project: build paths from the subproject's `envy.PROJECT_ROOT`.
- subproject header INERT (`bin`, `platforms`, `cache-*`, `state-dir`, `mirror`, `sha256sums`, `root`). Only `@envy version` checked, and only if root pins: newer than root = error, older = warn. Trace `subproject_loaded{path, parent}`.

## CLI

Global flags BEFORE subcommand: `--verbose -q --trace[=sinks] --cache-root --project` (`envy install --verbose` = parse error). `--project` honored by `install bin vendor product package run activate export import use cache shell state`. `[q]` = package queries, omitted = whole manifest.

- `install [q] [--manifest=... | --subproject] [--sync-only] [--ignore-depot]`: THE everyday command. Re-exec → install lock → stamp bin dir (0.9.0+, under `@envy deploy` before 0.9.2) → install host packages (+ vendor). Whole `envy.lua` run also prunes, reports `Unused package state: acme.old (...)`, checks COMMANDS. `q` = those + closures, scripts only added. `deploy: N product script(s) (...)` only on change.
- `install --sync-only` (0.9.0+, no `q`): stamp only (launchers, `.luarc.json`, product scripts). After `envy use` / `@envy platforms` edit. CI freshness: `./bin/envy install --sync-only && git diff --exit-code bin/`.
- `package`, `product <name>`, `bin`, `export`, `vendor`, `import` first create MISSING product scripts (0.9.0+), never update/delete.
- `bin [--product | --command] [--manifest=...] <name> [-- args]` (0.9.0+): what every bin entry execs, see [commands](#commands). `--product`/`--command` = that kind only. In a phase: runs what `{{name}}` would. POSIX exec, Windows wait.
- `state` (0.9.0+): `.envy/state` entries by size, `(unused)` flagged. `state clean [q]`: q = package, product, or entry name (orphans), deletes read-only trees (Go module cache). Bare = all, header only (works when manifest won't load).
- `vendor <q>... | --all [--force] [--dry-run] [--threads N] [--manifest=...]` (0.4.0+): vendor step alone. Re-execs. No `--subproject`/`--ignore-depot`. Selection REQUIRED + exclusive (bare = error, q + `--all` = error). Plan checked over whole manifest, then filtered, vendored deps of a target NOT included. Runs targets to completion (fetch/build), `--dry-run` too. Named package without `vendor` = error (`'x' is not vendored`), `--all` skips them, manifest vendoring nothing = error. `--force` = treat all as `auto_sync = true` (up-to-date still no-op). `--dry-run` = no destination writes (cache still written), `would (re-)vendor`. `--threads 0` = default, negative = error. Report per target, stderr: `vendored N files to <dir>` | `re-vendored N files to <dir>: contents were dirty` | `up to date: <dir>` | `kept <dir>: contents differ from the package`.
- `init <project-dir> <bin-dir> --platform posix|windows|all [--envy-version X.Y.Z] [--mirror URL] [--pin-sums] [--root=bool]`: `--platform` REQUIRED (0.9.0+), stamped as `@envy platforms`. `--deploy` gone (0.9.2+). One-shot: existing `envy.lua` = error `restamp with 'envy install --sync-only', retarget with 'envy use'`. Manifest + bootstrap + `.luarc.json` (only if absent, else prints entries to add), appends `.envy/`, `.envy-cache-*` to `.gitignore` if `.git` exists (skips equivalents). `--envy-version` re-execs into that release (pin, stamp, types all from it), downloads from `--mirror`. Dev build / `ENVY_NO_REEXEC` warns, stamps itself. Relative `<bin-dir>` resolves against `<project-dir>`, NOT cwd. Escaping bin dir under root manifest warns. No relative path possible (two Windows drives) = error.
- `product [name] [--json]`: query only. Path. Name installs its provider, this host's packages only (0.9.0+). No name lists every platform's products (never COMMANDS). `--json` = all products, NO install. COMMANDS-only name = error pointing at `envy bin`. Run a product: `envy bin`.
- `package <identity>`: install, print pkg dir.
- `run [--activate] [--] <cmd...>`: exec with bin dir on PATH + `ENVY_PROJECT_ROOT`. `--activate` (0.6.0+, right after `run`) = activated env, env already in this project's current activation passes through (0.8.0+). `--` (0.9.2+): ONLY right after the program = sentinel, `<interp> -- <script>` anchors on script, `--` dropped (shebang `#!/usr/bin/env -S envy run python3 --`, no interp flags before `--`). Leading `--` ends envy's options, rest verbatim. Any later `--` = program's (`envy run cargo test -- --nocapture`). Before 0.9.2 ANY `--` was the sentinel.
- `activate <bash|zsh|fish|powershell|cmd>` / `deactivate <sh>` (0.6.0+, `cmd` 0.8.0+ Windows only): shell code on stdout (TTY → hint). See [env](#env).
- `shell <bash|zsh|fish|powershell>`: hook source line, writes hook files unless local-cache project (0.9.0+).
- `use <version>`: retarget the pin, then `install --sync-only` restamps as the new envy.
- `git-resolve <url> <ref>`: full sha.
- `hash <paths>`: sha256 lines (depot). `hash --tree <dirs>`: BLAKE3 tree digest per dir, `--only`, `--threads` (0 = perf cores), `--json` (`duration_ms` = hash time), `--stats` (stderr, in object under `--json`, `-q` suppresses). `--tree` excludes `--prefix`. Tree flags without `--tree` = error. Args must be dirs.
- `export`, `import`, `merge-depot`: depot publish/consume. Archive sha256 depends on package files only (0.10.0+), re-export after upgrading = new shas once, so skip `merge-depot --strict` that run. Non-EXPORTABLE git FETCH = export error. `import <archive>|--dir D [--checksums F]`: mismatch or unlisted = error, nothing imported (0.10.0+). `.txt` index line mismatch = warning + build.
- no manifest needed: `fetch <src> <dst>` (git flags: see [git](#git), git `dst` must be new or empty), `extract <archive> [dst] [--only PATH|GLOB|!GLOB]...`, `hash`, `git-resolve`, `lua <script>`. Built in: S3 client (`s3://`, ambient creds, no AWS CLI), libgit2 (no `git`, SSH needs host `ssh`), libarchive (tar/gz/xz/bz2/zst/zip/7z/rar/iso).
- `cache [--root | --user-wide-root | --local | --shared | --self-deploy]`: location + usage, one flag max. `--self-deploy` (0.9.0+) = launcher's install pass for a fresh download. `version`. `mirror-envy` (`s3://` creds checked before download).
- fetch retry: `connect`, `transfer`, `timeout`, 5xx, 429 retry. Git per repository (0.5.0+). Other 4xx, bad URL, local error = fatal. Budget (0.4.6+): `ENVY_FETCH_BUDGET_MS` default 90000 from FIRST failure, never-handshake capped 5s. `ENVY_FETCH_ATTEMPTS` = ceiling, default 10. Backoff 1x/2x/4x `ENVY_FETCH_RETRY_BASE_MS` (1000) ±50%, max 30s. `Retry-After` = jittered floor, longer than remaining budget → give up. `s3://` retries 500/503 itself (`AWS_MAX_ATTEMPTS`, 6), budget covers 429/502/504 (0.8.0+). Row `retry 2 in 6s (http_status) tool.tar.gz`. Non-status error names what arrived (`... after 0 of 54881 bytes (HTTP 200, text/html)`) = HTML interstitial, not network.
- editor: `init` writes `.luarc.json` if absent (3 platform cache paths, LuaCATS types on `workspace.library`). Stamping `install`/`install --sync-only` rewrite stale `envy/<semver>` entries, keep the rest. Delete to opt out. `BUNDLES` not in `diagnostics.globals`, `ENVY_BUNDLE` is (0.4.7+).
- `--trace[=sinks]`: one structured event per decision. Schemas in the Logging & Tracing reference, not here. `pkg_outcome` = PAYLOAD verdict (`cache_hit`, `installed`, `imported`, ...) whatever the row said.
- env read: `ENVY_CACHE_ROOT`, `ENVY_CACHE_MODE_OVERRIDE` (0.10.0+), `ENVY_MIRROR`, `ENVY_IGNORE_DEPOT`, `ENVY_NO_REEXEC`, `ENVY_FETCH_BUDGET_MS`, `ENVY_FETCH_ATTEMPTS`, `ENVY_FETCH_RETRY_BASE_MS`, `ENVY_GIT_TIMEOUT_MS`, `ENVY_FETCH_RELEASE_BUDGET_MS` (Windows, 0.7.4+), `GIT_SSH_COMMAND`, `GIT_SSH`, `https_proxy`/`http_proxy`/`no_proxy` (downloads, git, S3, but Windows downloads use the system proxy). Hook `ENVY_SHELL_HOOK_DISABLE`, `ENVY_SHELL_NO_ENTER_EXIT_ANNOUNCE` (also `activate`/`deactivate`), `ENVY_SHELL_NO_ICON`. Written: `ENVY_PROJECT_ROOT`, `PATH` (by `envy run`, `activate`, every product script), ENV + `ENVY_ACTIVATE_*` (by `activate`, `run --activate`, every product script 0.8.0+). envy-internal, never set (0.9.0+): `ENVY_PHASE`, `ENVY_RUN_INSTALLED`, `ENVY_RUN_COMMANDS`, `ENVY_RUN_SHELL`, `ENVY_RUNS_ABOVE`, `ENVY_INSTALLING`, `ENVY_SHIM*`, `ENVY_COMMAND_ARGS<n>`.
- S3 creds: env → profile (incl `credential_process`) → web identity → SSO → unsigned. NO EC2 IMDS / ECS. Region `AWS_DEFAULT_REGION` > `AWS_REGION` > profile > `us-east-1`. `AWS_ENDPOINT_URL_S3`/`AWS_ENDPOINT_URL`, `HTTPS_PROXY` honored. Expired SSO → hint `Run 'aws sso login'`.

## lua API

`envy.run(script|{lines}, {quiet, check, capture, interactive, env, cwd, shell})`, `envy.fetch(src, {dest})`, `envy.commit_fetch`, `envy.verify_hash`, `envy.extract`, `envy.extract_all(src, dst, {strip, only, archives})`, `envy.copy/move/remove/exists/is_file/is_dir`, `envy.path.*`, `envy.abspath`, `envy.product(name)`, `envy.package(identity)`, `envy.options(schema)`, `envy.subproject`, `envy.extend`, loaders (see [lua modules](#lua-modules)), constants (see top). Log: `envy.debug/info/warn/error` + `print` → stderr, `envy.stdout` → stdout (a contract, keep it clean).

- file-op relative paths = phase's `envy.run` cwd: FETCH `tmp_dir`, STAGE/BUILD/INSTALL `stage_dir`. 0.10.0+: nil/empty path = error (write `"."`), `copy` merges into an existing dir + keeps symlinks, `move` puts a file inside an existing dir.
- `envy.fetch` results: use the RETURNED names, clashes (case-insensitive) saved as `name-2.ext`. `commit_fetch` takes `sub/a.txt`.
- 0.8.0+: `envy.write(path, content, {executable})` atomic, untranslated, makes parents. `envy.mkdir(path)` + parents.
- 0.8.0+: `envy.json.*` / `envy.toml.*`: `decode/read/encode/write/array`. null → nil, ints stay ints, TOML datetimes → RFC 3339 strings. Encode deterministic (sorted keys). Empty untagged table = object, `array()` for `[]`. `json.encode(v, {indent = 2})`.
- 0.9.0+: `envy.path.trim(p)` drops trailing separators, keeps a root (`/`, `C:\`). One-arg `envy.path.join(p)` trims too. envy's dirs end in a separator, env values usually want it gone.
- 0.9.0+: run a product from Lua = `{{name}}` in the `envy.run` script: `envy.run("{{yarn}} install --frozen-lockfile")`.
