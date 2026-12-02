#!/usr/bin/env bash
# Build the tactical QEMU for the Hawaii passthrough work (plan/0010, call/0021).
#
# The base is the pinned upstream release tarball: fetched, verified against MANIFEST.tsv, unpacked
# into a scratch git repository and patched with `git am`, one commit per file in series/. QEMU is
# configured for the one target the rig uses, installed under build/ so the binary finds its own data
# files, and every patch, the tarball and the artifact are recorded in MANIFEST.tsv. Nothing here
# touches /boot, the system's packages, or the host's QEMU.
#
# Usage: build.sh            build the patched binary and record the digests
#        build.sh --par      the same with no patch applied, installed under build-par/
#        build.sh --check    the artifact matches the digest MANIFEST.tsv records
#        build.sh --test     compile and run the decision-table test against the patched source
#        OUT=DIR build.sh    the same, installed under DIR; MANIFEST.tsv stays as recorded (plan/0011)
set -euo pipefail
HERE=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
cd "$HERE"
VERSION=11.1.3
TARBALL=qemu-$VERSION.tar.xz
URL=https://download.qemu.org/$TARBALL
WORK=$HERE/work
JOBS=${JOBS:-$(nproc)}
MANIFEST=$HERE/MANIFEST.tsv

MODE=build
case "${1:-}" in
  --par) MODE=par ;;
  --check) MODE=check ;;
  --test) MODE=test ;;
  "") ;;
  *) printf 'unknown argument: %s\n' "$1" >&2; exit 2 ;;
esac

sha() { sha256sum "$1" | cut -d' ' -f1; }
recorded() { awk -F'\t' -v kind="$1" -v name="$2" '$1 == kind && $2 == name { print $3; exit }' "$MANIFEST"; }

if [ "$MODE" = check ]; then
  want=$(recorded artifact build/bin/qemu-system-x86_64)
  got=$(sha "$HERE/build/bin/qemu-system-x86_64")
  if [ "$want" = "$got" ]; then
    printf 'ok: build/bin/qemu-system-x86_64 %s\n' "$got"
    exit 0
  fi
  printf 'artifact digest mismatch: recorded %s, present %s\n' "${want:-none}" "$got" >&2
  exit 1
fi

# Fetch, verify, extract and patch the source. `--test` uses it when the scratch tree is absent, so a
# fresh worktree can run the decision test without a full build.
prepare_source() {
  mkdir -p "$WORK/dl"
  if [ ! -f "$WORK/dl/$TARBALL" ]; then
    curl -fsSL -o "$WORK/dl/$TARBALL" "$URL"
  fi
  want=$(recorded tarball "$TARBALL")
  got=$(sha "$WORK/dl/$TARBALL")
  if [ -n "$want" ] && [ "$want" != "$got" ]; then
    printf 'tarball digest mismatch: recorded %s, got %s\n' "$want" "$got" >&2
    exit 1
  fi
  printf 'tarball %s %s\n' "$TARBALL" "$got"
  rm -rf "$WORK/src"
  mkdir -p "$WORK/src"
  tar -xJf "$WORK/dl/$TARBALL" -C "$WORK/src" --strip-components=1
  git -C "$WORK/src" init -q
  git -C "$WORK/src" add -A
  git -C "$WORK/src" -c user.name=builder -c user.email=builder@localhost commit -qm "qemu $VERSION"
  if [ "$MODE" != par ]; then
    for p in "$HERE"/series/*.patch; do
      git -C "$WORK/src" -c user.name=builder -c user.email=builder@localhost am -q "$p"
    done
  fi
}

if [ "$MODE" = test ]; then
  [ -f "$WORK/src/hw/vfio/vfio-radeon-reset.h" ] || prepare_source
  cc -std=c11 -Wall -Wextra -Werror -I "$WORK/src" -I "$WORK/src/include" \
     -o "$WORK/test-reset-decide" "$HERE/tests/test-reset-decide.c"
  "$WORK/test-reset-decide"
  exit 0
fi

prepare_source

out=${OUT:-$HERE/build}
[ "$MODE" = par ] && out=$HERE/build-par
rm -rf "$WORK/build" "$out"
mkdir -p "$WORK/build"
(
  cd "$WORK/build"
  "$WORK/src/configure" \
    --prefix="$out" \
    --target-list=x86_64-softmmu \
    --enable-kvm \
    --with-pkgversion=plan0010 \
    --disable-docs --disable-tools --disable-guest-agent --disable-werror \
    --disable-gtk --disable-sdl --disable-opengl --disable-virglrenderer --disable-spice \
    --disable-libusb --disable-usb-redir --disable-rbd --disable-libnfs --disable-libssh \
    --disable-vde --disable-xen
)
ninja -C "$WORK/build" -j "$JOBS"
ninja -C "$WORK/build" install
"$out/bin/qemu-system-x86_64" --version | head -1

if [ "$MODE" = build ] && [ "$out" = $HERE/build ]; then
  {
    printf 'kind\tname\tsha256\tnote\n'
    printf 'tarball\t%s\t%s\t%s\n' "$TARBALL" "$(sha "$WORK/dl/$TARBALL")" "$URL"
    for p in "$HERE"/series/*.patch; do
      printf 'patch\t%s\t%s\t%s\n' "${p##*/}" "$(sha "$p")" \
        "$(sed -n 's/^Subject: \[PATCH[^]]*\] //p' "$p" | head -1)"
    done
    printf 'artifact\tbuild/bin/qemu-system-x86_64\t%s\t%s\n' \
      "$(sha "$out/bin/qemu-system-x86_64")" "$("$out/bin/qemu-system-x86_64" --version | head -1)"
  } > "$MANIFEST"
  printf 'recorded %s\n' "$HERE/MANIFEST.tsv"
fi
