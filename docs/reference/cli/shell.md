---
sidebar_position: 10
title: envy shell
---

# `envy shell`

Print the line to add to your shell profile to enable
[shell hooks](/concepts/environment/shell-hooks), which activate each project as
you `cd` into it and restore your environment as you leave.

envy keeps the hook files in the user-wide cache and writes them whenever it
installs itself into that cache. From envy 0.9.0, `shell` does that first, so
the hook file exists by the time it prints how to source it. Inside a project
on its own cache tree, `shell` writes nothing and only prints. Shell startup
runs no envy. Entering a project runs that project's
[`envy activate`](./activate.md), and the hook updates itself across envy
versions.

The hook root is `--cache-root` or `ENVY_CACHE_ROOT` if set, otherwise the
platform default. No project setting moves it, and a project on its own cache
tree writes no hooks at all. See
[Shell Hooks](/concepts/environment/shell-hooks#hooks-are-a-user-wide-feature).

## Usage

```
envy shell <bash|zsh|fish|powershell>
```

## Arguments

| Argument | Meaning |
| --- | --- |
| `shell` | One of `bash`, `zsh`, `fish`, `powershell`. Required. Anything else is rejected with the list. |

Output is instructions on stderr, naming the profile file and the line to add.
It is not a bare line for redirection, so copy it rather than appending the
command's output to your profile. The path uses `$HOME`, or PowerShell's
`${env:...}` syntax, so it stays portable across machines.

If the hook file is still missing, `shell` fails and says why. A local cache
tree never populates hooks. Run `envy shell` from a directory outside every
local-cache project, or set `ENVY_CACHE_ROOT`. `shell` also names a
stale project-local `shell/` directory an older envy left behind, so you can
delete it once your profile points at the real one.

## Examples

### To enable automatic project activation in your shell

```bash
envy shell zsh
# Add this line to ~/.zshrc:
#
#   source "$HOME/Library/Caches/envy/shell/hook.zsh"
#
# Then restart your shell or run the command directly.
```

Paste that line into `~/.zshrc`, restart, and `cd` into any envy project. Its
tools are on `PATH`, its packages' variables are set, and the prompt has a 🦝
marker. `cd` out and your environment is back as it was.

### To set up the other supported shells

```bash
envy shell bash          # ~/.bashrc
envy shell fish          # ~/.config/fish/config.fish
```

On Windows, PowerShell gets a dot-source line for `$PROFILE`, pointing at the
`.ps1` hook in `%LOCALAPPDATA%\envy`:

```powershell
envy shell powershell
# Add this line to $PROFILE:
#
#   . "${env:USERPROFILE}/AppData/Local/envy/shell/hook.ps1"
#
# Then restart your shell or run the command directly.
```

The `${env:...}` form is native PowerShell syntax, so the line stays valid on
any machine regardless of where the profile directory lives.

### To rewrite the hook files from scratch

```bash
rm -rf "$(envy cache --user-wide-root)/shell"
envy shell zsh
```

```powershell
Remove-Item -Recurse -Force "$env:LOCALAPPDATA\envy\shell"
envy shell powershell
```

Run it outside any project that uses its own cache tree. envy writes every
shell's hook file again, and then prints the line for yours.

### To find the hook path when your cache is not in the default place

```bash
envy --cache-root /opt/envy-cache shell zsh
```

The printed path points into whichever user-wide cache root is in effect. Only
an override earns the warning that moving or deleting that cache breaks shell
integration, because the platform default is not somewhere you lose by accident.

[`envy cache --user-wide-root`](./cache.md) prints the same root without the
surrounding instructions:

```bash
ls "$(envy cache --user-wide-root)/shell"
```

## See also

- [Shell Integration](/getting-started/shell-integration) for setup, the prompt marker, and the opt-out variables.
- [Shell Hooks](/concepts/environment/shell-hooks) for what the hook does on `cd`.
- [`envy activate`](./activate.md) for what the hook runs on entry.
- [`envy run`](./run.md) for one-shot activation with no profile edit.
