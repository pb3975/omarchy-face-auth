#!/bin/bash

# Regression tests for scripts/omarchy-remove-security-face.
#
# They run a copy of the command whose /etc/pam.d paths point at a throwaway
# directory, with sudo, omarchy-pkg-drop and systemctl replaced by stubs, so
# nothing here needs root or touches the real PAM configuration. All PAM files
# below are synthetic.

set -euo pipefail

repo_root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
source_command="$repo_root/scripts/omarchy-remove-security-face"

work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT

readonly gate='auth      [success=1 default=ignore] pam_exec.so quiet /usr/bin/omarchy-hw-laptop-closed'
readonly face='auth      sufficient pam_howdy.so'
readonly fingerprint='auth      sufficient pam_fprintd.so'
readonly password='auth      include   system-auth'

failures=0
fail() {
  echo "  not ok: $*" >&2
  failures=$((failures + 1))
}

# Start each case from an empty pam.d, an empty call log and a fresh copy of
# the command.
new_case() {
  echo "$1"
  root="$work/case"
  pam_dir="$root/pam.d"
  calls="$root/calls"
  command="$root/omarchy-remove-security-face"

  rm -rf -- "$root"
  mkdir -p "$pam_dir" "$root/bin"
  : >"$calls"

  sed "s|/etc/pam\.d|$pam_dir|g" "$source_command" >"$command"

  printf '#!/bin/bash\nexec "$@"\n' >"$root/bin/sudo"
  printf '#!/bin/bash\necho "omarchy-pkg-drop $*" >>"%s"\n' "$calls" >"$root/bin/omarchy-pkg-drop"
  printf '#!/bin/bash\necho "systemctl $*" >>"%s"\n' "$calls" >"$root/bin/systemctl"
  chmod +x "$root"/bin/*
}

run_command() {
  status=0
  PATH="$root/bin:$PATH" bash "$command" >"$root/output" 2>&1 || status=$?
}

expect_status() {
  [[ $status -eq $1 ]] && return 0
  fail "expected exit status $1, got $status"
  sed 's/^/    /' "$root/output" >&2
}

expect_file() {
  local file="$1"
  shift
  diff -u --label expected --label actual <(printf '%s\n' "$@") "$pam_dir/$file" >&2 ||
    fail "$file does not have the expected content"
}

expect_dropped() {
  grep -qx 'omarchy-pkg-drop howdy-next' "$calls" || fail "howdy-next was not dropped"
}

expect_not_dropped() {
  ! grep -q 'omarchy-pkg-drop' "$calls" || fail "howdy-next was dropped"
}

new_case "removes face auth from sudo, polkit and the lock screen"
printf '%s\n' "$gate" "$face" "$password" >"$pam_dir/sudo"
printf '%s\n' "$gate" "$face" "$password" >"$pam_dir/polkit-1"
printf '%s\n' "$gate" "$face" >"$pam_dir/omarchy-lock-face"
chmod 640 "$pam_dir/sudo"
run_command
expect_status 0
expect_file sudo "$password"
expect_file polkit-1 "$password"
[[ ! -e $pam_dir/omarchy-lock-face ]] || fail "omarchy-lock-face was left behind"
[[ $(stat -c %a "$pam_dir/sudo") == 640 ]] || fail "the mode of sudo changed"
[[ -z $(find "$pam_dir" -name '.*.face-auth.*') ]] || fail "a temporary PAM file was left behind"
expect_dropped

new_case "keeps the clamshell gate that belongs to fingerprint"
printf '%s\n' "$gate" "$face" "$gate" "$fingerprint" "$password" >"$pam_dir/sudo"
run_command
expect_status 0
expect_file sudo "$gate" "$fingerprint" "$password"
expect_dropped

new_case "leaves PAM files without face auth unchanged"
printf '%s\n' "$gate" "$fingerprint" "$password" >"$pam_dir/sudo"
run_command
expect_status 0
expect_file sudo "$gate" "$fingerprint" "$password"
expect_dropped

new_case "keeps howdy-next while another PAM file still uses it"
printf '%s\n' "$gate" "$face" "$password" >"$pam_dir/sudo"
printf '%s\n' "$face" "$password" >"$pam_dir/other-service"
run_command
expect_status 1
expect_file sudo "$password"
expect_file other-service "$face" "$password"
grep -qF "$pam_dir/other-service" "$root/output" || fail "the remaining file was not reported"
expect_not_dropped

if ((failures > 0)); then
  echo "$failures check(s) failed" >&2
  exit 1
fi
echo "All removal tests passed"
