# base-linux-haicc

The first step of haicc on Linux: sh scripts that install the command, put Bare in place and start the app.

The `haicc` command is an app run with Bare, `haiccing/base-app-haicc`.
Bare cannot fetch itself, so what has to work before it is on the machine
is here, in plain POSIX sh: the installer, linking a sources folder,
putting Bare in place. From then on `haicc` starts the app for
everything else.

## Links

- [howto](howto/)
- [bin](bin/)
- [test](test/)

## Install

`haicc-install.sh` carries the scripts, the pins and the list of the
packages it takes (`packages`), nothing else:
`--home=<folder>` is haicc's own folder, `~/.haicc` by default;
`--bin=<folder>` is where the command is registered, not the install's
own `bin/`. Then the sources:
downloaded over https, or a sources folder linked. The how-to `install`.

## Commands

| its own, in sh | |
|---|---|
| `haicc sources link <folder>` | a local folder linked as a source, not copied: Bare's runtime and the packages come from it |
| `haicc sources download bare` | Bare's runtime, npm's latest (`bare-runtime-<platform>`), fetched over https into haicc's own sources folder when its integrity differs from the file there, checked against it (sha512), kept under one name, no version (`holepunchto/bare-runtime-<platform>.tgz`) |
| `haicc sources download <org>...` | an organisation's packages fetched over https into the same folder, haiccing's and each platform's (`base-docs-haicc`, "Platforms"): those the install lists (`packages`), each from the latest release of its own repository (`<org>/<package>`): its entry (`<package>.json`), its bundle, checked against the entry (sha256), its addons (`addons.tar`), each checked against its name; a listed package with no release of its own skipped, said; the organisation's manifest composed from the entries, written last; the folder registered in the internal list, `github:<org>` in the external. A package alone is not downloaded. `HAICC_RELEASES` names another base than `https://github.com` |
| `haicc prereq [--check]` | what the command needs to start, checked: the platform, the tools, a source holding the app, Bare; Bare unpacked from the sources when it differs from the one in place (its tarball's sha512 kept beside it), the sources trusted |
| `haicc --help` | these, then the app's when it can be started |

Anything else goes to the app as it is typed: `<bare> <the app's bundle>
/run <arguments>`, the bundle taken from the first linked folder that
holds it. Until Bare and the app are there, it says what is missing and
exits 3.

## Folders

```
~/.haicc/
  bin/            the scripts
  pins            Bare's platforms, the organisation, the app's package
  packages        the packages the install takes, a line each, names only
  sources.list    the internal list: the install's folders, what the platform reads
  external.list   the external list: a record of where each download came from (github:<org>), never read inside
  sources/        what haicc sources download fetched: Bare, the packages
  bare/           Bare, unpacked by haicc prereq, its tarball's sha512 beside it
  work/           the app's work folder
    mrepos/       every mrepo, by its unique URI: the install's registry
    scripts/      the install's scripts: <org>/<package>/<name>.haicc, placed
                  by a deploy; yours, <name>.haicc
    packages/     the package store
```

`HAICC_HOME` names another folder.

## Network

The download is the boundary process for the sources: it reaches the
network, checks what it fetches (Bare by the registry's integrity, each
package by its release's entry), and fills the sources folder; inside, the
platform reads local folders only and trusts them. An install from a
linked sources folder is offline and repeats exactly. Not air-gapped
yet: a pair's container image (`docker run debian:bookworm-slim`) is
pulled from inside.

## Platforms

Two, `linux-x64` and `linux-arm64` (a Raspberry Pi, 64-bit): `pins`
names them (`BARE_PLATFORMS`), Bare's build for each npm's latest
`bare-runtime-<platform>`, and the scripts choose the machine's from
`uname` (`bin/haicc-lib.sh`). `haicc sources download bare` fetches
this machine's; `haicc prereq` puts it in place, or says the platform
is not one of them. The packages' bundles are the same on both: each
carries every platform's native addons, and Bare loads its own.

## Not yet

- No bundle from a linked folder is checked anywhere: the boot trusts
  its sources as given, and the pre-boot check of them (`haicc
  prereq` checking each folder's bundles and addons against its
  manifest) is later. A download's are checked as it fetches them.

## Package

- `bin/`: the scripts. `pins`: what they are fixed to: Bare's platforms, the organisation, the app. `packages`: what an install takes, names only, each from its own latest release.
- `build.sh`: writes `haicc-install.sh` from `bin/`, `pins` and
  `packages`. Run it after a change to any of them.
- `haicc-install.sh`: the installer, generated.
