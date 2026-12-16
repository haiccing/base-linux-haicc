#!/bin/sh
# haicc-install.sh: installs the haicc command on this machine. Generated
# (haiccing/base-linux-haicc: build.sh); not edited.
#   sh haicc-install.sh [--home=<folder>] [--bin=<folder>]
#     --home   haicc's own folder: its scripts, its pins, its sources lists,
#              later its sources, Bare and the work folder
#              ($HAICC_HOME, else ~/.haicc)
#     --bin    where the command is registered, a folder on the PATH
#              (/usr/local/bin when it can be written, else ~/.local/bin)
# It carries the scripts, the pins and the list of the packages it takes
# (packages) only. Nothing is fetched: the sources and Bare come next
# (haicc sources ..., haicc prereq). Run again, it replaces the scripts,
# the pins and the list and keeps everything else.
set -eu
home=${HAICC_HOME:-$HOME/.haicc}
bin=
for a in "$@"; do
  case "$a" in
    --home=*) home=${a#--home=} ;;
    --bin=*) bin=${a#--bin=} ;;
    *) echo "sh haicc-install.sh [--home=<folder>] [--bin=<folder>]" >&2; exit 2 ;;
  esac
done
if [ -z "$bin" ]; then
  if [ -d /usr/local/bin ] && [ -w /usr/local/bin ]; then bin=/usr/local/bin; else bin=$HOME/.local/bin; fi
fi
mkdir -p "$home/bin" "$bin"
home=$(cd "$home" && pwd)
bin=$(cd "$bin" && pwd)
# the command registered in the install's own bin/ would replace the script
# it starts, and start itself for ever
[ "$bin" != "$home/bin" ] || { echo "haicc-install.sh: --bin is the install's own folder, $home/bin: name another" >&2; exit 2; }
cat > "$home/bin/haicc" <<'HAICC_INSTALL_FILE_END'
#!/bin/sh
# haicc: the command, on Linux. The command itself is an app, run with Bare
# (the package $APP_PACKAGE, its bundle in the sources); this script is the
# first step: what has to work before Bare is on the machine, then the
# app's start.
#   haicc sources link <folder>     its own: a folder linked as a source
#   haicc sources download bare     its own: Bare fetched over https
#   haicc sources download <org>... its own: an organisation's packages
#                                   fetched over https, from their releases
#   haicc prereq [--check]          its own: what the app needs to start,
#                                   checked; Bare put in place
#   haicc --help                    its own commands said, then the app's
#   haicc <anything else>           the app: <bare> <app's bundle> /run
#                                   <anything else>. Not startable yet:
#                                   what is missing said, exit 3
set -u
here=$(cd "$(dirname "$0")" && pwd)
HAICC_HOME=${HAICC_HOME:-$(cd "$here/.." && pwd)}
export HAICC_HOME
. "$here/haicc-lib.sh"

usage () {
  cat <<USAGE
Before anything else, Bare and the sources:
haicc sources link <folder>                     a local folder linked as a
                                                source: Bare's runtime and
                                                the packages come from it
haicc sources download bare                     Bare's runtime, npm's latest,
                                                fetched over https, checked
                                                against the registry's
                                                integrity
haicc sources download <org>...                 an organisation's packages
                                                the install lists (packages),
                                                fetched over https, each from
                                                its own release, checked
                                                against its entry ($HAICC_ORG,
                                                and each platform's)
haicc prereq [--check]                          what the command needs to
                                                start, checked; Bare put in
                                                place from the sources
                                                (--check: only checked)
USAGE
}

# The app, when it can be started: its bundle's path; else nothing.
app () {
  [ -x "$HAICC_BARE" ] || return 0
  in_sources "$HAICC_ORG/$APP_PACKAGE.bundle"
}
# Is every part after the first one of bare, third-party, an organisation
# (and one there)? Those are fetched before the app can start.
only_own () {
  [ $# -gt 0 ] || return 1
  for _w in "$@"; do is_download "$_w" || return 1; done
}

case "${1:-}" in
  prereq) shift; exec sh "$here/haicc-prereq" "$@" ;;
  sources)
    case "${2:-}" in
      link) shift; exec sh "$here/haicc-sources" "$@" ;;
      download) if (shift 2; only_own "$@"); then shift; exec sh "$here/haicc-sources" "$@"; fi ;;
    esac ;;
  ''|help|--help|-h)
    usage
    bundle=$(app)
    if [ -n "$bundle" ]; then echo; echo "Then:"; exec "$HAICC_BARE" "$bundle" /run --help; fi
    echo
    echo "Then, once haicc prereq says all is there: haicc --help says the rest."
    exit 0 ;;
esac
bundle=$(app)
if [ -z "$bundle" ]; then
  sh "$here/haicc-prereq" --check | grep '^missing' >&2
  fail "a prerequisite is missing: haicc prereq" 3
fi
exec "$HAICC_BARE" "$bundle" /run "$@"
HAICC_INSTALL_FILE_END
cat > "$home/bin/haicc-lib.sh" <<'HAICC_INSTALL_FILE_END'
# haicc-lib.sh: what the haicc scripts share; sourced, never run.
#   HAICC_HOME   haicc's own folder: bin/, pins, packages, sources.list,
#                external.list, sources/, bare/
# The pins (Bare's platforms, the organisation, the app) come from
# $HAICC_HOME/pins; this machine's Bare chosen from them.
HAICC_HOME=${HAICC_HOME:-$(cd "$(dirname "$0")/.." && pwd)}
. "$HAICC_HOME/pins"
# The lists, a line a source: the internal, the install's folders, what the
# platform reads (folder:<path>); the external (github:<org>), a record of
# where each download came from, never read inside.
HAICC_LIST=$HAICC_HOME/sources.list
HAICC_EXTERNAL=$HAICC_HOME/external.list
HAICC_BARE=$HAICC_HOME/bare/bin/bare

fail () { printf 'haicc: %s\n' "$1" >&2; exit "${2:-1}"; }

# The internal list's folders, one a line, in the order linked
# (folder:<path>); a line of another kind in it is not read.
sources () {
  [ -f "$HAICC_LIST" ] || return 0
  grep '^folder:' "$HAICC_LIST" || true
}
# The external list, one a line.
external () { [ -f "$HAICC_EXTERNAL" ] && cat "$HAICC_EXTERNAL" || true; }
# The folders, in order.
folders () { sources | sed -n 's/^folder://p'; }
# A file (relative to a source) in the first folder that holds it: its path.
in_sources () {
  folders | while IFS= read -r _d; do
    if [ -f "$_d/$1" ]; then printf '%s\n' "$_d/$1"; break; fi
  done
}
sha512_of () { sha512sum "$1" | cut -d' ' -f1; }
# This machine's platform, as Bare names it.
platform () {
  _s=$(uname -s | tr 'A-Z' 'a-z'); _m=$(uname -m)
  case "$_m" in x86_64|amd64) _m=x64 ;; aarch64|arm64) _m=arm64 ;; esac
  printf '%s-%s\n' "$_s" "$_m"
}
# This machine's Bare: its platform one of the pins' (BARE_PLATFORMS),
# npm's package for it (BARE_PACKAGE, bare-runtime-<os>-<arch>) and its
# file in the sources, one name, no version (BARE_FILE); a platform not
# among them: both empty.
BARE_PLATFORM=$(platform)
BARE_PACKAGE= BARE_FILE=
case " $BARE_PLATFORMS " in
  *" $BARE_PLATFORM "*) BARE_PACKAGE=bare-runtime-$BARE_PLATFORM; BARE_FILE=holepunchto/$BARE_PACKAGE.tgz ;;
esac
# What haicc sources download takes: bare, third-party, an organisation
# (a name, <org>; a package is never downloaded alone).
is_download () { case "$1" in bare|third-party) return 0 ;; ''|*[!a-z0-9-]*|-*) return 1 ;; [a-z]*) return 0 ;; *) return 1 ;; esac; }
HAICC_INSTALL_FILE_END
cat > "$home/bin/haicc-prereq" <<'HAICC_INSTALL_FILE_END'
#!/bin/sh
# haicc prereq: what the command needs to start, checked, and put in place
# where it is missing. Nothing is fetched: Bare is unpacked from the sources.
#   haicc prereq           checked; Bare put in place from the sources
#   haicc prereq --check   checked only, nothing changed
# A line a prerequisite: ok, or missing with how to get it. Exit 0 when all
# are there, 3 when one is missing.
#   platform   this machine's, one of Bare's in the pins (a build a
#              platform; this machine's chosen)
#   tools      what the scripts use: tar, sha512sum
#   sources    a folder registered that holds the app: its bundle, with its
#              organisation's manifest
#   bare       this platform's Bare, in haicc's folder, as in the sources
#              (its tarball's sha512 recorded beside it): put in place
#              when the sources' differs; the sources trusted, not
#              checked again
set -u
. "$(dirname "$0")/haicc-lib.sh"
check=no
for a in "$@"; do
  case "$a" in --check) check=yes ;; *) fail "haicc prereq [--check]" 2 ;; esac
done
missing=0
ok () { printf 'ok       %s\n' "$1"; }
miss () { printf 'missing  %s\n' "$1"; missing=1; }

# platform
if [ -n "$BARE_FILE" ]; then ok "platform: $BARE_PLATFORM"
else miss "platform: this is $BARE_PLATFORM, Bare is taken for $BARE_PLATFORMS"; fi

# tools
for t in tar sha512sum; do
  if command -v "$t" >/dev/null 2>&1; then ok "tool: $t"; else miss "tool: $t (install it)"; fi
done

# sources
app=$(in_sources "$HAICC_ORG/$APP_PACKAGE.bundle")
if [ -n "$app" ] && [ -f "$(dirname "$app")/manifest.json" ]; then ok "sources: $(dirname "$(dirname "$app")")"
else miss "sources: no folder registered holds $HAICC_ORG/$APP_PACKAGE.bundle: the platform reads local folders only (haicc sources download $HAICC_ORG, or haicc sources link <folder>)"; fi

# bare
placed=$HAICC_HOME/bare/tarball.sha512
if [ -z "$BARE_FILE" ]; then
  miss "bare: none for $BARE_PLATFORM"
else
  tarball=$(in_sources "$BARE_FILE")
  if [ -z "$tarball" ]; then
    if [ -x "$HAICC_BARE" ] && [ -f "$placed" ]; then ok "bare: in place ($BARE_FILE in no source)"
    else miss "bare: $BARE_FILE in no source (haicc sources download bare, or link a folder that has it)"; fi
  else
    sha=$(sha512_of "$tarball")
    if [ -x "$HAICC_BARE" ] && [ -f "$placed" ] && [ "$(cat "$placed")" = "$sha" ]; then ok "bare: in place, as in the sources"
    elif [ "$check" = yes ]; then miss "bare: not put in place yet (haicc prereq)"
    else
      rm -rf "$HAICC_HOME/bare"
      mkdir -p "$HAICC_HOME/bare"
      if tar -xzf "$tarball" -C "$HAICC_HOME/bare" --strip-components=1 && [ -f "$HAICC_BARE" ]; then
        chmod +x "$HAICC_BARE"
        printf '%s\n' "$sha" > "$placed"
        ok "bare: put in place from $tarball"
      else
        rm -rf "$HAICC_HOME/bare"
        miss "bare: $tarball could not be unpacked"
      fi
    fi
  fi
fi

[ "$missing" -eq 0 ] || exit 3
HAICC_INSTALL_FILE_END
cat > "$home/bin/haicc-sources" <<'HAICC_INSTALL_FILE_END'
#!/bin/sh
# haicc sources, the part that has to work before Bare is on the machine:
# where Bare's runtime and the app come from. The other actions (the list,
# unlink) are the app's.
#   haicc sources link <folder>       a local folder linked as a source (not
#                                     copied): our packages (<org>/<package>
#                                     .bundle, <org>/manifest.json, addons/)
#                                     and the third-party components
#   haicc sources download bare       Bare's runtime, this machine's
#                                     platform's, npm's latest, fetched
#                                     over https into haicc's own sources
#                                     folder when its integrity differs
#                                     from the file there, checked against
#                                     it (sha512); kept under one name, no
#                                     version; that folder linked
#                                     (third-party: the same)
#   haicc sources download <org>...   an organisation's packages the
#                                     install lists ($HAICC_HOME/packages,
#                                     beside pins) fetched over https into
#                                     the same folder, each from its own
#                                     latest release: its entry
#                                     (<package>.json), its bundle
#                                     (<package>.bundle), its addons
#                                     (addons.tar); the bundle checked
#                                     against its entry (sha256), an addon
#                                     fetched against its name; a listed
#                                     package with no release skipped, said;
#                                     the organisation's manifest composed
#                                     from the entries, written last;
#                                     github:<org> registered, in the
#                                     external list
# The lists are the app's too, a line a source: the internal,
# $HAICC_HOME/sources.list, the install's folders (folder:<path>); the
# external, $HAICC_HOME/external.list (github:<org>), a record of where
# each download came from; nothing reads it to act on it yet. The download is the boundary process for the sources:
# what it fetches is checked here, then trusted inside.
set -u
. "$(dirname "$0")/haicc-lib.sh"
own=$HAICC_HOME/sources

# A line registered once, in its list: a folder the internal, any other
# kind the external.
register () {
  case "$1" in folder:*) _l=$HAICC_LIST ;; *) _l=$HAICC_EXTERNAL ;; esac
  [ -f "$_l" ] && grep -Fxq "$1" "$_l" && return 0
  printf '%s\n' "$1" >> "$_l"
}
# The lists, as haicc sources prints them: the folders, then the external.
shown () { sources; external; }

# A file fetched over https: tried up to five times, each try going on from
# what the one before got (-C -), since a connection reset in the middle of
# a large file is not one of curl's own retries; checked by the caller.
fetch () {
  rm -f "$2"
  _i=1
  while :; do
    curl -fsSL --retry 3 --connect-timeout 20 -C - -o "$2" "$1" && return 0
    [ "$_i" -ge 5 ] && return 1
    echo "  retrying ($_i): $1" >&2
    _i=$((_i + 1)); sleep 2
  done
}

# Where Bare's runtime comes from: npm's registry, its package's latest
# (its metadata: dist.tarball, dist.integrity).
registry=https://registry.npmjs.org
# A field of the metadata, a string: its first value.
field () { grep -o "\"$1\":\"[^\"]*\"" "$2" | head -n 1 | cut -d'"' -f4; }

download_bare () {
  for t in curl base64 od; do command -v "$t" >/dev/null 2>&1 || fail "$t is needed to download" 3; done
  [ -n "$BARE_FILE" ] || fail "no Bare for this machine, $BARE_PLATFORM (its platforms: $BARE_PLATFORMS)" 3
  to=$own/$BARE_FILE
  mkdir -p "$(dirname "$to")"
  meta=$registry/$BARE_PACKAGE/latest
  fetch "$meta" "$to.json" || { rm -f "$to.json"; fail "could not fetch Bare's latest: $meta" 3; }
  url=$(field tarball "$to.json"); integrity=$(field integrity "$to.json"); rm -f "$to.json"
  case "$integrity" in sha512-?*) ;; *) fail "Bare's latest names no sha512 integrity: $meta" 3 ;; esac
  sha=$(printf '%s' "${integrity#sha512-}" | base64 -d | od -An -v -tx1 | tr -d ' \n')
  if [ -f "$to" ] && [ "$(sha512_of "$to")" = "$sha" ]; then echo "bare: there, npm's latest ($BARE_PLATFORM)"; return 0; fi
  echo "bare: fetching $url"
  fetch "$url" "$to.part" || { rm -f "$to.part"; fail "could not fetch Bare's runtime: $url" 3; }
  [ "$(sha512_of "$to.part")" = "$sha" ] || { rm -f "$to.part"; fail "Bare's runtime is not as the registry says (sha512): $url" 3; }
  mv "$to.part" "$to"
  echo "bare: downloaded, npm's latest ($BARE_PLATFORM)"
}

# Where the releases are: $HAICC_RELEASES/<org>/<repository>/releases/
# latest/download/<file>, as on GitHub (another base, a file:// one, for a
# test).
releases=${HAICC_RELEASES:-https://github.com}
sha256_of () { sha256sum "$1" | cut -d' ' -f1; }
# The packages an install takes ($HAICC_HOME/packages, a line a package,
# <org>/<package>): an organisation's, sorted.
listed () { [ -f "$HAICC_HOME/packages" ] && grep "^$1/[a-z0-9-]*$" "$HAICC_HOME/packages" | LC_ALL=C sort -u; }

# A package's entry (two spaces a level): its file, its sha256 (F <file>
# <sha256>), then a line an addon (A <sha256>).
entry () {
  awk '
    inadd && /^  \]/ { inadd = 0; next }
    inadd { split($0, q, "\""); print "A", q[2]; next }
    /^  "file": / { split($0, q, "\""); file = q[4] }
    /^  "sha256": / { split($0, q, "\""); sha = q[4] }
    /^  "addons": \[$/ { print "F", file, sha; inadd = 1 }
    /^  "addons": \[\],?$/ { print "F", file, sha }
  ' "$1"
}

# A package's entry fetched: 0; its release not there (no <package>.json:
# an HTTP 404; a file:// base's missing file, curl's 37): 4; any other
# failure (another HTTP status, the network): 1.
fetch_entry () {
  rm -f "$2"
  _c=$(curl -sSL --retry 3 --connect-timeout 20 -o "$2" -w '%{http_code}' "$1" 2>/dev/null); _s=$?
  case "$_s:$_c" in
    0:200|0:000) return 0 ;;
    0:404|37:*) rm -f "$2"; return 4 ;;
    *) rm -f "$2"; return 1 ;;
  esac
}

# An organisation's set: each package it lists from its own latest release
# ($releases/<org>/<package>/releases/latest/download/: <package>.json, its
# manifest entry; <package>.bundle; addons.tar, its addons), checked here,
# the boundary: the entry naming its own bundle and addons by sha256, the
# bundle against the entry's sha256 (one there with it kept), each addon
# fetched against its name (one there kept); a listed package with no
# release of its own skipped, said; the organisation's manifest composed
# from the entries, two spaces a level, written last.
download_org () {
  org=$1
  command -v curl >/dev/null 2>&1 || fail "curl is needed to download" 3
  command -v sha256sum >/dev/null 2>&1 || fail "sha256sum is needed to download" 3
  tmp=$own/$org.part
  rm -rf "$tmp"; mkdir -p "$tmp/in" "$own/$org" "$own/addons"
  listed "$org" > "$tmp/listed"
  [ -s "$tmp/listed" ] || { rm -rf "$tmp"; fail "$org: no package listed ($HAICC_HOME/packages)" 3; }
  while read -r name; do
    pkg=${name#*/}
    base=$releases/$org/$pkg/releases/latest/download
    fetch_entry "$base/$pkg.json" "$tmp/$pkg.json"; s=$?
    if [ "$s" -eq 4 ]; then echo "$name: no release, skipped"; continue; fi
    [ "$s" -eq 0 ] || { rm -rf "$tmp"; fail "could not fetch $name's entry: $base/$pkg.json" 3; }
    entry "$tmp/$pkg.json" > "$tmp/$pkg.entry"
    read -r kind file sha < "$tmp/$pkg.entry"
    [ "$kind" = F ] && [ "$file" = "$name.bundle" ] && printf '%s' "$sha" | grep -qx '[0-9a-f]\{64\}' || { rm -rf "$tmp"; fail "$name: its entry names not its own bundle by sha256: $base/$pkg.json" 3; }
    to=$own/$file
    if [ -f "$to" ] && [ "$(sha256_of "$to")" = "$sha" ]; then echo "$name: there"
    else
      fetch "$base/$pkg.bundle" "$to.part" || { rm -rf "$tmp" "$to.part"; fail "could not fetch $name: $base/$pkg.bundle" 3; }
      [ "$(sha256_of "$to.part")" = "$sha" ] || { rm -rf "$tmp" "$to.part"; fail "$name: not as the manifest says (sha256): $base/$pkg.bundle" 3; }
      mv "$to.part" "$to"; echo "$name: fetched"
    fi
    got=no
    grep '^A ' "$tmp/$pkg.entry" | while read -r kind a; do
      printf '%s' "$a" | grep -qx '[0-9a-f]\{64\}' || { echo "$name: an addon not named by its sha256: $a" > "$tmp/failed"; break; }
      [ -f "$own/addons/$a" ] && continue
      if [ "$got" = no ]; then
        fetch "$base/addons.tar" "$tmp/$pkg.tar" || { echo "could not fetch $name's addons: $base/addons.tar" > "$tmp/failed"; break; }
        mkdir -p "$tmp/$pkg.x"; tar -xf "$tmp/$pkg.tar" -C "$tmp/$pkg.x" --no-same-owner || { echo "$name's addons could not be unpacked: $base/addons.tar" > "$tmp/failed"; break; }
        got=yes
      fi
      [ -f "$tmp/$pkg.x/addons/$a" ] && [ "$(sha256_of "$tmp/$pkg.x/addons/$a")" = "$a" ] || { echo "$name: an addon missing or not as named (sha256): $a in $base/addons.tar" > "$tmp/failed"; break; }
      cp "$tmp/$pkg.x/addons/$a" "$own/addons/$a.part" && mv "$own/addons/$a.part" "$own/addons/$a"
    done
    [ ! -f "$tmp/failed" ] || { why=$(cat "$tmp/failed"); rm -rf "$tmp"; fail "$why" 3; }
    # the entry as the manifest holds it: four spaces more
    { printf '    "%s": ' "$name"; sed '1!s/^/    /' "$tmp/$pkg.json"; } > "$tmp/in/$pkg"
  done < "$tmp/listed"
  # the manifest: the entries, a comma between (none: an empty object)
  {
    if [ -n "$(ls "$tmp/in")" ]; then
      printf '{\n  "packages": {\n'
      first=yes
      for f in $(ls "$tmp/in" | LC_ALL=C sort); do
        [ "$first" = yes ] || printf ',\n'
        first=no
        # the entry, its last line without its newline (the comma after it)
        awk 'NR > 1 { print prev } { prev = $0 } END { printf "%s", prev }' "$tmp/in/$f"
      done
      printf '\n  },\n  "depends": []\n}\n'
    else
      printf '{\n  "packages": {},\n  "depends": []\n}\n'
    fi
  } > "$tmp/manifest.json"
  mv "$tmp/manifest.json" "$own/$org/manifest.json"
  rm -rf "$tmp"
  echo "$org: downloaded, each listed package from its own release"
}

cmd=${1:-}
[ $# -gt 0 ] && shift
case "$cmd" in
  link)
    [ $# -eq 1 ] || fail "haicc sources link <folder>" 2
    [ -d "$1" ] || fail "no folder: $1" 2
    register "folder:$(cd "$1" && pwd)"
    shown ;;
  download)
    [ $# -gt 0 ] || fail "haicc sources download bare|<org>..." 2
    for what in "$@"; do is_download "$what" || fail "haicc sources download bare|<org>... (not one: $what)" 2; done
    # the folder registered after each download, so what one fetched is
    # there even when the next fails; an organisation's source, in the
    # external list
    for what in "$@"; do
      case "$what" in
        bare|third-party) download_bare ;;
        *) download_org "$what"; register "github:$what" ;;
      esac
      register "folder:$own"
    done ;;
  *)
    fail "haicc sources link <folder>, haicc sources download bare|<org>..." 2 ;;
esac
HAICC_INSTALL_FILE_END
cat > "$home/pins" <<'HAICC_INSTALL_FILE_END'
# pins: what the haicc scripts are fixed to; sourced by them.
# Bare's runtime, third party: the platforms it is taken for, a build a
# platform, npm's latest (bare-runtime-<os>-<arch>), this machine's
# chosen by the scripts (bin/haicc-lib.sh).
BARE_PLATFORMS='linux-x64 linux-arm64'
# Ours: the organisation, and the app the command is: its package, run
# with Bare from its bundle in the sources.
HAICC_ORG=haiccing
APP_PACKAGE=base-app-haicc
HAICC_INSTALL_FILE_END
cat > "$home/packages" <<'HAICC_INSTALL_FILE_END'
# packages: what an install takes, a line a package (<org>/<package>), names
# only; each from its own latest release (bin/haicc-sources, download <org>).
haiccing/base-app-haicc
haiccing/base-boot-boot
haiccing/base-component-avro-registry
haiccing/base-component-boot
haiccing/base-component-docs
haiccing/base-component-haicc
haiccing/base-docs-avro
haiccing/base-docs-haicc
haiccing/base-docs-hdlc
haiccing/base-docs-package
haiccing/base-docs-roadmap
haiccing/base-docs-uri
haiccing/base-docs-vision
haiccing/base-docs-xpath
haiccing/base-engineering-cpi
haiccing/base-package-boot
haiccing/base-package-builder
haiccing/base-package-container
haiccing/base-package-crud
haiccing/base-package-dispatch
haiccing/base-package-haicc
haiccing/base-package-haici
haiccing/base-package-help
haiccing/base-package-howto
haiccing/base-package-info
haiccing/base-package-protocol
haiccing/base-package-rns
haiccing/base-package-runtime
haiccing/base-package-service
haiccing/base-package-splectral
haiccing/base-package-swarm
haiccing/base-package-warm-boot
haiccing/base-runtime-minimal
haiccing/base-solution-workbench
HAICC_INSTALL_FILE_END
chmod +x "$home/bin/haicc"
. "$home/pins"
# The command, registered: a small script on the PATH that names haicc's folder.
q () { printf "'%s'" "$(printf '%s' "$1" | sed "s/'/'\\\\''/g")"; }
printf '#!/bin/sh\nHAICC_HOME=%s exec sh %s "$@"\n' "$(q "$home")" "$(q "$home/bin/haicc")" > "$bin/haicc"
chmod +x "$bin/haicc"
echo "haicc installed: $bin/haicc (its folder: $home)"
case ":$PATH:" in
  *":$bin:"*) ;;
  *) echo "note: $bin is not on your PATH" ;;
esac
