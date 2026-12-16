# bin/

The first step's scripts, a file each; POSIX sh.

| file | |
|---|---|
| `haicc` | The command, as registered. Its own: `sources link`, `sources download bare` and `<org>...` (haiccing and each platform's), `prereq`, and the first part of `--help`. Anything else: the app started with the Bare put in place, the command line passed on as typed; not startable yet, what is missing said. |
| `haicc-lib.sh` | What the scripts share, sourced: haicc's folder, the pins, this machine's Bare, the two lists (the internal, the install's folders; the external, where the download fetches from). |
| `haicc-sources` | A folder linked as a source; Bare's runtime, npm's latest, downloaded over https when it differs from the file there, checked against the registry's integrity, kept under one name; an organisation's packages the install lists (`packages`) downloaded, each from its own latest release, checked against its entry, one with no release skipped, said; the organisation's manifest composed from the entries. |
| `haicc-prereq` | What the command needs to start, checked: the platform, the tools, a source holding the app, Bare; Bare unpacked from the sources when it differs from the one in place. |

## Exit codes

- `0`: done.
- `2`: its arguments wrong.
- `3`: something is missing: a prerequisite, a download.

The app's own are passed through.
