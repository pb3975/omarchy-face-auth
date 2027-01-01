#!/bin/bash

# Tests for the build folder check in scripts/omarchy-setup-security-face.
#
# They run a copy of the command up to the first makepkg call, which is a stub
# that fails on purpose. Its /etc and /usr/share paths point at a throwaway
# directory and the sudo stub refuses everything, so no test can reach a build,
# an install, an enrollment or the real PAM configuration.

set -euo pipefail

repo_root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)

work=$(realpath -- "$(mktemp -d)")
trap 'rm -rf -- "${work:?}"' EXIT
command="$work/omarchy-setup-security-face"
calls="$work/calls"

mkdir -p "$work/bin" "$work/usr/share/omarchy-face-auth/howdy-next"
touch "$work/usr/share/omarchy-face-auth/howdy-next/"{PKGBUILD,polkit-camera.conf}
sed -e "s|/etc/|$work/etc/|g" -e "s|/usr/share/|$work/usr/share/|g" \
  "$repo_root/scripts/omarchy-setup-security-face" >"$command"

stub() { printf '#!/bin/bash\n%s\n' "$2" >"$work/bin/$1"; }
stub v4l2-ctl 'exit 0'
stub omarchy-hw-ir-camera 'echo /dev/video-test'
stub sudo "echo sudo >>'$calls'; exit 1"
stub makepkg "echo makepkg >>'$calls'; exit 1"
# The test directory usually sits in /tmp, which is itself writable by others.
# Report every folder outside it as private, so only the cases below decide.
stub stat "if [[ \${*: -1} == '$work'/* ]]; then exec $(command -v stat) \"\$@\"; else echo 755; fi"
chmod +x "$work"/bin/*

failures=0
fail() {
  echo "  not ok: $*" >&2
  sed 's/^/    /' "$work/output" >&2
  failures=$((failures + 1))
}

# Every run ends in failure: either the check stops it or the makepkg stub does.
run_setup() {
  : >"$calls"
  if PATH="$work/bin:$PATH" HOME="$home" XDG_CACHE_HOME="${1:-}" \
    bash "$command" >"$work/output" 2>&1; then
    fail "setup went past the makepkg stub"
  fi
  ! grep -q sudo "$calls" || fail "setup called sudo"
}

expect_build() {
  grep -q makepkg "$calls" || fail "the build did not start"
}

expect_refused() {
  ! grep -q makepkg "$calls" || fail "the build started"
  grep -qxF -- "$1" "$work/output" || fail "$1 was not listed"
}

# Each case gets its own home folder.
new_home() {
  echo "$1"
  home=$(mktemp -d "$work/home.XXXXXX")
  chmod 755 "$home"
}

new_home "builds when the cache folder does not exist yet"
run_setup
expect_build
[[ $(stat -c %a "$home/.cache") == 700 ]] || fail "the new cache folder is not private"

new_home "builds in an existing folder that only the user can write to"
mkdir -m 755 "$home/.cache"
run_setup
expect_build

new_home "refuses a group-writable cache folder and leaves its mode alone"
mkdir -m 775 "$home/.cache"
run_setup
expect_refused "$home/.cache"
[[ $(stat -c %a "$home/.cache") == 775 ]] || fail "the folder mode changed"

new_home "refuses a writable folder above the cache folder"
mkdir -m 700 "$home/.cache"
chmod 757 "$home"
run_setup
expect_refused "$home"

new_home "checks the real folder behind a symlink"
mkdir -m 775 "$home/shared"
mkdir -m 700 "$home/shared/cache"
ln -s shared/cache "$home/.cache"
run_setup
expect_refused "$home/shared"

new_home "uses XDG_CACHE_HOME when it is set"
mkdir -m 775 "$home/.cache"
run_setup "$home/private"
expect_build

if ((failures > 0)); then
  echo "$failures check(s) failed" >&2
  exit 1
fi
echo "All build folder tests passed"
