#!/usr/bin/env bash
# update-run.sh - the "Update now" / "Clone" button of Settings > Update (settings/PageUpdate.qml).
#   update-run.sh <clone> <url> <branch> [revision] [allowed_signers file]
# Moves the clone to exactly the revision the check listed (or the branch's current one, without a revision) and runs
# its installer, configs only. Nothing of a new revision is checked out or run before its signature is verified with
# the keys of the INSTALLED shell (verify-commit.sh): an update cannot bring its own.
set -u
export GIT_TERMINAL_PROMPT=0 GIT_NO_REPLACE_OBJECTS=1
# in a function: the installer replaces this very file while it runs, and bash reads a script as it goes
main() {
    local dir=${1:?clone} url=${2:?url} branch=${3:?branch} rev=${4:-} here list out remote
    here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
    list=${5:-$here/allowed_signers}
    # verified <revision>
    verified() {
        out=$(bash "$here/verify-commit.sh" "$dir" "$1" "$list") && { echo "${out//$'\n'/  }"; return 0; }
        echo "update refused: ${out//$'\n'/  }" >&2
        return 1
    }
    if [[ -d $dir/.git ]]; then
        if [[ -z $rev ]]; then
            # the remote the current branch follows, as update-check.sh compares it
            remote=$(git -C "$dir" config "branch.$(git -C "$dir" symbolic-ref --short -q HEAD).remote")
            [[ ${remote:-.} != . ]] || remote=origin
            timeout 60 git -C "$dir" fetch --quiet -- "$remote" "refs/heads/$branch" || return 1
            rev=$(git -C "$dir" rev-parse --verify FETCH_HEAD) || return 1
        fi
        # from here on the full hash: what is verified is what is merged
        rev=$(git -C "$dir" rev-parse --verify -q --end-of-options "$rev^{commit}") || { echo "update refused: unknown revision" >&2; return 1; }
        verified "$rev" || return 1
        git -C "$dir" merge --ff-only "$rev" || return 1
    else
        # --no-checkout: the files appear only once the revision is known to be good
        git clone --quiet --no-checkout --branch "$branch" -- "$url" "$dir" || return 1
        if ! verified HEAD; then echo "nothing of $dir was installed; delete it before trying again" >&2; return 1; fi
        git -C "$dir" reset --hard --quiet HEAD || return 1
    fi
    cd "$dir" && bash scripts/install.sh --yes --no-deps --no-color --no-clear
}
main "$@"
exit
