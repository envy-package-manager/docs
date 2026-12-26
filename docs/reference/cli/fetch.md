---
sidebar_position: 14
title: envy fetch
---

# `envy fetch`

Download one resource the way a spec's [`FETCH`](/concepts/specs/fetch) verb
would: same transports, same TLS handling, same credentials, same progress bar.
Use it to prove a URL works before wiring it into a spec. A vendor CDN that
needs a redirect follow, or a wrong S3 prefix, shows up here rather than mid-install.

## Usage

```
envy fetch <source> <destination> [--ref=<ref>] [--submodules]
           [--submodule-filter=<selector>]... [--manifest-root=<path>]
```

## Arguments and flags

| Argument or flag | Meaning |
| --- | --- |
| `source` | The URI to fetch. Required. |
| `destination` | File path to write, or a directory path for a git clone. Required. `fetch` never guesses a filename. A file appears there only once the download is complete. For a git source the directory has to be new or empty (envy 0.10.0+). |
| `--ref <ref>` | Full commit sha, branch, or tag. Required for git sources, and an error on any other. A short sha is an error from envy 0.5.0. |
| `--submodules` | Check out every git submodule, recursively. Requires envy 0.5.0. |
| `--submodule-filter <selector>` | Check out the submodules this path selector picks. A leading `!` excludes. Repeat for several. Implies `--submodules`. Requires envy 0.5.0. |
| `--manifest-root <path>` | Root that relative local-file sources resolve against. Defaults to the current directory. |

Supported transports, matching `FETCH`:

| Scheme | Notes |
| --- | --- |
| `https://`, `http://` | TLS verified against the system trust store. |
| `ftp://`, `ftps://` | |
| `s3://bucket/key` | Uses your ambient AWS credentials and region config. |
| `git://`, `ssh://`, `git@host:path`, `https://host/repo.git` | Check out `--ref`, shallow where the server allows. SSH runs your machine's `ssh`. See [Git over SSH](/concepts/specs/fetch#git-over-ssh). |
| local paths | Absolute, or relative to `--manifest-root`. |

## Examples

### To check a release URL before pinning it in a spec

```bash
envy fetch https://github.com/Kitware/CMake/releases/download/v4.2.3/cmake-4.2.3-macos-universal.tar.gz \
  /tmp/cmake.tar.gz
envy hash /tmp/cmake.tar.gz
```

`fetch` then [`hash`](./hash.md) is the whole authoring loop for a fingerprint
table entry.

### To confirm a git source and ref resolve

```bash
envy fetch https://github.com/org/tool.git /tmp/tool --ref v1.5.23
```

Git sources require `--ref`, exactly as in a spec. A fetch without one is an
error rather than an implicit default branch. Combine with
[`git-resolve`](./git-resolve.md) to pin the sha you got.

### To check a repository's submodules before pinning it

```shell-session
$ envy fetch https://github.com/grpc/grpc.git /tmp/grpc \
    --ref 558b7e3b09e42e2160018732acbbf56c9094c84d \
    --submodule-filter '!third_party/bloaty' \
    --submodule-filter '!third_party/opentelemetry-cpp'
[fetch] 18/18 submodules 107.53MB https://github.com/grpc/grpc.git: 100.0%
```

The flags take the same selectors as `submodules` in a spec, so the tree in
`/tmp/grpc` is the tree the spec will get. See
[submodules](/concepts/specs/fetch#submodules) for the selector rules. Without
either flag, submodule directories stay empty.

### To verify an internal artifact store is reachable

```bash
envy fetch s3://acme-artifacts/toolchains/gcc-14.3.tar.zst /tmp/gcc.tar.zst
```

This uses the same AWS credential chain a real `FETCH` would. It is the fastest
way to tell a credentials problem from a spec problem.

### To test a local source the way a spec sees it

```bash
envy fetch vendor/blob.bin /tmp/blob.bin --manifest-root ~/work/firmware/envy
```

A relative source in a spec starts at the spec file's directory, not your working
directory. Pass that directory as `--manifest-root`, and a path that works here
works in the spec.

### To debug a download that hangs or returns 403

```bash
envy --verbose --trace fetch https://vendor.example/tool.tgz /tmp/tool.tgz
```

## On Windows

Local sources take either separator, so `envy fetch C:\vendor\tool.zip` and a
`file:///C:/vendor/tool.zip` URL both work, and so does a UNC path such as
`\\fileserver\share\tool.zip`. Nothing here needs `curl`, `git`, or `tar` on the
machine. Only git over SSH needs `ssh`, which Windows includes.

## See also

- [FETCH](/concepts/specs/fetch) for the spec verb this mirrors.
- [`envy extract`](./extract.md) for the next step.
- [`envy hash`](./hash.md) for fingerprinting what you downloaded.
