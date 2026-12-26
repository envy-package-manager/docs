---
sidebar_position: 7
title: Troubleshooting
---

# Troubleshooting

Symptoms, causes, and the command that tells you which is which.

Two commands answer most questions. `--verbose` narrates the decisions, and
`--trace=file:t.jsonl` records them. See
[Logging & Tracing](./observability.md).

## Bootstrap

**`envy: command not found` from `envy`**

The bootstrap script is not executable, or the file is a Git LFS pointer, or the
line endings are CRLF on a Unix runner. Check `git ls-files --stage bin/envy` for
mode `100755`.

**The bootstrap script cannot download envy**

It prints the URL it tried. Work down the list:

1. The mirror. `@envy mirror` or `ENVY_MIRROR` may point somewhere unreachable
   from this network. Unset both to fall back to GitHub releases.
2. The version. `@envy version` names an exact release, and a release that was
   never published for this platform cannot be downloaded.
3. Proxies. The script uses `curl` on Unix and PowerShell on Windows, so both
   honor the usual proxy environment variables.

**``version `GLIBC_2.38' not found`` on Linux**

envy's Linux binaries need glibc 2.38 or later. Run the project on a newer
distribution or container image. envy 0.9.0 needed glibc 2.43, so pin 0.9.1 or
later.

**`'@envy sha256sums' requires '@envy version'`**

A sums pin identifies one release's checksum file, so it cannot be combined with
a dynamically resolved version. Add the version or drop the pin.

**`manifest lacks '@envy platforms'`**

```text
error: manifest lacks '@envy platforms'; declare the OSs its bin dir serves: '-- @envy platforms "all"' (or "posix", "windows")
```

`envy install` writes the bin directory, so it needs to know which OSs the
directory serves. Add the directive to the manifest header. `"all"` writes both
flavors from any machine.

**`'@envy deploy' directive removed`**

```text
error: /Users/you/proj/envy.lua: '@envy deploy' directive removed: install always stamps product scripts; delete it
```

From envy 0.9.2, every `envy install` writes product scripts, so the directive
has nothing left to switch. Delete the line from the header. An envy other than
the pinned one prints the same message as a warning.

**`'@envy platforms "windows"' excludes this host's OS`**

```text
error: install: '@envy platforms "windows"' excludes this host's OS (darwin); declare "posix" or "all" to work on this project here
```

The project serves other OSs. Commands that change the project refuse on this
machine, while listings, reports, and activation still run. Widen the directive
if this machine should work on the project.

**`unknown '@envy' directive`, `appears twice`, or `malformed '@envy' directive`**

```text
error: /src/app/envy.lua: unknown '@envy' directive 'cache-locl'
error: /src/app/envy.lua: '@envy root' appears twice; give it once
error: /src/app/envy.lua: malformed '@envy' directive (no blank after '--'): '--@envy root "true"'; the form is: -- @envy <key> "<value>"
```

From envy 0.9.0, the header has one form, read the same way by envy, the
bootstrap scripts, and the shell hooks. A misspelled key is an error under the
envy the manifest pins, and a warning under any other. A repeated key and a
line that starts `@envy` in another form are always errors. The bootstrap
scripts refuse the last two before they download anything. See
[the header rules](./manifest.md#envy-header-directives).

**`cache root override must not contain a '..' component`**

`ENVY_CACHE_ROOT` and `--cache-root` must name an absolute path with no `..` in
it. envy refuses a relative one too, with `must be an absolute path`. Spell the
path out.

**`cannot determine cache root`**

`HOME` is unset, empty, or relative, so envy has no default cache root. On
Windows the variable is `LOCALAPPDATA`. Set it, or set `ENVY_CACHE_ROOT`.

**No manifest**

```text
error: manifest not found (discovery from /Users/you/tmp)
```

You are outside a project, or every candidate directory above the anchor lacks
`envy.lua`. The message names the directory the walk started from. Pass
`--project <dir>`, `--manifest <path>`, or run from inside the project.

## Fetching

**`SHA256 mismatch`**

```text
error: Fetch failed for local.badhash@r1:
  /tmp/payload.tar.gz: SHA256 mismatch: expected 000000... but got 5235729f...
```

Three explanations, in order of likelihood: the spec's recorded hash is wrong,
the upstream artifact was re-published under the same URL, or something is
intercepting the download. Verify the bytes yourself before changing the spec:

```bash
envy fetch <url> /tmp/artifact
envy hash /tmp/artifact
```

If the hash upstream changed and you cannot explain why, do not just update the
spec. A URL whose contents changed is the shape of a supply-chain problem.

**A failed package downloads everything again**

The `FETCH` entry has no `sha256`. Without one, envy cannot prove the file from
the last attempt is the file you asked for, so it fetches again. Add the hash. A
`FETCH` function that commits its own files always runs again from the start.

**A flaky network fails the run**

envy already retries a download that dies on the transport: connect, TLS, and
DNS failures, a connection dropped mid-body, a stall, and HTTP 5xx or 429. From
envy 0.4.6 it keeps at it for 90 seconds from the first failure, with
exponential jittered backoff, honoring a `Retry-After` the server sends. A 404
or a 403 is not retried, because a replay will not change the answer.

The waiting package counts its backoff down on its own row, so a run that looks
stalled is usually one of these:

```text
[acme.tool@r1] retry 2 in 6s (http_status) tool.tar.gz
```

If the failure survives the budget, raise it rather than re-running the whole
build:

```bash
ENVY_FETCH_BUDGET_MS=300000 envy install
```

`--verbose` names each retry and why, and `--trace` emits a `download_retry`
event carrying the same classification. See
[Download retries](./environment-variables.md#download-retries).

**A git source will not resolve**

A git source needs a full commit sha in `ref`. From envy 0.5.0 a short sha is an
error:

```text
error: Failed to fetch git spec: git-resolve: ref not found: ded36a39bbf1; a git ref must be a full commit sha or an advertised branch or tag (`envy git-resolve` pins one)
```

Branch and tag names still work, but they move. Resolve the name once and pin
the sha:

```bash
envy git-resolve https://github.com/acme/specs refs/heads/main
```

**A git source over SSH fails**

From envy 0.10.0, envy runs your machine's `ssh` and prints what it said. Try the
same connection by hand:

```bash
ssh -T git@github.com
```

- **`Permission denied (publickey)`.** envy never asks for a passphrase. Load the
  key into an agent with `ssh-add`, or name it in `~/.ssh/config`.
- **`Host key verification failed`.** envy never asks about an unknown host.
  Connect once by hand and accept the key. In CI, add the host to `known_hosts`.
- **`ssh` was not found.** Install an OpenSSH client. Small Linux images often
  have none.

See [Git over SSH](/concepts/specs/fetch#git-over-ssh).

**A submodule directory is empty**

A git source checks out no submodules unless asked. Add `submodules = true`, or
a list of selectors, next to its `ref`. When the key goes into a spec's `FETCH`
for a package that is already installed, bump the spec's revision too. Editing
`FETCH` does not change the cache key. See
[Submodules](/concepts/specs/fetch#submodules).

`submodule selector matched nothing: <selector>` means an include names no
submodule in the tree. Check the path against the parent's `.gitmodules`, and
remember an excluded submodule hides everything nested in it.

## Resolution

| Message | Cause | Fix |
| --- | --- | --- |
| `Product 'x' provided by multiple specs: a@r1, b@r1` | Two packages export the same product name. | Remove one, or rename the product in a spec you own. |
| `Reference 'x' in spec 'y' is ambiguous: a@r1, b@r1` | A weak query matches more than one resolved package. | Narrow the query, or declare the exact identity. |
| `Product 'x' in spec 'y' was not found` | Nothing in the graph provides it. | Add a package that does, or fix the product name. |
| `'a@r1' does not provide product 'x' on this platform` | The product's, or its spec's, platform list leaves this machine out. | Widen the list, or make the dependency conditional on `envy.PLATFORM`. |
| `envy.product: pkg 'x' does not declare product dependency on 'y'` | Nothing in the package's dependency closure provides `y`. | Add `{ product = "y" }` to `DEPENDENCIES` with the right `needed_by`. |
| `'a@r1' provides product 'y', but nothing pkg 'x' depends on reaches it` | A `{{y}}` placeholder or `envy.product` names a product outside the package's closure. | Declare the dependency the message names. |
| `unknown platform 'macos'; one is darwin, linux or windows` | envy checks the platform names in a manifest, and from envy 0.10.0 in a spec. | Use `darwin`, `linux`, or `windows`, optionally with `-x86_64` or `-arm64`. |
| `Unknown setup pair 'x' selected for y@r1` | A manifest entry selects a `SETUP` pair the spec does not define. | Check the spelling against the spec's `SETUP` table. |
| `Bundle alias 'x' not found in BUNDLES table for spec '...'` | The alias is missing, or declared in a different manifest. | Declare it in the manifest that owns the entry. |
| `... cycle detected: a@r1 -> b@r1 -> a@r1` | A dependency loop, named end to end. Fetch dependencies can form one too. | Break the loop, usually by lowering a `needed_by`. |
| `envy.package: pkg 'top@v1' has no strong dependency on 'base@v1'` | `base` is in the graph, but only through someone else's edge. | Declare `base` in `top` as well. The two entries name one package. |
| `spec 'x@r1' depends on 'y@r1' twice with different options` | One dependency list names an identity under two option sets. | Pick one, or give the second a distinct spec revision. |
| `'bundle = true' requires a spec loaded from a bundle` | A spec that did not come from a bundle names a sibling with `bundle = true`. | Give the dependency a `source`, or load the spec from its bundle. |
| `Dependency cannot specify 'platforms'` | `platforms` filters manifest `PACKAGES` entries only. | Wrap the entry in `if envy.PLATFORM == ... then`. |
| `Package: unknown key 'x'; allowed keys are ...` | A typo, or a field that belongs on a different entry shape. | The message lists what this shape accepts. |
| `envy.subproject: <file> sets DEFAULT_SHELL, which is read only from the root manifest` | A subproject set `DEFAULT_SHELL` or `VENDOR_ROOT`, and the root did not assign the same value. | Assign it in the root: `DEFAULT_SHELL = envy.subproject("sub").DEFAULT_SHELL`. |
| `spec 'x@r1' is declared with conflicting sources in a and b` | Two declarations of one identity name different payloads. | Correct one. The two files named are the ones that wrote the entries. |
| `Deadlock: no task is running while N wait(s) are blocked:` | A scheduling bug, not a manifest error. | The report lists every blocked wait and what it waits for. File it with the manifest and that list. |

An ambiguous weak reference means the project provides two candidates, and envy
refuses to guess which one you meant. See
[Resolution](/concepts/dependencies/resolution#weak-reference-outcomes).

## Spec authoring

**`Spec must define 'FETCH': x@r1`**

Every cache-managed spec needs a `FETCH`. A spec that only mutates the host is
[user-managed](/concepts/specs/user-managed) and needs `USER_MANAGED = true`.

**`Spec x@r1 is user-managed (USER_MANAGED=true) but declares FETCH`**

User-managed specs define only `SETUP` pairs. The cache holds nothing for them.

**`spec 'x@r1' defines unknown globals 'EVN', 'HASHES'; make helpers local`**

From envy 0.8.0, a spec may only define the all-caps globals envy reads. A
misspelled one such as `EVN` would otherwise do nothing. Fix the spelling, or
declare a helper table `local`:

```lua
local HASHES = { ... }
```

**`no payload: STAGE and BUILD left nothing, and there is no INSTALL`**

From envy 0.10.0, a package with nothing in it is an error. Usually `FETCH`
returned nothing or committed nothing. If the package is meant to be empty, say
so with `INSTALL = function() end`.

**A string `STAGE` cannot find the download**

The script runs in `work/stage/`, and the downloads are in `../../fetch`. Write
`unzip ../../fetch/tool.zip`, or use a function, which gets `fetch_dir` as an
argument.

**A script fails at a prompt**

Scripts have no standard input unless they ask for it, so `read` or a license
prompt fails. Run the script with `envy.run(script, { interactive = true })`. For
a tool with a flag that skips the question, such as `apt-get install -y`, use the
flag.

**`... is still not satisfied after INSTALL; every install will run it again`**

A [SETUP](/concepts/specs/setup) pair's `INSTALL` succeeded, but its `CHECK` still
says no. The two disagree about what "done" means, or the change needs a new
login to show. Fix the `CHECK`.

**A phase cannot see a dependency**

`envy.product`, `envy.package`, and `{{name}}` placeholders respect
`needed_by`. A dependency declared `needed_by = "build"` is not available in
`FETCH`, by design, because it has not been installed yet. Lower the
`needed_by` to the earliest phase that needs it.

From envy 0.9.0, `envy.product` and a placeholder reach any product in the
package's dependency closure. `envy.package` answers from the spec's own
`DEPENDENCIES` and nothing further, so a package you reach only through a
dependency of a dependency is refused by name. Declare it yourself, and the two
entries still name one package.

**`for the braces themselves write '{{{{x}}}}'`**

```text
error: local.user@r4 BUILD: pkg 'local.user@r4' does not declare product dependency on 'nope'; for the braces themselves write '{{{{nope}}}}'
```

From envy 0.9.0, `{{name}}` in a phase string names a product. Text that needs
literal braces, such as a Go template, writes four: `{{{{.ID}}}}` reaches the
shell as `{{.ID}}`.

**Everything with options rebuilt after upgrading to envy 0.3.1**

Expected, once. The canonical key spells option names `{["version"]="4.4.0"}`
where it used to write `{version="4.4.0"}`, so every package carrying options
names a new cache entry. The old entries stay on disk until you delete the
cache. A saved full-canonical-key query needs the new spelling too.

**Everything rebuilt after upgrading to envy 0.9.0**

Expected, once. A package's cache key folds in the keys of everything it
depends on, so every package names a new entry. The old entries stay on disk
until you delete them. See [Content addressing](/concepts/cache#content-addressing).

**Packages rebuilt after upgrading to envy 0.10.0**

Expected, once, when the manifest sets
[`DEFAULT_SHELL`](/concepts/shells#changing-it-rebuilds-packages) to something
other than the platform's own shell. The shell is now part of the cache key of
every package that can run a script. Other projects keep their entries.

**Packages with a `DISPLAY` reinstalled after upgrading to envy 0.6.0**

Expected, once. envy 0.6.0 adds the `DISPLAY` text to the cache directory name,
`envy.github~hidapi@r1`, so those packages name new directories. The old
ones stay on disk until you delete them. A depot still serves them, since depot
lookups ignore the label.

**`os.execute is unavailable; use envy.run`**

From envy 0.6.0, `os.execute` and `io.popen` are refused in manifests, specs, and
`envy lua`. Both would start a process with your live shell environment, which
can be an activated one. Use `envy.run`, with `capture = true` where you read
the output:

```lua
local r = envy.run("git rev-parse HEAD", { capture = true })
local sha = r.stdout:gsub("%s+$", "")
```

See [Package Environment](/concepts/environment/package-env#activation-never-reaches-a-build).

**`ENV.<NAME>: names starting with ENVY_ are reserved for envy`**

A spec's [`ENV`](/concepts/environment/package-env) cannot set `ENVY_*`
variables. Rename the variable. An `ENV` that is neither a table nor a function
fails with `ENV must be a table or a function`.

**My `BUILD` output is missing from the package**

`BUILD` runs in `work/stage/`. With no `INSTALL`, envy turns that tree into the
package. A function `INSTALL` replaces that step, so it has to copy what `BUILD`
made into `install_dir`. A string `INSTALL` that writes nothing to the package
directory leaves the staged tree as the package. Check the
[lifecycle](/concepts/specs/lifecycle) for which directory each verb owns, and
look at the cache entry directly:

```bash
ls "$(envy package mytool)"
```

**`product 'x' names bin/x, which INSTALL did not produce`**

```text
error: local.hello@r0: product 'hello' names bin/helo, which INSTALL did not produce
```

From envy 0.9.2, a package fails to install when a product it declares is
missing from the package directory. Fix the `PRODUCTS` value, or make `INSTALL`
write the file. On Windows the value needs the extension, as in
`"bin/hello" .. envy.EXE_EXT`. The package stays uninstalled until it passes.
See [Products](/concepts/specs/products#envy-checks-that-products-exist).

## Environment

**A tool is not on `PATH`**

Work down this list:

1. Is the script in the bin directory? Run `envy install` to write any that
   are missing.
2. Does the product get a script? A product with `script = false` never gets
   one, on purpose. Use `envy product <name>`.
3. Is the [shell hook](/concepts/environment/shell-hooks) installed? Without it,
   nothing adds the bin directory to `PATH`. Call `<tool>` directly, or use
   [`envy run`](./cli/run.md).
4. Is `ENVY_SHELL_HOOK_DISABLE` set?

**The wrong project's tools are active**

Nested checkouts. Print what the hook thinks:

```bash
echo "$ENVY_PROJECT_ROOT"
```

Discovery walks up from an anchor and stops at the first manifest that is a
root. A subproject manifest with `@envy root "false"` defers upward. Ask envy
which project it picked and what anchored the choice:

```bash
envy --trace=stderr product 2>&1 | grep manifest_resolved
```

A bin directory decides its own project: `../other/bin/cmake` and
`../other/bin/envy install` act on `../other`, not on the directory you are
standing in, because those scripts inject `--project`. To force a different
answer, pass `--project <dir>` yourself, or `--subproject` for the nearest
manifest to the current directory. See
[Manifest discovery](/concepts/projects#manifest-discovery).

**`run: exec failed: No such file or directory`**

`envy run` did not find that program. It prepends the project's bin directory to
`PATH` and execs, so this means the name has no product script and is not on
the ambient `PATH` either.

**A package's variables are missing in my shell**

[Activation](/concepts/environment/package-env#activation) applies `ENV` only
from installed packages, and skips the rest without a message.

With the shell hook, run `envy install`, or run one of the package's tools, and
the next prompt refreshes. Without it, re-run `eval "$(envy activate zsh)"`.
From envy 0.8.0, product scripts apply `ENV` to their tool. A plain `envy run`
never does. Use `envy run --activate` for one command.

**`envy: cannot restore the environment (...is gone); restart your shell`**

The hook deactivates with the envy binary that activated, and that binary is no
longer in the cache. The hook drops its activation state, but variables the
project changed keep their project values. Start a new shell.

**`activation state schema '...' was written by a different envy; restart your shell`**

The activation state in your environment came from an envy with a different
state format. Start a new shell.

## Bin directory

**A product script is missing or points at the wrong thing**

Run `envy install --sync-only`. It restamps the bin directory from the current
manifest without installing anything. Product scripts name a product, not a
path, so a stale one is rare. A missing one usually means the product is
`script = false`, or its `platforms` leave out the OS you are on.

**`... is a link, which envy can't run`**

```text
ERROR: /home/you/bin/lint is a link, which envy can't run: run /home/you/proj/bin/lint, or activate its project
```

A product script finds its project from its own location, so a symlink to it from
elsewhere does not work. Run the script the message names, or link the whole bin
directory.

**`replaced ..., which envy did not write`**

```text
warning: deploy: replaced /home/you/proj/bin/lint, which envy did not write: the name is a product's
```

From envy 0.9.0, every product name is a path envy owns, and a hand-written
file there is replaced. To put your own logic behind a name, declare it in
[`COMMANDS`](/concepts/environment/commands) and commit the manifest instead
of the file.

**`COMMANDS[...]` errors at load**

```text
error: /home/you/proj/envy.lua: COMMANDS["lint"] has unknown field 'bogus'; fields are cwd, env, install, platforms and run
error: /home/you/proj/envy.lua: COMMANDS["fmt"].platforms: unknown platform 'Windows'; one is darwin, linux or windows, optionally with -x86_64 or -arm64
error: /home/you/proj/envy.lua: COMMANDS["lint"] runs '{{ruff}}', which no package provides
```

envy checks every command when the manifest loads, and a whole `envy install`
checks that each product a command names exists on some platform. Fix the field
or the name the message points at. See
[Project Commands](/concepts/environment/commands).

**`COMMANDS["x"] is a command, not a product`**

```text
error: product: no package on this host provides 'hi'; COMMANDS["hi"] is a command, not a product: run it with envy bin hi -- <args>
```

`envy product` and `envy bin --product` answer for products only. Run the
command with `envy bin <name>`, or call `bin/<name>`.

**`'x' is neither a command nor a product on this host`**

```text
error: bin: 'nothing' is neither a command nor a product on this host
```

No package this machine installs provides the name, and `COMMANDS` does not
declare it. Check the spelling, and check the providing entry's `platforms`.

## Output

**`envy install` printed nothing at all**

It worked. Since envy 0.4.2 a package only gets a line when it did something, so
a run that found everything cached and copied nothing has nothing to report. Use
`--verbose` to see the decision behind each package anyway, and see [a run with
no work is silent](./observability.md#a-run-with-no-work-is-silent).

**The real error scrolled away**

envy prints each error when it happens, while other packages keep going. The last
line names every package that failed and the phase it failed in:

```text
error: failed: local.zlib@r1 (BUILD); skipped: local.app@r1
```

Search upward for the package's name, or run `envy install <package>` to see that
error alone. The skipped packages have nothing wrong with them.

**`install: waiting for another envy installing ...`**

```text
install: waiting for another envy installing /home/you/proj/envy.lua
```

From envy 0.9.0, one `envy install` of a project runs at a time. Another
terminal, an IDE, or a [command](/concepts/environment/commands) that installs
before it runs is installing the same manifest, and this one starts when it
finishes.

**A CI log and my terminal disagree about which packages ran**

Both are correct. A terminal omits the rows for packages that did no work. A
redirected stream keeps all of them, so the log lists every package. The run
itself is the same.

**Several rows in my log are the same `[identity]` and I cannot tell them apart**

That is one spec instantiated several times. Give the spec a
[`DISPLAY`](./spec-globals.md#display), a function of its options, and each
row will name the instance it is working on.

**`DISPLAY must be a single line of printable text`**

A `DISPLAY` string contained a control character: a newline, a tab, a NUL, or
an escape. envy measures each row's width in order to erase it later, so any
byte below `0x20`, and `0x7f`, is rejected. If you were aligning text, note that
envy already pads the column for you.

## Cache

**Out of disk**

```bash
envy cache            # what is using space
```

Deleting a whole cache entry directory is safe. envy re-creates what it needs on
the next `install`, and nothing outside the cache points into it except through
`envy product`.

**`is not in the cache, and the cache is read-only`**

envy can use a cache it cannot write to, but only for packages the cache already
holds. The message names the missing one. Install it from an account that can
write there, or set `ENVY_CACHE_ROOT` to a directory you own.

**Moving the cache**

Set `ENVY_CACHE_ROOT` for an absolute location, or `envy cache --local` to move
this project's packages into a tree inside it (`@envy cache-local` makes that the
project's default). Copying an existing cache to the new root is optional and
only saves re-downloading.

**`envy shell` says the hook file is missing**

Hooks live only in the user-wide cache. A project on its own tree
(`@envy cache-local`, or `envy cache --local`) writes none, by design. Run
`envy shell <shell>` outside any local-cache project, which writes the hooks,
or set `ENVY_CACHE_ROOT`.
`envy cache --user-wide-root` prints the tree the hook would live in. If an
older envy left a `shell/` directory inside the project, `envy shell` names it so
you can delete it. See
[Shell Hooks](/concepts/environment/shell-hooks#hooks-are-a-user-wide-feature).

**A project-local cache re-downloads envy on every clone**

It should not: a local tree with no `@envy sha256sums` borrows an
already-downloaded envy binary out of the user-wide tree before falling back to
the network. A sums pin turns that off, because the fast path never
re-hashes what it finds and the user-wide tree is written by every other project
on the machine. That is the tradeoff a pin makes. See
[The Cache](/concepts/cache#a-local-tree-reads-the-user-wide-one).

**Network filesystems**

The cache uses file locks and hard links. Both work on local disks and are
unreliable on NFS and SMB. Keep the cache on local disk, and point CI at a
workspace path.

## Windows

**`bin\envy.bat` or a product's `.exe` is missing**

The bin directory holds the Windows files only under `@envy platforms
"windows"` or `"all"`. Every machine that runs `envy install` writes every
declared OS's files, so a project that declares `"all"` keeps them current from
macOS and Linux too. Declare it, then restamp from any machine:

```shell-session
$ envy install --sync-only
Updated bootstrap script
```

If the files exist on the machine that wrote them but not in a Windows clone,
git is ignoring them. See below.

**`git ignores bin/x.exe`**

```text
warning: deploy: git ignores bin/hello.exe, so commits leave Windows checkouts without it; add '!bin/*.exe' to .gitignore
```

C and C++ projects often ignore `*.exe`, which also hides the product scripts.
Add the exception the message names, and keep the files binary in
`.gitattributes` with `bin/*.exe -text` or `bin/** -text`.

**`hi.bat no longer runs: hi.exe runs first`**

```text
warning: deploy: C:\proj\bin\hi.bat no longer runs: hi.exe runs first; give its work to COMMANDS["hi"]
```

A product script on Windows is a small `<name>.exe`, and Windows runs it ahead
of a hand-written `<name>.bat` or `<name>.cmd` beside it. envy leaves your file
alone but it stops running. Move its work into a
[`COMMANDS`](/concepts/environment/commands) entry, then delete the file.

**`cannot create symbolic link`**

```text
error: local.linky@r0: cannot create symbolic link tool/bin/alias -> real: this Windows account may not create symbolic links. envy keeps a payload's symlinks as symlinks, so turn on Developer Mode (Settings > System > For developers) or run envy from an elevated prompt, then run it again.
```

From envy 0.9.0, a package's symlinks stay symlinks on every platform, for an
archive and a git checkout alike. A standard Windows account needs Developer
Mode to create one. Turn it on, or run envy from an elevated prompt. A package
with no symlinks installs either way.

The same error can name a volume instead of the account:

```text
error: local.linky@r0: cannot create symbolic link tool/bin/alias -> real: E:\envy\packages\...\pkg is on a volume without symbolic links (FAT, exFAT, some network shares). envy keeps a payload's symlinks as symlinks, so write it to a volume that has them (the cache moves with --cache-root or ENVY_CACHE_ROOT), then run it again.
```

Move the cache root to an NTFS volume with `ENVY_CACHE_ROOT`. A depot does not
help here, since its archive holds the same link.

**Every install reports scripts as updated, and Git shows the whole bin
directory as modified**

Git line-ending conversion. envy writes CRLF for `envy.bat` and LF for every
POSIX script, `core.autocrlf` rewrites the POSIX scripts to CRLF on checkout,
and envy writes them back:

```shell-session
$ envy install --sync-only
deploy: 8 product script(s) (0 created, 1 updated, 7 unchanged, 0 removed)
```

Turn conversion off for the directory with `bin/** -text` in `.gitattributes`,
which also keeps the `.exe` files binary. `*.bat eol=crlf` is compatible with
what envy writes. See
[Product Scripts](/concepts/environment/product-scripts).

**The shell hook does nothing in PowerShell**

Three checks, in order. `$PROFILE` exists and contains the dot-source line that
`envy shell powershell` prints. Your execution policy allows running your own
profile, `RemoteSigned` being enough. And you are in PowerShell rather than
`cmd.exe`, which has no hook at all. In `cmd`, call `bin\envy.bat` and
`bin\<tool>` directly, or run `bin\envy activate cmd` (envy 0.8.0+).

**A spec's script works in my terminal and fails in envy**

envy runs PowerShell with `-NoProfile -NonInteractive`, so a function or alias
from your profile does not exist and a prompt fails instead of waiting. Pass
`interactive = true` for anything that legitimately needs input, such as an
elevation prompt.

The other common cause is fail-fast. envy injects it into generated PowerShell and
cmd scripts when `check` is true, so a line whose exit code you were ignoring now
stops the script. See
[How each built-in is invoked](/concepts/shells#how-each-built-in-is-invoked).

**A package row says `awaiting release`**

```text
[envy.cmake@r0] awaiting release 3s from MsMpEng.exe (pid 4321)
```

From envy 0.7.4, envy waits for every downloaded file to be free before it
unpacks or installs it. Another process is holding one open, usually Defender
scanning it. The row names the process once envy can find it. Most holds end
within seconds.

After two minutes the install fails, naming the holder:

```text
C:\...\fetch\cmake-4.4.0-windows-x86_64.zip still held by MsMpEng.exe (pid 4321) after 120.0s (ENVY_FETCH_RELEASE_BUDGET_MS)
```

Close the program that holds the file and run again, or raise
`ENVY_FETCH_RELEASE_BUDGET_MS`. A file a spec opened with `io.open` and never
closed fails at once: `... is held open by this envy process (an unclosed
io.open?)`.

**A file will not delete, or an install fails partway with a sharing violation**

Defender or the Search indexer is holding a handle on a freshly written file.
envy already retries deletions with backoff, so a failure that survives that is
usually a real open handle, often an editor or a running binary out of the cache.
Excluding the cache root from real-time scanning also makes large installs
noticeably faster.

**Long paths**

envy opts out of `MAX_PATH` for its own cache scans, so deep cache entries are
fine. A build tool running inside a package is not covered by that, so a
toolchain that hits the limit is usually fighting `MAX_PATH` itself. Either enable
the system-wide long-path policy or move the cache nearer the drive root with
`ENVY_CACHE_ROOT=C:\envy-cache`.

**Redirecting envy output produces a file nothing can parse**

PowerShell's `>` writes UTF-16. Use
`| Out-File -Encoding ascii` for depot indexes and `-Encoding utf8` for JSON. See
[the stdout contract](./observability.md#stdout-is-a-contract).

## Vendoring

**A vendored directory is rewritten on every run**

Something in it does not match the package, and envy repairs the whole directory
rather than reconciling it. Find out what by hashing it:

```bash
envy hash --tree third_party/nanocobs     # before an install
envy install
envy hash --tree third_party/nanocobs     # after
```

`envy vendor --all --dry-run` answers the same question in one step, and names
every destination that would be repaired.

Common causes are an editor writing a `.DS_Store` or a `.vscode` directory
inside it, a build system generating output there, and a `.gitattributes` rule
rewriting line endings on checkout. A stray file counts as drift, because the
whole destination is hashed. Move the extra files to a sibling directory, or use
`vendor = { auto_sync = false }` if the edits are deliberate. See
[Staying in sync](/concepts/vendoring#staying-in-sync).

**`package 'x' asks to be vendored, but the manifest sets no VENDOR_ROOT`**

`vendor = true` derives a directory name and needs somewhere to put it. Add
`VENDOR_ROOT = "third_party"` to the root manifest, or give the entry an explicit
path with `vendor = "third_party/x"`, which needs no root.

**`nested vendor destinations` or `vendor destination collision`**

Two packages want the same directory, or one wants a directory inside another's.
envy refuses before writing anything, because repairing the outer one would erase
the inner one. Give at least one of them an explicit path.

**A vendored tree reappears after I deleted it**

That is the repair working. envy copies a missing destination back on the next
`install`. To stop vendoring a package, remove its `vendor` key, then
delete the directory. envy never prunes a destination it no longer writes.

**A vendored tree is missing or wrong, and I do not want to run a whole install**

```bash
envy vendor nanocobs
```

[`envy vendor`](./cli/vendor.md) runs the vendor step for the packages you name.
Add `--all` for every vendored package, `--dry-run` to see the verdict without
changing anything, and `--force` to repair a destination that
`vendor.auto_sync = false` would otherwise leave alone.

**`envy vendor` says a package is not vendored**

The query matched a `PACKAGES` entry with no `vendor` field. Add one, or name a
different package. `--all` skips non-vendored entries rather than complaining,
so it is the right form when you want "whatever this manifest vendors".

**A vendored destination that was a symlink is now a real directory**

Expected. envy owns a vendored destination, and the repair deletes it before
copying. When the destination is a symlink, the link is what gets removed and
whatever it pointed at is left whole, so nothing outside is lost. Pointing a
vendor destination at a directory you maintain is not a way to share it.

**`vendor: 'x' resolves to <path>, outside the project`**

A component of the path is a symlink pointing out of the project. Vendoring
replaces a destination whole, so envy resolves the real path first
and refuses one that leaves the project.

## Depots

**Everything builds from source with a depot configured**

That is a key mismatch, not a failure. Compare the two:

```bash
envy -q package cmake    # .../envy.cmake@r0/darwin-arm64-blake3-49a9b26.../pkg
grep 49a9b26 packages.txt      # is that artifact published?
```

Options, a spec revision, or a dependency changed since the export. See
[Verify and debug](../guides/package-depots.md#verify-and-debug).

**A depot warning, then a normal build**

```text
warning: depot: failed to fetch manifest https://depot.invalid/packages.txt: Couldn't resolve host name after 0 bytes (length unknown) from https://depot.invalid/packages.txt
```

Expected behavior. A depot is an accelerator, so an unreachable one warns and
falls back to source. The same happens on a download failure, a hash mismatch,
or a corrupt archive. A failed import leaves nothing in the cache.

**Publishing keeps republishing the same artifacts**

Set `ENVY_IGNORE_DEPOT=1` in the publish job. Otherwise it imports from the depot
and exports what it just imported.

## S3

envy has an S3 client built in, so `s3://` sources, mirrors, and depots use
your ambient credentials and region config. There is no AWS CLI in the loop. See
[S3 variables](./environment-variables.md#s3).

**`no usable AWS credentials`**

```text
error: mirror-envy: no usable AWS credentials
  Hint: the cached AWS SSO token for profile 'default' expired at 2026-08-14T18:22:03Z. Run 'aws sso login' and retry.
```

An expired SSO session is the usual cause, and `aws sso login` is the fix. With
nothing configured at all, the hint says to log in or set
`AWS_ACCESS_KEY_ID` and `AWS_SECRET_ACCESS_KEY`.

`envy mirror-envy` resolves credentials up front when the destination is
`s3://`, before it downloads anything, so this fails in a second rather than
after six archives.

**`unrecognized S3 error code NotImplemented (HTTP 501)` on an upload**

S3 answers an unsigned write with `NotImplemented`. Either the session expired
partway through the run, in which case `aws sso login` and retry, or the
endpoint is an S3-compatible one that does not implement the operation.

**`PermanentRedirect`, or `AuthorizationHeaderMalformed`, or HTTP 301**

The bucket is in a different region. envy falls back to `us-east-1` when no
region is configured, so a bucket elsewhere fails as a redirect rather than as
"region not set". When S3 names the bucket's region, the hint says which:

```text
  Hint: the bucket is in eu-west-1. Set AWS_DEFAULT_REGION=eu-west-1 and retry.
```

Set `AWS_DEFAULT_REGION` or a profile region.

**HTTP 403**

On an upload, the credentials resolved but they lack `s3:PutObject` on that
prefix. Check the bucket policy, or the role the profile assumes. On a download
with no usable credentials, envy sent the request unsigned, and the hint names
why the credentials failed, such as an expired SSO token.

**`the object changed during the download; retry`**

Someone replaced the object while envy was reading it. Run the command again.

**`NoSuchBucket`**

envy never creates buckets. Create it first.

## Getting help

Include the manifest, `envy version`, the `--verbose` output, and a trace file.
See [Filing a bug report](./observability.md#filing-a-bug-report).
