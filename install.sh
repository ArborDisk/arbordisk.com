#!/bin/sh
# Installs arbor, the ArborDisk terminal UI and command line, on Linux.
#
#   curl -fsSL https://arbordisk.com/install.sh | sh
#
# It downloads the newest release from https://github.com/ArborDisk/releases, checks it
# against the SHA256SUMS.txt of that release, and puts one file, arbor, in /usr/local/bin,
# or in ~/.local/bin when you cannot write there. Run it again to upgrade. To uninstall,
# delete that file.
#
# Options (environment variables):
#   ARBOR_INSTALL_DIR  the folder to install to
#   ARBOR_VERSION      a version such as 1.0.0 instead of the newest one
set -eu

RELEASES=https://github.com/ArborDisk/releases/releases

fail() {
  echo "ArborDisk was not installed: $*" >&2
  exit 1
}

have() { command -v "$1" >/dev/null 2>&1; }

# fetch URL FILE
fetch() {
  if have curl; then
    curl -fsSL --proto '=https' --retry 3 -o "$2" "$1"
  else
    wget -q -O "$2" "$1"
  fi
}

# The newest version, from the address that the "latest" page leads to.
newest() {
  if have curl; then
    curl -fsSLI --proto '=https' --retry 3 -o /dev/null -w '%{url_effective}' "$RELEASES/latest"
  else
    wget -q -S --spider "$RELEASES/latest" 2>&1 | sed -n 's/^ *[Ll]ocation: *//p' | tail -n 1
  fi | sed -n 's|.*/tag/v\([0-9][0-9.]*\).*|\1|p'
}

check_system() {
  case $(uname -s) in
    Linux) ;;
    Darwin) fail "this script is for Linux. On macOS, run: brew install arbordisk/tap/arbor, or see https://arbordisk.com/docs.html#install-mac" ;;
    *) fail "there is no build for $(uname -s). See https://arbordisk.com/docs.html#install" ;;
  esac
  case $(uname -m) in
    x86_64 | amd64) arch=x86_64 ;;
    aarch64 | arm64) arch=aarch64 ;;
    *) fail "there is no build for $(uname -m) processors, only for x86_64 and aarch64." ;;
  esac
  # "glibc 2.36"; nothing on systems with another C library, such as Alpine.
  libc=$(getconf GNU_LIBC_VERSION 2>/dev/null || true)
  case $libc in
    "glibc "*) ;;
    *) fail "this system does not use glibc (Alpine, for example). You need glibc 2.28 or newer." ;;
  esac
  minor=${libc#glibc 2.}
  minor=${minor%%[!0-9]*}
  case $libc in
    "glibc 2."*) [ "${minor:-0}" -ge 28 ] || fail "this system has $libc. You need glibc 2.28 or newer, for example Debian 10, Ubuntu 20.04 or RHEL 8." ;;
  esac
  have curl || have wget || fail "install curl or wget first."
  have sha256sum || fail "sha256sum is missing, so the download cannot be checked."
  have tar || fail "install tar first."
  have gzip || fail "install gzip first."
}

pick_folder() {
  if [ -n "${ARBOR_INSTALL_DIR:-}" ]; then
    dir=$ARBOR_INSTALL_DIR
  elif [ -d /usr/local/bin ] && [ -w /usr/local/bin ]; then
    dir=/usr/local/bin
  else
    dir=${HOME:?}/.local/bin
  fi
  mkdir -p "$dir" || fail "cannot create $dir."
  [ -w "$dir" ] || fail "you cannot write to $dir. Set ARBOR_INSTALL_DIR to another folder."
}

main() {
  check_system
  pick_folder
  version=${ARBOR_VERSION:-}
  version=${version#v}
  [ -n "$version" ] || version=$(newest) || true
  [ -n "$version" ] || fail "could not find the newest version. Check your connection, or see $RELEASES"

  tmp=$(mktemp -d)
  new=
  trap 'rm -rf "$tmp"; [ -z "$new" ] || rm -f "$new"' EXIT
  trap 'exit 1' HUP INT TERM

  file=arbor-v$version-linux-$arch.tar.gz
  echo "Downloading ArborDisk $version for $arch..."
  fetch "$RELEASES/download/v$version/$file" "$tmp/$file" || fail "could not download $file."
  fetch "$RELEASES/download/v$version/SHA256SUMS.txt" "$tmp/sums" || fail "could not download the checksums."
  want=$(awk -v f="$file" '$2 == f || $2 == "*" f { print $1 }' "$tmp/sums")
  [ -n "$want" ] || fail "$file is not in the list of checksums."
  got=$(sha256sum "$tmp/$file" | cut -d ' ' -f 1)
  [ "$want" = "$got" ] || fail "the download does not match its checksum. Nothing was changed. Try again later."

  tar -xzf "$tmp/$file" -C "$tmp" || fail "could not unpack $file."
  [ -f "$tmp/arbor" ] || fail "$file does not hold arbor."
  # Copied next to the old file, then moved over it, so a running arbor is not disturbed
  # and a full disk leaves the old version in place.
  new=$dir/.arbor-install-$$
  cp "$tmp/arbor" "$new" || fail "could not write to $dir."
  chmod 755 "$new"
  "$new" --version >/dev/null 2>&1 || fail "the program does not start on this system."
  mv -f "$new" "$dir/arbor"
  new=

  echo "Installed $dir/arbor"
  case ":$PATH:" in
    *":$dir:"*) echo "Start it with: arbor --tui" ;;
    *) echo "Start it with: $dir/arbor --tui (add $dir to your PATH to type only arbor)" ;;
  esac
}

# Called last, so a download that was cut short runs nothing.
main
