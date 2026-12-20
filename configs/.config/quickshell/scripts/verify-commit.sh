#!/usr/bin/env bash
# verify-commit.sh - is a revision signed with one of the trusted keys?
#   verify-commit.sh <clone> <revision> [allowed_signers file; default: the one next to this script]
# Prints key=value lines and exits 0 only for "good" and "off":
#   signature=good        signed (SSH) with a key of the list; signer=<name> <key fingerprint>
#   signature=unsigned    no signature
#   signature=untrusted   another key, a signature that does not match the content, or not an SSH signature
#   signature=error       it cannot be checked (no ssh-keygen, no list, unknown revision); reason=<why>
#   signature=off         the list has no key (a fork that does not sign): nothing to check against
# A signed commit covers its files and, through the parents' hashes, everything before it. The list and the
# verifier are given here on the command line: the clone's own git configuration cannot change them, and OpenPGP
# signatures are refused (git would take any key of the user's keyring).
export LC_ALL=C GIT_NO_REPLACE_OBJECTS=1
dir=${1:?clone} rev=${2:?revision} list=${3:-$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/allowed_signers}
fail() { echo "signature=error"; echo "reason=$1"; exit 1; }

[[ -f $list && -r $list ]] || fail "the list of keys cannot be read: $list"
grep -qE '^[^#[:space:]]' "$list" || { echo "signature=off"; exit 0; }
command -v ssh-keygen >/dev/null 2>&1 || fail "ssh-keygen is missing (package openssh)"
case $list in /*) ;; *) list=$PWD/$list ;; esac
sha=$(git -C "$dir" rev-parse --verify -q --end-of-options "$rev^{commit}" 2>/dev/null) || fail "unknown revision"
out=$(git -C "$dir" -c gpg.ssh.allowedSignersFile="$list" -c gpg.ssh.program=ssh-keygen -c gpg.ssh.revocationFile= \
          -c gpg.program=false -c gpg.openpgp.program=false -c gpg.x509.program=false -c log.showSignature=false \
          log -1 --no-color --format='%G?%n%GF%n%GS' "$sha" 2>/dev/null) || fail "git could not read the commit"
{ read -r state; read -r key; read -r name; } <<<"$out"
case $state in
    G) [[ $key == SHA256:* ]] || { echo "signature=untrusted"; exit 1; }
       echo "signature=good"; echo "signer=$name $key" ;;
    N) # git also says N when it could not run the verifier on a signature that is there
       if git -C "$dir" cat-file commit "$sha" | sed '/^$/q' | grep -q '^gpgsig'; then echo "signature=untrusted"
       else echo "signature=unsigned"; fi
       exit 1 ;;
    *) echo "signature=untrusted"; exit 1 ;;
esac
