#!/usr/bin/env bash
# This script cleans up the /tmp/zeb_def_ipc_* sockets that are left behind in my /tmp directory.
# Having successfully completed our liberation of /tmp from the thralls of Apple, our lovely
# directory has become defiled by abandoned unix sockets. After a thorough forensic investigation
# (checking the logs) a new adversary has been identified: Zoom.
#
# For some reason, unlink(2) is an advanced concept in modern enterprise software.
set -eu # we don't know what shell we are in yet, so use posix defaults

# gatekeep the ancient crusty bash installation default installed on macs
if ((BASH_VERSINFO[0] >= 5)); then
  : # good to go!
else
  printf "No nameref support = no run.\nPlease install a bash version that wasn't originally released during the Bush administration.\n" >&2
  exit 69 # NOTE: this is NOT a reference to EX_UNAVAILABLE
fi

# HOUSTON enable the bashims over
set -Eo pipefail

check_environment() {
  if ! command -v rm &> /dev/null; then
    printf "Something has gone horrifically wrong. Please reinstall coreutils.\n" >&2
    exit 127
  fi

  # Could probably also check for gstat here I wrote the fallback before this and im lazy
  if ! command -v stat &> /dev/null; then
    printf "Please install stat so we can identify file's ages.\n" >&2
    exit 127
  fi
}

build_socket_list() {
  local -n _sockets_ref="$1"

  local sock
  local -i mtime
  local -i max_age=3900 # One hour with a bit of grace
  local -i now=$EPOCHSECONDS

  for sock in /tmp/zeb_def_ipc_*; do
    # We additionally verify that it's not a symlink and that its owned by the executing user
    # in case this is used on a multi-user system to be respectful of some people's wishes for a
    # dirty /tmp.
    [[ -S ${sock} && -O ${sock} && ! -L ${sock} ]] || continue
    [[ ${sock##*/} =~ ^zeb_def_ipc_[0-9]+$ ]] || continue

    # We could do an approach that uses lsof or fuser to check if any process currently has the socket open,
    # then check what that process is (looking at you ZoomUpdater), BUT that creates a race condition.
    # What if a socket is created in the time we check and the time we delete??
    # So instead we rely on the fact that the process that creates the sockets we are targeting per its plist
    # thingy, runs at a start interval of 3600 seconds, and only delete sockets older than that.
    # PS: Yes I know TOCTOU still exists but its practically unavoidable here.. So ¯\_(ツ)_/¯

    # Have a fallback approach in case 'stat' calls GNU stat for some reason since ofc its different
    mtime="$(stat -f '%m' -- "$sock" 2> /dev/null ||
      stat -c '%Y' -- "$sock")" || continue

    if ((now - mtime > max_age)); then
      _sockets_ref+=("$sock")
    fi
  done
}

obliterate_stale_sockets() {
  # just annoying that namerefs have been out for over a decade and no shellcheck nameref support!
  # shellcheck disable=SC2178
  local -n _sockets_ref="$1"

  local sock

  for sock in "${_sockets_ref[@]}"; do
    [[ -S ${sock} && -O ${sock} && ! -L ${sock} ]] || continue # Better be safe than sorry!

    printf '\nREMOVING stale socket: %s\n' "$sock"
    rm -f -- "$sock"
  done
}

main() {
  # mute shellcheck because it's been 10 years and it still cannot figure out namerefs
  # shellcheck disable=SC2034
  local -a stale_sockets=()

  check_environment && printf "\nStarting the cleansing process to purify /tmp from the corruption of ZoomUpdater.\n"

  build_socket_list stale_sockets
  obliterate_stale_sockets stale_sockets # Yes we are OBLITERATING them

  printf "\nCleaning complete. Have a fantastic day.\n"
}

# do not run this when being sourced
if ! (return 0 2> /dev/null); then
  main "$@"
fi
