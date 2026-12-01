#!/bin/sh
# Rings deployed in an install made from scratch, their validation tests
# run where they run, then all torn down (base-docs-hdlc, "Validation":
# a ring deployed by boot from outside it). From the installer and the
# sources folder given (made for the test: the rings' packages and what
# the install needs to come up), in a temporary folder, removed after. It
# leaves nothing running.
#   SOURCES=<folder> sh test/ring.sh <input>:<package>,... ...
#     each argument a ring: the package that defines its mrepo, then the
#     packages of its list; the boot component and the schema registry
#     are tested where the boot puts them (`.`, `avro-registry`: fixtures,
#     fixed positions), any other deployed from the boot mrepo
#     (`ring-<n>`); in each, every package of its list has its
#     `validate-in-situ` set run in place
#   LOG         a folder each in-situ run's output is kept in (optional)
# Nothing is skipped: no sources, or a part of them missing, fails. One
# line a check (ok, not ok), the count last; exit 0 passed, 1 failed.
set -u
here=$(cd "$(dirname "$0")" && pwd)
pkg=$(cd "$here/.." && pwd)
HAICC_HOME=$pkg . "$pkg/bin/haicc-lib.sh"   # the pins, this machine's Bare chosen

n=0; failed=0
ok () { n=$((n + 1)); echo "ok $n - $1"; }
no () { n=$((n + 1)); failed=$((failed + 1)); echo "not ok $n - $1"; [ -z "${2:-}" ] || echo "  # $2"; }
has () { case "$1" in *"$2"*) ok "$3" ;; *) no "$3" "got: $1; expected in it: $2" ;; esac; }
end () { echo "# checks = $((n - failed))/$n pass"; if [ "$failed" -eq 0 ] && [ "$n" -gt 0 ]; then echo "# ok"; exit 0; else echo "# not ok"; exit 1; fi; }

[ $# -gt 0 ] || { no "rings given" "usage: SOURCES=<folder> sh test/ring.sh <input>:<package>,..."; end; }
missing=
for f in "$HAICC_ORG/$APP_PACKAGE.bundle" "$HAICC_ORG/base-component-boot.bundle" "$HAICC_ORG/manifest.json" "$BARE_FILE"; do
  [ -f "${SOURCES:-/nonexistent}/$f" ] || missing="$missing $f"
done
[ -z "$missing" ] && ok "the sources there: the app, the boot, Bare" || { no "the sources there" "missing in ${SOURCES:-(no SOURCES)}:$missing"; end; }
SOURCES=$(cd "$SOURCES" && pwd)
LOG=${LOG:-}
[ -z "$LOG" ] || mkdir -p "$LOG"

T=$(mktemp -d "${TMPDIR:-/tmp}/haicc-ring.XXXXXX")
running () { pgrep -f -- "[/]bin/bare $T/" 2>/dev/null; }
cleanup () {
  for pid in $(running); do kill "$pid" 2>/dev/null; done
  i=0; while [ -n "$(running)" ] && [ "$i" -lt 100 ]; do sleep 0.1 2>/dev/null || sleep 1; i=$((i + 1)); done
  for pid in $(running); do kill -9 "$pid" 2>/dev/null; done
  case "$T" in */haicc-ring.*) rm -rf "$T" ;; esac
}
trap cleanup EXIT
trap 'exit 130' INT TERM

# 1. installed from the sources given, booted
sh "$pkg/haicc-install.sh" --home="$T/home" --bin="$T/bin" >/dev/null 2>&1 && ok "installed" || no "installed"
PATH=$T/bin:$PATH; export PATH
unset HAICC_HOME HAICC_WORK HAICC_REQUEST HAICC_RAW 2>/dev/null
HAICC_TIMEOUT=180; export HAICC_TIMEOUT
haicc sources link "$SOURCES" >/dev/null && ok "the sources linked" || no "the sources linked"
out=$(haicc prereq 2>&1) && ok "haicc prereq" || no "haicc prereq" "$out"
out=$(haicc boot/deploy 2>&1) && ok "haicc boot/deploy" || { no "haicc boot/deploy" "$(printf '%s\n' "$out" | tail -n 3)"; end; }

# 2. each ring where it runs, its packages' validation tests run there
k=0; deployed=
for ring in "$@"; do
  input=${ring%%:*}; list=$(printf '%s' "${ring#*:}" | tr ',' ' ')
  case "$input" in
    "$HAICC_ORG/base-component-boot") at=. ;;
    "$HAICC_ORG/base-component-avro-registry") at=avro-registry ;;
    *) k=$((k + 1)); at=ring-$k
       out=$(haicc . boot/deploy "$at" "$input" 2>&1) && ok "$input deployed at $at" || { no "$input deployed at $at" "$(printf '%s\n' "$out" | tail -n 3)"; continue; }
       deployed="$deployed $at" ;;
  esac
  for p in $list; do
    out=$(haicc "$at" runtime/run . "packages/$p/test/validate-in-situ" 2>&1); rc=$?
    [ -z "$LOG" ] || printf '%s\n' "$out" > "$LOG/$(printf '%s' "$at-$p" | tr '/.' '__').txt"
    if [ "$rc" -eq 0 ]; then has "$out" "Passed: /test/validate-in-situ" "$p, in $input's mrepo ($at): its validation tests"
    else no "$p, in $input's mrepo ($at): its validation tests" "$(printf '%s\n' "$out" | tail -n 5)"; fi
  done
done

# 3. torn down
for at in $deployed; do out=$(haicc . boot/teardown "$at" 2>&1) && ok "$at torn down" || no "$at torn down" "$out"; done
out=$(haicc boot/teardown 2>&1) && ok "the install torn down" || no "the install torn down" "$out"
left=$(running | wc -l | tr -d ' ')
[ "$left" = 0 ] && ok "nothing left running after the teardown" || no "nothing left running after the teardown" "$left processes of the install still running"
cleanup; trap - EXIT
[ ! -e "$T" ] && ok "its folder removed" || no "its folder removed"
end
