---
sidebar_position: 5
title: Environment Variables
---

# Environment Variables

Everything envy reads from or writes to the environment. Most projects set none
of these.

## Read by envy

| Variable | Effect |
| --- | --- |
| `ENVY_CACHE_ROOT` | Cache root. Same as `--cache-root`, and the highest-priority tier. Must be absolute, with no `..` component. Read by the binary and by the committed bootstrap scripts. |
| `ENVY_CACHE_MODE_OVERRIDE` | `shared` or `local`. Which cache every project uses, whatever its manifest says. A marker from [`envy cache --local/--shared`](/reference/cli/cache) outranks it. Read by the binary and by the bootstrap scripts. Any other value is an error, and an empty one counts as unset. Requires envy 0.10.0. See [The Cache](/concepts/cache#choosing-for-every-project). |
| `ENVY_MIRROR` | Where to download envy releases from. Overrides the `@envy mirror` directive. `https://` and `s3://` both work. An empty value counts as unset, and trailing slashes are dropped. |
| `ENVY_IGNORE_DEPOT` | Set to skip [depot](/concepts/depots) lookups and build from source. Same as `--ignore-depot`, honored by `install`, `package`, `export`, and a [command](/concepts/environment/commands)'s install pass. |
| `ENVY_NO_REEXEC` | Set to stop envy from [re-executing](/concepts/reproducibility#re-exec-running-the-version-the-manifest-pins) into the version the manifest pins. Debugging only. |
| `ENVY_FETCH_BUDGET_MS` | How long envy keeps retrying one transient download, measured from its first failure. Default 90000, clamped to 0 through 3600000. Requires envy 0.4.6. See [retries](#download-retries). |
| `ENVY_FETCH_ATTEMPTS` | Ceiling on attempts for one download, counting the first try. Default 10 from envy 0.4.6, 3 before that. Clamped to 1 through 100. The budget is normally what stops a retry loop. |
| `ENVY_FETCH_RETRY_BASE_MS` | Base backoff between those attempts, in milliseconds. Default 1000, clamped to 0 through 60000. `0` disables the wait. |
| `ENVY_GIT_TIMEOUT_MS` | How long a git transfer may go without data before it fails as a timeout, in milliseconds. Default 60000, 1 through 3600000. Connecting is capped at 30000 whatever the value. Requires envy 0.5.0. |
| `ENVY_FETCH_RELEASE_BUDGET_MS` | Windows only. How long envy waits for another process, such as antivirus, to let go of a downloaded file before it fails. Default 120000. `0` fails at once. Requires envy 0.7.4. See [Windows](/reference/troubleshooting#windows). |

All three fetch knobs are read once per process. They exist for CI and for tests
that cannot afford real backoff.

## Written by envy

| Variable | Set by | Value |
| --- | --- | --- |
| `ENVY_PROJECT_ROOT` | [`envy run`](./cli/run.md), [`envy activate`](./cli/activate.md) (and so the [shell hook](/concepts/environment/shell-hooks)), and each [product script](/concepts/environment/product-scripts) and [command](/concepts/environment/commands) | The governing manifest's directory. |
| `PATH` | `envy run`, `envy activate`, and each product script and command | The project's bin directory, prepended. |
| A package's [`ENV`](/concepts/environment/package-env) | `envy activate`, `envy run --activate`, and each product script and command | Whatever installed packages declare. Requires envy 0.6.0, and 0.8.0 for product scripts. |

`envy run` sets them for the child process only. Activation sets them in your
interactive shell, and deactivation restores what was there before. A product
script runs its tool in the project's activation, so the tool gets all three. A
tool that shells out to a sibling product finds it.

A phase's `envy.run` and string verbs start from the environment as it was
before any activation, add the `ENV` of the packages the phase depends on, then
apply `opts.env`. From envy 0.9.0, a build phase also gets the bin directory on
`PATH` behind that `ENV`, so a build script finds products by bare name. See
[Package Environment](/concepts/environment/package-env).

### Set for the processes envy starts

envy passes these to the tools it runs so that a nested envy knows where it is.
Do not set them. Requires envy 0.9.0.

| Variable | Set by | Meaning |
| --- | --- | --- |
| `ENVY_PHASE` | A build phase | The package and phase a build is running. A product script called from the build runs what `{{name}}` would there, with no activation and no install. |
| `ENVY_RUN_INSTALLED` | A [command](/concepts/environment/commands) whose `install` ran | What that install pass covered, and a digest of the manifests and the cache root. A nested command skips the same pass while the digest holds. |
| `ENVY_RUN_COMMANDS` | A command | The commands running above. A command that calls its own name runs the product of that name. |
| `ENVY_INSTALLING` | `envy install` | The manifests whose install is in progress above a process. A command a `SETUP` pair runs installs its own closure instead of waiting on that install. |
| `ENVY_RUN_SHELL` | A build phase or `SETUP` pair | The project's `DEFAULT_SHELL` as the outer envy resolved it. Requires envy 0.10.0. |
| `ENVY_RUNS_ABOVE` | A build phase, `SETUP` pair, or command | The packages whose scripts are running above. A nested envy that would wait on one of them fails instead of hanging. Requires envy 0.10.0. |
| `ENVY_SHIM`, `ENVY_SHIM_CMDLINE`, `ENVY_SHIM_CWD` | A Windows product script | The `.exe` hands envy its own path, command line, and directory. envy removes them before the tool runs. |
| `ENVY_COMMAND_ARGS0`, `ENVY_COMMAND_ARGS1`, ... | A PowerShell command | The command's arguments. A caller that already sets one makes the command fail, naming the variable. |

## Activation state

`envy activate` records what it changed in exported variables, so
`envy deactivate` can undo it and nested shells inherit it. Requires envy 0.6.0.
Do not set these yourself.

| Variable | Meaning |
| --- | --- |
| `ENVY_ACTIVATE_VARS` | `:`-separated names of the variables activation changed. |
| `ENVY_ACTIVATE_ORIG__<NAME>` | `<NAME>`'s value before activation. Absent means it was unset. |
| `ENVY_ACTIVATE_ROOT` | The activated project's directory. |
| `ENVY_ACTIVATE_KEY` | The hook's spelling of that directory. Set only by the hook. |
| `ENVY_ACTIVATE_EXE` | The envy binary that activated. The hook deactivates with it. |
| `ENVY_ACTIVATE_GENFILE`, `ENVY_ACTIVATE_GEN` | The file envy touches when `envy install` finishes or any command installs a package, and its contents at activation. A mismatch at the next prompt makes the hook refresh. |
| `ENVY_ACTIVATE_PKGS` | Which packages' `ENV` the activation applied. A product script reads it to add only what its tool is missing. Requires envy 0.8.0. |
| `ENVY_ACTIVATE_SCHEMA` | The state format. An envy that cannot read it says to restart your shell. |

envy removes every `ENVY_ACTIVATE_*` variable, and puts back every variable they
list, before it runs a verb. That is why activation never reaches a build.

## Shell hook controls

Read by the hook scripts, not by the binary. See
[Shell Hooks](/concepts/environment/shell-hooks).

| Variable | Effect when set to `1` |
| --- | --- |
| `ENVY_SHELL_HOOK_DISABLE` | The hook does nothing. Useful in scripts and in CI where the hook is installed but unwanted. |
| `ENVY_SHELL_NO_ENTER_EXIT_ANNOUNCE` | No `entering`/`leaving`/`refreshed` messages on stderr. `envy activate` and `envy deactivate` read it too. |
| `ENVY_SHELL_NO_ICON` | No 🦝 prompt marker. |

Variables the hook keeps for itself, such as `_ENVY_PROMPT_ACTIVE` and
`_ENVY_ORIG_PS1`, start with an underscore and are not exported. Do not set them.

## Windows

The variables are the same. Three details differ:

- Set them the usual PowerShell way, `$env:ENVY_CACHE_ROOT = "C:\envy-cache"`, or
  `set ENVY_CACHE_ROOT=C:\envy-cache` in `cmd`.
- `ENVY_CACHE_ROOT`, `ENVY_CACHE_MODE_OVERRIDE`, and `ENVY_MIRROR` are read by
  `bin\envy.bat` as well as by the binary, so they steer the bootstrap download
  too.
- The hook variables apply to the PowerShell hook. `cmd.exe` has no hook, so
  nothing there reads them.

## Cache root precedence

Highest to lowest:

1. `--cache-root` or `ENVY_CACHE_ROOT`. Must be absolute, with no `..`
   component.
2. A `.envy-cache-local` or `.envy-cache-shared` marker written by
   [`envy cache --local/--shared`](/reference/cli/cache).
3. `ENVY_CACHE_MODE_OVERRIDE`, from envy 0.10.0.
4. `@envy cache-mode` in the manifest.
5. `@envy cache-local` being present at all, which means local. Relative to the
   manifest's directory, with no expansion of any kind.
6. The platform default.

| Platform | Default |
| --- | --- |
| macOS | `$HOME/Library/Caches/envy` |
| Linux | `$XDG_CACHE_HOME/envy`, or `$HOME/.cache/envy` |
| Windows | `%LOCALAPPDATA%\envy` |

An empty or relative `HOME`, `XDG_CACHE_HOME`, or `LOCALAPPDATA` counts as
unset, since a relative root would move with the working directory. Windows
reads `LOCALAPPDATA` alone. With no usable default and no override, a command
that needs a cache fails with `cannot determine cache root`.

Every tier resolves to an absolute path. A relative manifest directive anchors to
the manifest, not to your current directory, so one manifest always names one
cache tree.

## Mirror precedence

1. `ENVY_MIRROR`, unless it is empty
2. `@envy mirror` in the manifest
3. GitHub releases

Trailing slashes are dropped from either, because an `s3://` key with a doubled
slash is a different object.

## Download retries

A download that dies on the transport is retried rather than failing the run:
DNS, connect, or TLS failures, a connection that dies mid-body, a stall below
the minimum transfer rate, and HTTP 5xx or 429. Every other 4xx is a statement
about the request that a replay will not change, and a malformed URL or a local
filesystem failure is fatal immediately.

Retrying is safe because everything envy fetches is an idempotent GET and every
payload is verified against its `sha256` after transport, so a replay cannot
launder bad bytes.

From envy 0.4.6, what ends the retrying is a wall-clock budget rather than a bare
attempt count. `ENVY_FETCH_BUDGET_MS` is 90 seconds by default, measured from the
first failure, so an attempt that burns its own connect timeout spends the budget
as surely as a wait does. `ENVY_FETCH_ATTEMPTS` survives as a ceiling. A
connection that never completes a handshake is capped at 5 seconds instead: a
host that will not answer is down rather than busy, and throttling is what
recovers inside a minute.

Backoff is exponential and jittered: 1x, 2x, then 4x `ENVY_FETCH_RETRY_BASE_MS`,
capped at 30 seconds per wait, each spread over plus or minus 50%. Doubling
rather than quadrupling keeps several attempts inside the first few seconds,
where transient faults live. envy runs a thread per request, so without the
jitter a batch that all failed against one bad mirror would march back onto it in
lockstep.

A server that sends `Retry-After` with its 429 or 503 sets a floor on the next
wait, jittered upward but never back below what it asked for. A cooldown longer
than the budget has left ends the fetch rather than coming back early to earn the
same refusal. `s3://` sources retry 500, 503, and throttling inside envy's S3
client, up to `AWS_MAX_ATTEMPTS` tries (default 6). From envy 0.8.0 the budget
above covers their 429, 502, and 504.

Git fetches follow the same rules. From envy 0.5.0 each repository retries on
its own, so a dropped connection to one [submodule](/concepts/specs/fetch#submodules)
does not restart the others. envy also bounds git's network waits on every
platform: 30 seconds to connect, and 60 seconds with no data moving. A git
server that accepts a connection and then goes quiet fails as a `timeout` and is
retried, where earlier releases waited on it forever.

Since a minute and a half of silence would read as a hang, a package waiting out
a backoff says so on its own row, counting down:

```text
[acme.tool@r1] retry 2 in 6s (http_status) tool.tar.gz
```

Each retry is a `download_retry` [trace event](./observability.md), and shows up
under `--verbose` as:

```text
[DBG] [acme.tool@r1] fetch: attempt 2 failed (http_status), retrying in 2754ms: HTTP error 503 from https://example.com/tool.tar.gz
```

A transport failure that is not an HTTP status now carries the status and
`Content-Type` that did arrive, which is what separates a real network fault from
a server answering `200 text/html` and closing the connection before the body:

```text
Failure when receiving data from the peer after 0 of 54881 bytes (HTTP 200, text/html)
```

envy also sends a real `User-Agent`, `envy/<version>` plus its repository URL,
because the placeholder it used before is the kind of thing abuse heuristics
flag.

## Variables envy respects indirectly

| Variable | Where it matters |
| --- | --- |
| `HOME`, `XDG_CACHE_HOME`, `LOCALAPPDATA` | Default cache root, and the `~` in `.luarc.json` paths. |
| `TERM` | Whether output gets a live TUI or plain lines. |
| `LANG`, `LC_ALL`, `LC_CTYPE` | Whether the shell hook uses UTF-8 glyphs or ASCII fallbacks. |
| `AWS_*` | `s3://` sources, mirrors, and depots. See [S3](#s3). |
| `https_proxy`, `http_proxy`, `no_proxy` | Proxies for downloads, git, and `s3://`. See [Proxies](#proxies). |
| `GIT_SSH_COMMAND`, `GIT_SSH` | The `ssh` that envy runs for a git source over SSH (envy 0.10.0+). See [Git over SSH](/concepts/specs/fetch#git-over-ssh). |

## Proxies

envy reads the variables curl reads. `https_proxy` and `http_proxy` name the proxy
for each kind of URL, and `no_proxy` lists the hosts to reach directly.

- They apply to downloads, git over `https://` and `http://`, and `s3://`.
- On Windows, downloads use the system proxy settings instead. Git and `s3://`
  still read the variables.
- Git cannot use a SOCKS proxy, and the error says so.
- Git over SSH takes its proxy from `~/.ssh/config`.

## S3

envy has its own S3 client built in, so `s3://` works with no AWS CLI installed.
It reads the same settings the AWS CLI and SDKs read:

| Variable | Effect |
| --- | --- |
| `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`, `AWS_SESSION_TOKEN` | Credentials, checked first. |
| `AWS_PROFILE`, `AWS_DEFAULT_PROFILE` | The profile in `~/.aws/config` and `~/.aws/credentials`. Default `default`. |
| `AWS_DEFAULT_REGION`, `AWS_REGION` | Region for a request, in that order, then the profile's `region`, then `us-east-1`. |
| `AWS_ENDPOINT_URL_S3`, `AWS_ENDPOINT_URL` | A different S3 endpoint, such as MinIO. The profile's `endpoint_url` works too. |
| `AWS_MAX_ATTEMPTS` | Tries per S3 request. `1` disables retries. |
| `AWS_WEB_IDENTITY_TOKEN_FILE`, `AWS_ROLE_ARN` | Web identity credentials, the form GitHub Actions OIDC uses. |

Credentials come from the environment, then the profile (including
`credential_process`), then web identity, then AWS SSO. With none of them,
requests go unsigned and public objects still download. envy does not ask EC2
instance metadata or ECS for credentials.

For a profile with an `sso-session`, envy renews the cached token near expiry,
the way the AWS CLI does. Once the session itself has ended, a denied request says to run
`aws sso login`.

## CI

Two settings cover most CI needs:

```yaml
env:
  ENVY_CACHE_ROOT: ${{ github.workspace }}/.envy-cache   # so the cache is cacheable
  ENVY_IGNORE_DEPOT: 1                                   # only in depot publish jobs
```

The first puts the cache somewhere the CI cache action can save and restore. The
second belongs only in jobs that publish a depot. See
[GitHub Actions](../guides/integrations/github-actions.md).

## See also

- [Global flags](./cli/index.md) for the CLI equivalents.
- [The Cache](/concepts/cache) for what lives under the cache root.
- [Manifest Reference](./manifest.md) for the `@envy` directives.
