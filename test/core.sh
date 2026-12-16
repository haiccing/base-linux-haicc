#!/bin/sh
# The haicc command end to end, the working set: what is brought to the
# request so far (base-docs-hdlc, "Schema migration"). From the installer
# (current, registering nothing) and a download from a file:// copy of the
# releases, to an install booted past a github: line in sources.list
# (handed folders only), a child deployed from the runtime package, its
# validation tests run in it, and the teardown, in a temporary folder,
# removed after. It leaves nothing running. (test/run.sh: the whole, for
# after the migration.)
#   sh test/core.sh [--keep]
#     --keep    the temporary folder and its runtimes left as they are, to
#               inspect (its path printed)
#   SOURCES     the sources folder it links: the packages' bundles (the
#               app's among them) and Bare's tarball; else ../../../sources
#               from here; without one: skipped
# One line a check (ok, not ok), the count last; exit 0 passed, 1 failed.
set -u
here=$(cd "$(dirname "$0")" && pwd)
pkg=$(cd "$here/.." && pwd)
keep=no
[ "${1:-}" = --keep ] && keep=yes
HAICC_HOME=$pkg . "$pkg/bin/haicc-lib.sh"   # the pins, this machine's Bare chosen
SOURCES=${SOURCES:-$pkg/../../sources}
for f in "$HAICC_ORG/$APP_PACKAGE.bundle" "$HAICC_ORG/base-component-boot.bundle" "$HAICC_ORG/base-package-runtime.bundle" "$HAICC_ORG/manifest.json" "$BARE_FILE"; do
  [ -f "$SOURCES/$f" ] || { echo "skipped: no $f in $SOURCES (SOURCES: a sources folder)"; exit 0; }
done
SOURCES=$(cd "$SOURCES" && pwd)

n=0; failed=0
ok () { n=$((n + 1)); echo "ok $n - $1"; }
no () { n=$((n + 1)); failed=$((failed + 1)); echo "not ok $n - $1"; [ -z "${2:-}" ] || echo "  # $2"; }
is () { if [ "$1" = "$2" ]; then ok "$3"; else no "$3" "got: $1; expected: $2"; fi; }
has () { case "$1" in *"$2"*) ok "$3" ;; *) no "$3" "got: $1; expected in it: $2" ;; esac; }

T=$(mktemp -d "${TMPDIR:-/tmp}/haicc-test.XXXXXX")
running () { pgrep -f -- "[/]bin/bare $T/" 2>/dev/null; }
cleanup () {
  if [ "$keep" = yes ]; then echo "kept: $T"; return; fi
  for pid in $(running); do kill "$pid" 2>/dev/null; done
  i=0; while [ -n "$(running)" ] && [ "$i" -lt 100 ]; do sleep 0.1 2>/dev/null || sleep 1; i=$((i + 1)); done
  for pid in $(running); do kill -9 "$pid" 2>/dev/null; done
  case "$T" in */haicc-test.*) rm -rf "$T" ;; esac
}
trap cleanup EXIT
trap 'exit 130' INT TERM

# 1. installed; the sources linked; Bare put in place
sh "$pkg/build.sh" "$T/installer.sh" >/dev/null 2>&1 && cmp -s "$T/installer.sh" "$pkg/haicc-install.sh" && ok "the installer current: as build.sh writes it" || no "the installer current: as build.sh writes it" "run sh build.sh"
out=$(sh "$pkg/haicc-install.sh" --home="$T/home" --bin="$T/bin" 2>&1)
is $? 0 "installed: sh haicc-install.sh --home --bin"
[ ! -e "$T/home/sources.list" ] && [ ! -e "$T/home/external.list" ] && ok "no source registered by the installer" || no "no source registered by the installer"
PATH=$T/bin:$PATH; export PATH
unset HAICC_HOME HAICC_WORK HAICC_REQUEST HAICC_RAW 2>/dev/null
HAICC_TIMEOUT=180; export HAICC_TIMEOUT
haicc sources link "$SOURCES" >/dev/null; is $? 0 "haicc sources link <folder>"
out=$(haicc prereq); is $? 0 "haicc prereq: all there"
W=$T/home/work
# an install made before the split: a github: line in the internal list
printf 'github:%s\n' "$HAICC_ORG" >> "$T/home/sources.list"
has "$(haicc sources)" "github:$HAICC_ORG (in sources.list, not read: the install reads folders only)" "a github: line in sources.list: not read, said"

# 1b. the download, the boundary process: haiccing's packages from a copy
# of the releases' layout made from the sources (HAICC_RELEASES, file://),
# into a home of its own; each package the install lists from its own
# latest release, <org>/<package>/releases/latest/download/: its entry
# (<package>.json, the sources' manifest's), its bundle, its addons
# (addons.tar), as bin/haicc-sources reads them
rel=$T/releases
sed -n 's/^      "file": "\(.*\)",$/\1/p' "$SOURCES/$HAICC_ORG/manifest.json" > "$T/released"
while read -r f; do
  name=${f%.bundle}; p=${name#*/}; dl=$rel/$HAICC_ORG/$p/releases/latest/download
  mkdir -p "$dl/x/addons"
  # its entry: the manifest's, four spaces less
  awk -v n="    \"$name\": {" '$0 == n { on = 1; print "{"; next } on && /^    \}/ { print "}"; exit } on { sub(/^    /, ""); print }' "$SOURCES/$HAICC_ORG/manifest.json" > "$dl/$p.json"
  # (a bundle copied: one is changed below, never the sources')
  cp "$SOURCES/$f" "$dl/"
  sed -n 's/^    "\([0-9a-f]\{64\}\)",\{0,1\}$/\1/p' "$dl/$p.json" | while read -r a; do cp "$SOURCES/addons/$a" "$dl/x/addons/"; done
  tar -cf "$dl/addons.tar" -C "$dl/x" addons; rm -rf "$dl/x"
done < "$T/released"
sh "$pkg/haicc-install.sh" --home="$T/dl" --bin="$T/dlbin" >/dev/null 2>&1
cmp -s "$T/dl/packages" "$pkg/packages" && ok "the install's packages: the package's list, beside pins" || no "the install's packages: the package's list, beside pins"
# the test install's list: every package of the sources' manifest
sed 's/\.bundle$//' "$T/released" > "$T/dl/packages"
out=$(HAICC_RELEASES=file://$rel "$T/dlbin/haicc" sources download "$HAICC_ORG" 2>&1)
is $? 0 "haicc sources download $HAICC_ORG: the packages it lists fetched, each from its own release, checked"
same=yes; while read -r f; do cmp -s "$SOURCES/$f" "$T/dl/sources/$f" || same=no; done < "$T/released"
is "$same" yes "every bundle there, as the manifest says"
cmp -s "$T/dl/sources/$HAICC_ORG/manifest.json" "$SOURCES/$HAICC_ORG/manifest.json" && ok "the manifest composed from the entries, as the sources' (the install listing its packages)" || no "the manifest composed from the entries, as the sources' (the install listing its packages)"
is "$(cat "$T/dl/external.list")" "github:$HAICC_ORG" "where it came from: in the external list only"
is "$(cat "$T/dl/sources.list")" "folder:$T/dl/sources" "the internal list: the folder it filled, only"
# a listed package with no release of its own: skipped, said, not stopping
echo "$HAICC_ORG/base-no-release" >> "$T/dl/packages"
out=$(HAICC_RELEASES=file://$rel "$T/dlbin/haicc" sources download "$HAICC_ORG" 2>&1)
is $? 0 "a listed package with no release: not stopping"
has "$out" "$HAICC_ORG/base-no-release: no release, skipped" "said: skipped"
cmp -s "$T/dl/sources/$HAICC_ORG/manifest.json" "$SOURCES/$HAICC_ORG/manifest.json" && ok "the manifest without it, the rest as before" || no "the manifest without it, the rest as before"
# over http: a 404 the same (python3's http.server over the copy, where
# there is one); any other failure, the network refusing, stops it
if command -v python3 >/dev/null 2>&1; then
  port=$(python3 -c 'import socket; s = socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1])')
  python3 -m http.server "$port" --bind 127.0.0.1 --directory "$rel" >/dev/null 2>&1 &
  web=$!
  i=0; while ! curl -s -o /dev/null "http://127.0.0.1:$port/" && [ "$i" -lt 50 ]; do sleep 0.1 2>/dev/null || sleep 1; i=$((i + 1)); done
  out=$(HAICC_RELEASES=http://127.0.0.1:$port "$T/dlbin/haicc" sources download "$HAICC_ORG" 2>&1)
  is $? 0 "over http, a listed package's entry answering 404: not stopping"
  has "$out" "$HAICC_ORG/base-no-release: no release, skipped" "said: skipped"
  kill "$web" 2>/dev/null; wait "$web" 2>/dev/null
else
  no "over http, a listed package's entry answering 404: not run" "python3 is needed (its http.server)"; no "said: skipped" "not run"
fi
out=$(HAICC_RELEASES=http://127.0.0.1:9 "$T/dlbin/haicc" sources download "$HAICC_ORG" 2>&1)
is $? 3 "the network refusing (not a 404): stopped, exit 3"
has "$out" "could not fetch $HAICC_ORG/" "said"
# a bundle not as its manifest says: refused at the boundary, not kept
rm "$T/dl/sources/$HAICC_ORG/$APP_PACKAGE.bundle"
printf x >> "$rel/$HAICC_ORG/$APP_PACKAGE/releases/latest/download/$APP_PACKAGE.bundle"
out=$(HAICC_RELEASES=file://$rel "$T/dlbin/haicc" sources download "$HAICC_ORG" 2>&1)
is $? 3 "a bundle not as its manifest says: refused, exit 3"
has "$out" "not as the manifest says (sha256)" "said"
[ ! -e "$T/dl/sources/$HAICC_ORG/$APP_PACKAGE.bundle" ] && ok "and not kept" || no "and not kept"

# 2. before the boot: an mrepo command says what is missing
out=$(haicc . haicc/mrepos 2>&1); is $? 3 "an mrepo command before the boot: exit 3"
has "$out" "no boot mrepo" "said: no boot mrepo (haicc boot/deploy)"

# 3. the boot: a program, a line a step, its outcome last; booting with
# the github: line in sources.list (the boot refuses one): handed folders only
out=$(haicc boot/deploy 2>&1); is $? 0 "haicc boot/deploy, a github: line in sources.list: the boot handed folders only"
has "$out" "Built local/boot at $W/mrepos/boot, from $HAICC_ORG/base-component-boot:" "a line a step: the boot mrepo built, where, from what"
has "$out" "  $HAICC_ORG/base-package-warm-boot" "its packages placed, each named: the warm boot among them"
is "$(printf '%s\n' "$out" | tail -n 1 | sed 's/pid [0-9]*/pid N/')" "Booted: local/boot is running, pid N, at $W." "its outcome, the last line"

# 4. a command for the mrepos: what it says printed. The first one waits
# behind the boot hook (the schema registry deployed, the activations): nothing is taken in before it is done
out=$(haicc . haicc/mrepos); is $? 0 "haicc . haicc/mrepos"
is "$out" "2 mrepos in the install's registry.
local/avro-registry at avro-registry, from $HAICC_ORG/base-component-avro-registry, running.
local/boot at ., from $HAICC_ORG/base-component-boot, running." "the install's registry: the boot mrepo and the schema registry, the fixture its boot hook deployed"
is "$(running | wc -l | tr -d ' ')" 2 "two runtimes running: the boot mrepo's, the schema registry's"
[ -d "$W/mrepos/local/avro-registry/.git" ] && [ ! -e "$W/mrepos/local/avro-registry/avro" ] && ok "the schema registry deployed at its fixed position: its repository, no folder of types beside it" || no "the schema registry deployed at its fixed position"
out=$(haicc . warm-boot/mrepos); has "$out" "local/avro-registry, in local/avro-registry." "the install's mrepos by their folders (the warm boot): the registry among them"
out=$(haicc avro-registry avro-registry/types); is $? 0 "haicc avro-registry avro-registry/types"
has "$out" "$HAICC_ORG/base-package-runtime/request" "the registry's types, by URI"
out=$(haicc avro-registry avro-registry/get "$HAICC_ORG/base-package-runtime/request"); has "$out" "Its fingerprint: " "one type: its fingerprint"
has "$out" "Attached: $HAICC_ORG/base-package-runtime/request ($HAICC_ORG/base-component-avro-registry/schema)" "its schema attached by the registry's own type"
case "$out" in *"$HAICC_ORG/base-component-avro-registry/schema), "[0-9]*" bytes"*) ok "shown by its size: a type the command does not hold" ;; *) no "shown by its size: a type the command does not hold" "got: $out" ;; esac
out=$(haicc avro-registry avro-registry/load); has "$out" "In its main: 0 added, 0 written again" "loaded again: every type a contract, nothing to write (its commission loaded it into its main)"
out=$(haicc avro-registry runtime/run . "packages/$HAICC_ORG/base-component-avro-registry/test/validate-in-situ" 2>&1); is $? 0 "the registry's validation tests, run in it"
has "$out" "Passed: /test/validate-in-situ" "passed"
out=$(haicc . runtime/run . "packages/$HAICC_ORG/base-package-warm-boot/test/validate-in-situ" 2>&1); is $? 0 "the warm boot's validation tests, run in the boot mrepo"
has "$out" "Passed: /test/validate-in-situ" "passed"
out=$(haicc . crud/read . 2>&1); is $? 1 "a protocol the boot mrepo does not link: failed, exit 1"
has "$out" "haicc: Refused, nothing run." "said on stderr: refused"
has "$out" "no protocol: crud (" "and why"
out=$(haicc . boot/deploy 2>&1); is $? 1 "what an action needs and is not given: exit 1"
has "$out" "missing argument: target" "said: missing argument: target"
out=$(haicc . haicc/mrepos --flags nope 2>&1); is $? 1 "a flag there is none of: exit 1"
has "$out" "Not run: its flags." "said: not run"
# --flags help on a command: explained where it would run, not run
out=$(haicc . boot/deploy rt "$HAICC_ORG/base-package-runtime" --flags help 2>&1); is $? 0 "--flags help on a command at the boot mrepo: answered, exit 0"
has "$out" "boot/deploy rt $HAICC_ORG/base-package-runtime: A child mrepo built" "the command as understood, what it does"
has "$out" "Taken here, now." "the door's answer here and now"
has "$out" "Where: rt, in main of local/boot, no service; nothing there." "where it stands: the boot mrepo, no service; nothing there yet"
has "$out" "Offered here: boot (deploy, redeploy, teardown)" "what is offered there, by name, grouped by protocol"
has "$out" "To read more: info/get $HAICC_ORG/base-package-boot/deploy" "where to read more, a command to copy"
[ -d "$W/mrepos/local/rt" ] && no "the command not run" "rt deployed" || ok "the command not run: nothing deployed"
# --flags feedback on a command: recorded where it would run, not run; read back
out=$(haicc . boot/deploy rt "$HAICC_ORG/base-package-runtime" --flags feedback the deploy should say how long it took 2>&1); is $? 0 "--flags feedback on a command at the boot mrepo: recorded, exit 0"
has "$out" "Feedback on boot/deploy rt $HAICC_ORG/base-package-runtime recorded: request " "said in words: the command as written, its request"
fed=$(printf '%s\n' "$out" | sed -n 's/.*recorded: request \([0-9]*\)\..*/\1/p')
has "$out" "To read it back: haici/read ." "and how to read it back"
[ -d "$W/mrepos/local/rt" ] && no "the command not run" "rt deployed" || ok "the command not run: nothing deployed"
out=$(haicc . haici/read . 2>&1); is $? 0 "haicc . haici/read ."
has "$out" "1 feedback recorded here, newest first:" "read back: one recorded"
has "$out" ": boot/deploy rt $HAICC_ORG/base-package-runtime: the deploy should say how long it took" "its request, the command, the text"

# 5. a child deployed from the runtime package, on its own
out=$(haicc . boot/deploy rt "$HAICC_ORG/base-package-runtime" 2>&1); is $? 0 "haicc . boot/deploy rt $HAICC_ORG/base-package-runtime"
has "$out" "Deployed rt as local/rt, from $HAICC_ORG/base-package-runtime." "what it says: deployed, its position, its unique URI, its package"
has "$out" "Its commission is done." "its commission waited for"
has "$out" "Its service is started." "its service as its commission left it"
[ -d "$W/mrepos/local/rt/.git" ] && ok "placed by its unique URI: mrepos/local/rt" || no "placed by its unique URI"
is "$(running | wc -l | tr -d ' ')" 3 "three runtimes running"
out=$(haicc . haicc/mrepos local/rt); has "$out" "local/rt at rt, from $HAICC_ORG/base-package-runtime, running." "in the install's registry, running"
out=$(haicc . boot/deploy rt "$HAICC_ORG/base-package-runtime"); is $? 0 "deployed again: a repeat, exit 0"
has "$out" "rt is deployed already, as local/rt" "said: deployed already, nothing done"
# help at a URI, no command: the position described
out=$(haicc . help rt 2>&1); is $? 0 "haicc . help rt: the position described, exit 0"
has "$out" "Where: rt, in main of local/boot, no service; a link to local/rt." "a link, where it leads"
has "$out" "- boot/teardown: " "each action offered there a line"
out=$(haicc . help nowhere 2>&1); has "$out" "Where: nowhere, in main of local/boot, no service; nothing there." "a position with nothing there, described"
out=$(haicc . help rt/x 2>&1); has "$out" "Where: rt/x, in main of local/boot, no service; rt is a link to local/rt." "through a link: said, not read across"
has "$out" "To ask there: haicc rt help x" "the command to ask there"
out=$(haicc rt help . 2>&1); has "$out" "Where: ., in main of local/rt, its service started; the root of main." "sent on: the child's root, its unique URI, its service started"
out=$(haicc . help/annotate "done/*[@offset=$fed]" --flags layer=request 2>&1); has "$out" "Where: done/*[@offset=$fed], in request of local/boot, no service; a record of done." "the request layer by its flag: a request's record, read as the command would"

# 6. commands at its position: sent on, answered there
out=$(haicc rt runtime/run . "packages/$HAICC_ORG/base-package-runtime/test/validate-in-situ" 2>&1); is $? 0 "haicc rt runtime/run . .../test/validate-in-situ"
has "$out" "Passed: /test/validate-in-situ of $HAICC_ORG/base-package-runtime, 3 units." "its validation tests, run in it: passed"
has "$out" "/test/types: passed" "its types among them"
out=$(haicc rt info/get); is $? 0 "haicc rt info/get"
has "$out" ".: The mrepo runtime: the engine every mrepo runs on." "its info: what the page asked for is, said"
has "$out" "Attached: base-package-runtime (avro/string)" "its page attached, a text, shown below its line"
out=$(haicc rt service/start); has "$out" "The service was started already: nothing moved." "haicc rt service/start: a repeat, said"
out=$(haicc rt service/shutdown --flags help 2>&1); is $? 0 "--flags help through a child: sent on with its words, answered there"
has "$out" "Refused here: not now: service shutdown (the service is started)." "the child's door, its service state read there"
has "$(haicc rt service/start)" "The service was started already" "the command not run: its service still started"
out=$(haicc rt service/stop --flags feedback stopping should say what it closes 2>&1); is $? 0 "--flags feedback through a child: sent on, recorded there"
has "$out" "Feedback on service/stop . recorded: request " "said in words, as the child said it"
out=$(haicc rt haici/feedback . "the stop should say how to start again" service/stop 2>&1); is $? 0 "haici/feedback asked directly, through a child"
has "$out" "Feedback on service/stop . recorded: request " "said in words: the command at the URI given"
has "$(haicc rt service/start)" "The service was started already" "neither run: its service still started"
out=$(haicc rt haici/read . 2>&1); is $? 0 "haicc rt haici/read ."
has "$out" "2 feedback recorded here, newest first:" "read back there: both, its own request log's"
has "$out" ": service/stop .: the stop should say how to start again" "the direct form's, its command and its text"
has "$out" ": service/stop .: stopping should say what it closes" "the flag's"
out=$(haicc --request rt service/stop); is $? 0 "haicc --request: the whole request"
has "$out" '"status": "done"' "returned done"
has "$out" '"mrepo": "local/rt"' "sent on: where its subrequest went, its mrepo"
out=$(haicc rt nope/x 2>&1); is $? 1 "refused there: exit 1 here"
has "$out" "no protocol: nope (" "said, as the child said it"
out=$(haicc rt service/start); has "$out" "The service is started: its state is started." "started again"
out=$(haicc --raw . haicc/mrepos | wc -l | tr -d ' '); is "$out" 1 "haicc --raw: the record as stored, one line"

# 7. torn down: the child, then the machine level
out=$(haicc . boot/teardown rt); is $? 0 "haicc . boot/teardown rt"
has "$out" "Torn down rt (local/rt): its runtime stopped" "said: its runtime stopped, its folder removed"
[ ! -e "$W/mrepos/local/rt" ] && ok "its folder gone" || no "its folder gone"
out=$(haicc boot/deploy 2>&1); is $? 0 "the boot again"
has "$out" "local/boot is built already" "there already: kept"
out=$(haicc boot/teardown 2>&1); is $? 0 "haicc boot/teardown"
has "$out" "Torn down the install at $W: 2 runtimes stopped;" "said: the install torn down, its runtimes stopped (the boot mrepo's, the schema registry's)"
is "$(running | wc -l | tr -d ' ')" 0 "no process of the install left"
[ ! -e "$W/mrepos" ] && [ ! -e "$W/packages" ] && ok "the mrepos and the package store removed" || no "the mrepos and the package store removed"
out=$(haicc boot/teardown 2>/dev/null); is $? 0 "torn down twice: a repeat, exit 0"
has "$out" "Nothing to tear down at $W" "said: nothing there"

if [ "$keep" != yes ]; then
  cleanup; trap - EXIT
  [ -z "$(running)" ] && ok "nothing left running" || no "nothing left running"
  [ ! -e "$T" ] && ok "its folder removed" || no "its folder removed"
fi
echo "# checks = $((n - failed))/$n pass"
if [ "$failed" -eq 0 ]; then echo "# ok"; exit 0; else echo "# not ok"; exit 1; fi
