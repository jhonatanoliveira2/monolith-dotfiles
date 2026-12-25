#!/usr/bin/env bash
# install.sh - MONOLITH Dotfiles installer (entry point).
#
# Flow: language -> pre-flight -> dependency report -> packages -> plan -> backup -> deploy -> verify.
# Nothing in $HOME is touched before the backup succeeds; if deployment fails midway, every file
# already written is rolled back. Running it again is safe (identical files are skipped).
#
# Usage: ./scripts/install.sh [options]      (see --help)
# shellcheck disable=SC2034  # option/config variables are consumed by the sourced libraries
set -Eeuo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MONOLITH_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
export MONOLITH_ROOT
# shellcheck source=lib/common.sh
source "$SCRIPT_DIR/lib/common.sh"
# shellcheck source=lib/i18n.sh
source "$SCRIPT_DIR/lib/i18n.sh"
# shellcheck source=lib/messages.sh
source "$SCRIPT_DIR/lib/messages.sh"
# shellcheck source=lib/ui.sh
source "$SCRIPT_DIR/lib/ui.sh"
# shellcheck source=lib/packages.sh
source "$SCRIPT_DIR/lib/packages.sh"
# shellcheck source=lib/distro.sh
source "$SCRIPT_DIR/lib/distro.sh"
# shellcheck source=lib/nvidia.sh
source "$SCRIPT_DIR/lib/nvidia.sh"
# shellcheck source=lib/default-apps.sh
source "$SCRIPT_DIR/lib/default-apps.sh"

TOTAL_STEPS=7
OPT_LANG="" OPT_YES=0 OPT_DRY=0 OPT_NO_DEPS=0 OPT_OPTIONAL=0 OPT_NO_OPTIONAL=0 OPT_NO_AUR=0
OPT_AUR_HELPER="" OPT_NO_COLOR=0 OPT_NO_CLEAR=0 OPT_FORCE_SYMLINKS=0 OPT_THEME="" OPT_NO_NVIDIA=0

# plan + journal (used for rollback)
declare -a PLAN_NEW=() PLAN_DIFF=() PLAN_SAME=()
declare -a JOURNAL_NEW=() JOURNAL_DIFF=() CREATED_DIRS=() WARNINGS=()
declare -A IS_DIFF=()
BACKUP_DIR="" DEPLOY_STARTED=0 ROLLED_BACK=0 TMP_DIR=""

usage() {
    cat <<USAGE
MONOLITH Dotfiles installer v$MONOLITH_VERSION

Usage: ./scripts/install.sh [options]

  --lang en|pt_BR      choose the interface language (skips the language menu)
  -y, --yes            non-interactive: accept defaults (optional packages included), never prompt
  -n, --dry-run        show what would be done without changing anything
  --no-deps            do not install packages
  --with-optional      install optional packages without asking (packages.txt)
  --no-optional        skip the optional packages
  --no-aur             never use an AUR helper (print the manual commands instead)
  --aur-helper NAME    use this AUR helper (default: paru, then yay)
  --force-symlinks     allow writing through symlinked directories under \$HOME
  --no-nvidia          never install the NVIDIA driver packages (an NVIDIA GPU is detected otherwise)
  --theme default|nothing  the theme (asked otherwise): the default one or the Nothing theme
                       (LED / dot matrix; scripts/nothing-theme.sh); default turns Nothing off if it was on
  --nothing-theme      the same as --theme nothing
  --no-color           disable colours        --no-clear   do not clear the screen
  -h, --help           this help              --version    print the version

Environment: MONOLITH_LANG=en|pt_BR (same as --lang), MONOLITH_TARGET_HOME (deploy somewhere else; tests).
USAGE
}

parse_args() {
    while (( $# )); do
        case $1 in
            --lang) OPT_LANG=${2:?--lang needs a value}; shift 2 ;;
            --lang=*) OPT_LANG=${1#*=}; shift ;;
            -y | --yes) OPT_YES=1; shift ;;
            -n | --dry-run) OPT_DRY=1; shift ;;
            --no-deps) OPT_NO_DEPS=1; shift ;;
            --with-optional) OPT_OPTIONAL=1; shift ;;
            --no-optional) OPT_NO_OPTIONAL=1; shift ;;
            --no-aur) OPT_NO_AUR=1; shift ;;
            --aur-helper) OPT_AUR_HELPER=${2:?}; shift 2 ;;
            --aur-helper=*) OPT_AUR_HELPER=${1#*=}; shift ;;
            --force-symlinks) OPT_FORCE_SYMLINKS=1; shift ;;
            --no-nvidia) OPT_NO_NVIDIA=1; shift ;;
            --nothing-theme) OPT_THEME=nothing; shift ;;
            --theme) OPT_THEME=${2:?--theme needs a value}; shift 2 ;;
            --theme=*) OPT_THEME=${1#*=}; shift ;;
            --no-color) OPT_NO_COLOR=1; shift ;;
            --no-clear) OPT_NO_CLEAR=1; shift ;;
            --version) echo "$MONOLITH_VERSION"; exit 0 ;;
            -h | --help) usage; exit 0 ;;
            *) echo "unknown option: $1" >&2; usage >&2; exit 1 ;;
        esac
    done
}

# ----------------------------------------------------------------------------- helpers
warn_later() { WARNINGS+=("$1"); log WARN "$1"; }

die() {
    local code=${2:-1}
    ui_err "$1"
    log ERROR "$1"
    exit "$code"
}

rollback() {
    (( ROLLED_BACK )) && return 0
    ROLLED_BACK=1
    (( DEPLOY_STARTED )) || return 0
    ui_warn "$(t rollback.start)"
    log WARN "rolling back deployment"
    local rel i
    for rel in ${JOURNAL_NEW[@]+"${JOURNAL_NEW[@]}"}; do
        rm -f -- "$TARGET_HOME/$rel" 2>/dev/null || true
    done
    for rel in ${JOURNAL_DIFF[@]+"${JOURNAL_DIFF[@]}"}; do
        restore_file "$BACKUP_DIR" "$rel" 2>/dev/null || ui_err "$(t rollback.file_failed "$rel")"
    done
    for (( i = ${#CREATED_DIRS[@]} - 1; i >= 0; i-- )); do
        rmdir -- "${CREATED_DIRS[i]}" 2>/dev/null || true
    done
    ui_ok "$(t rollback.done)"
}

on_error() {
    local code=$1 line=$2
    trap - ERR
    log ERROR "unexpected failure (exit $code) at line $line"
    ui_err "$(t common.unexpected "$line")"
    rollback
    ui_dim "$(t common.log_hint "$LOG_FILE")"
    exit "$code"
}

on_exit() {
    local rc=$?
    log INFO "exit code $rc after ${SECONDS}s"
    [[ -n $TMP_DIR && -d $TMP_DIR ]] && rm -rf -- "$TMP_DIR"
    return 0
}

on_signal() {
    trap - INT TERM
    log WARN "interrupted by signal"
    printf '\n'
    ui_warn "$(t common.interrupted)"
    rollback
    exit 130
}

# ----------------------------------------------------------------------------- steps
select_language() {
    local suggested
    suggested=$(detect_system_lang)
    if [[ -n $OPT_LANG ]]; then
        MONOLITH_LANG=$(normalize_lang "$OPT_LANG") || { echo "unsupported language: $OPT_LANG (use en or pt_BR)" >&2; exit 1; }
    elif [[ -n ${MONOLITH_LANG_USER-} ]] && normalize_lang "$MONOLITH_LANG_USER" >/dev/null; then
        MONOLITH_LANG=$(normalize_lang "$MONOLITH_LANG_USER")
    elif (( UI_INTERACTIVE && ! OPT_YES )); then
        MONOLITH_LANG=$(ui_choose_language "$suggested")
    else
        MONOLITH_LANG=$suggested
    fi
    export MONOLITH_LANG
    log INFO "language: $MONOLITH_LANG"
}

nothing_on() { [[ -f $STATE_DIR/nothing-theme/parts ]]; }

# choose_theme: default theme or Nothing theme (both MONOLITH). Asked only in an interactive run without
# --theme; the suggestion is the theme in use. Without asking (--yes), the theme in use stays.
choose_theme() {
    if [[ -n $OPT_THEME ]]; then
        [[ $OPT_THEME == default || $OPT_THEME == nothing ]] || { echo "--theme: default | nothing" >&2; exit 1; }
    elif (( UI_INTERACTIVE && ! OPT_YES )); then
        local def=1 ans
        nothing_on && def=2
        printf '\n'
        ui_panel "$(t theme.title)" "" "  1) $(t theme.default)" "  2) $(t theme.nothing)" ""
        printf '\n'
        while true; do
            printf '    %s?%s %s [1-2] %s(Enter = %s)%s ' "$C_CYAN" "$C_RESET" "$(t theme.ask)" "$C_GRAPH" "$def" "$C_RESET"
            IFS= read -r ans || ans=""
            case ${ans:-$def} in
                1) OPT_THEME=default; break ;;
                2) OPT_THEME=nothing; break ;;
            esac
        done
    fi
    log INFO "theme: ${OPT_THEME:-unchanged} (nothing on: $(nothing_on && echo yes || echo no))"
}

welcome() {
    ui_clear
    ui_banner
    ui_panel "$(t welcome.title)" \
        "" \
        "  $(t welcome.intro)" \
        "" \
        "   1. $(t step.preflight)" \
        "   2. $(t step.deps)" \
        "   3. $(t step.packages)" \
        "   4. $(t step.plan)" \
        "   5. $(t step.backup)" \
        "   6. $(t step.deploy)" \
        "   7. $(t step.verify)" \
        ""
    printf '\n'
    if (( OPT_DRY )); then ui_info "$(t welcome.dry_run)"; fi
    ui_dim "$(t welcome.safe)"
    printf '\n'
}

step_preflight() {
    ui_step 1 "$TOTAL_STEPS" "$(t step.preflight)"
    if (( EUID == 0 )); then die "$(t preflight.no_root)" 4; fi
    if (( BASH_VERSINFO[0] < 4 || (BASH_VERSINFO[0] == 4 && BASH_VERSINFO[1] < 4) )); then
        die "$(t preflight.bash_old "$BASH_VERSION")" 4
    fi
    ui_ok "$(t preflight.user "$(id -un)")"

    # Arch Linux, CachyOS and other pacman distributions share every step (see lib/distro.sh)
    distro_detect
    log INFO "distro: id=$DISTRO_ID name=$DISTRO_NAME"
    case $DISTRO_ID in
        arch) ui_ok "$(t preflight.arch)" ;;
        cachyos) ui_ok "$(t preflight.cachyos)" ;;
        arch-based) ui_ok "$(t preflight.arch_based "$DISTRO_NAME")" ;;
        *)
            warn_later "$(t preflight.not_arch)"
            ui_warn "$(t preflight.not_arch)"
            ;;
    esac

    [[ -d $TARGET_HOME && -w $TARGET_HOME ]] || die "$(t preflight.home_not_writable "$TARGET_HOME")" 4
    [[ $TARGET_HOME != / ]] || die "$(t preflight.home_not_writable "$TARGET_HOME")" 4

    list_managed_files
    if (( ${#MANAGED[@]} == 0 )); then
        ui_err "$(t preflight.no_configs "$MONOLITH_CONFIGS_DIR")"
        ui_dim "$(t preflight.no_configs_hint)"
        exit 2
    fi
    ui_ok "$(t preflight.configs "${#MANAGED[@]}")"
    signature_report

    # refuse to write through symlinked directories unless explicitly allowed
    local rel link
    local -A seen=()
    for rel in "${MANAGED[@]}"; do
        if link=$(symlinked_parent "$rel"); then
            [[ -n ${seen[$link]-} ]] && continue
            seen[$link]=1
            if (( OPT_FORCE_SYMLINKS )); then
                ui_warn "$(t preflight.symlink_allowed "$link")"
            else
                ui_err "$(t preflight.symlink_dir "$link")"
                ui_dim "$(t preflight.symlink_hint)"
                exit 4
            fi
        fi
    done

    if (( ! OPT_DRY )); then
        acquire_lock || die "$(t common.locked)" 1
    fi
    ui_ok "$(t preflight.log "$(short_path "$LOG_FILE")")"
}

# Is this copy of the repository signed (verify-commit.sh)? Checked with the keys of the installed shell; on a first
# installation only the repository's own list is there, so the fingerprint is shown to be compared with the README's.
# Settings > Update refuses what is not signed; here, where you ran the script yourself, it is said and (with a
# wrong signature, when someone is there to answer) asked.
signature_report() {
    local scripts="$MONOLITH_ROOT/configs/.config/quickshell/scripts" out state signer list
    list="$TARGET_HOME/.config/quickshell/scripts/allowed_signers"
    [[ -r $list ]] || list="$scripts/allowed_signers"
    if [[ ! -e $MONOLITH_ROOT/.git ]] || ! command -v git >/dev/null 2>&1; then ui_info "$(t signature.no_git)"; return 0; fi
    out=$(bash "$scripts/verify-commit.sh" "$MONOLITH_ROOT" HEAD "$list" 2>/dev/null) || true
    state=$(sed -n 's/^signature=//p' <<<"$out"); signer=$(sed -n 's/^\(signer\|reason\)=//p' <<<"$out")
    log INFO "signature: ${state:-none} $signer"
    case $state in
        good)
            ui_ok "$(t signature.good "$signer")"
            if [[ -n $(git -C "$MONOLITH_ROOT" status --porcelain --untracked-files=normal 2>/dev/null) ]]; then ui_dim "$(t signature.dirty)"; fi ;;
        off) ui_info "$(t signature.off)" ;;
        unsigned) ui_warn "$(t signature.unsigned)" ;;
        untrusted)
            warn_later "$(t signature.untrusted)"
            ui_warn "$(t signature.untrusted)"
            if (( ! OPT_YES && ! OPT_DRY )); then ui_confirm "$(t signature.continue)" n || die "$(t signature.stopped)" 4; fi ;;
        *) ui_warn "$(t signature.error "${signer:-verify-commit.sh}")" ;;
    esac
}

step_dependency_report() {
    ui_step 2 "$TOTAL_STEPS" "$(t step.deps)"
    bash "$SCRIPT_DIR/check-dependencies.sh" --section packages ${OPT_NO_COLOR:+--no-color} || true
    printf '\n'
    bash "$SCRIPT_DIR/check-dependencies.sh" --section advice --where repo ${OPT_NO_COLOR:+--no-color} || true
}

# run a command (or just print it in dry-run mode)
run_cmd() {
    log INFO "run: $*"
    if (( OPT_DRY )); then
        ui_dim "\$ $*"
        return 0
    fi
    local rc=0
    "$@" || rc=$?
    log INFO "exit $rc: $1"
    return "$rc"
}

step_packages() {
    ui_step 3 "$TOTAL_STEPS" "$(t step.packages)"
    if (( OPT_NO_DEPS )); then
        ui_info "$(t pkg.skipped_flag)"
        return 0
    fi
    if (( ! PACMAN_AVAILABLE )); then
        warn_later "$(t pkg.no_pacman)"
        ui_warn "$(t pkg.no_pacman)"
        return 0
    fi

    # optional packages are included by default (also with --yes); --no-optional or a "no" at the prompt skips them
    local scope_arg=all
    if (( OPT_NO_OPTIONAL )); then
        scope_arg=required
    elif (( ! OPT_OPTIONAL && ! OPT_YES && UI_INTERACTIVE )) && [[ -n $(bash "$SCRIPT_DIR/check-dependencies.sh" --list-missing=optional) ]]; then
        ui_confirm "$(t pkg.ask_optional)" y || scope_arg=required
    fi
    log INFO "package scope: $scope_arg (with_optional=$OPT_OPTIONAL no_optional=$OPT_NO_OPTIONAL yes=$OPT_YES)"

    local -a official=() aur=()
    local source pkg
    while IFS=$'\t' read -r source _scope pkg; do
        [[ -n $pkg ]] || continue
        if [[ $source == official ]]; then
            if pkg_in_repos "$pkg"; then official+=("$pkg"); else
                log INFO "$pkg not in official repos, moving to the AUR list"
                aur+=("$pkg")
            fi
        else
            # AUR entries that already live in the official repositories are installed with pacman
            if pkg_in_repos "$pkg"; then official+=("$pkg"); else aur+=("$pkg"); fi
        fi
    done < <(bash "$SCRIPT_DIR/check-dependencies.sh" --list-missing="$scope_arg")
    # packages that conflict with something installed are left out (the installed alternative stays)
    if (( ${#official[@]} > 0 )); then
        pkg_split_conflicts "${official[@]}"
        local entry
        for entry in "${PKG_CONFLICT[@]}"; do
            log WARN "conflict, skipped: $entry"
            warn_later "$(t pkg.conflict "${entry%%:*}" "${entry#*: }")"
            ui_warn "$(t pkg.conflict "${entry%%:*}" "${entry#*: }")"
        done
        official=("${PKG_OK[@]}")
    fi
    log INFO "missing official (${#official[@]}): ${official[*]-}"
    log INFO "missing aur (${#aur[@]}): ${aur[*]-}"

    if (( ${#official[@]} == 0 && ${#aur[@]} == 0 )); then
        ui_ok "$(t pkg.all_present)"
        return 0
    fi

    if (( ${#official[@]} > 0 )); then
        ui_info "$(t pkg.official_list "${#official[@]}")"
        ui_dim "${official[*]}"
        if ! command -v sudo >/dev/null 2>&1; then
            warn_later "$(t pkg.no_sudo)"
            ui_warn "$(t pkg.no_sudo)"
            ui_dim "sudo pacman -S --needed ${official[*]}"
        elif ui_confirm "$(t pkg.confirm_install)" y; then
            local -a cmd=(sudo pacman -S --needed)
            (( OPT_YES )) && cmd+=(--noconfirm)
            if ! run_cmd "${cmd[@]}" "${official[@]}"; then
                log ERROR "pacman failed for: ${official[*]}"
                die "$(t pkg.pacman_failed)" 5
            fi
            ui_ok "$(t pkg.official_done)"
        else
            warn_later "$(t pkg.declined)"
        fi
    fi

    if (( ${#aur[@]} > 0 )); then
        ui_info "$(t pkg.aur_list "${#aur[@]}")"
        ui_dim "${aur[*]}"
        local helper=""
        (( OPT_NO_AUR )) || helper=$(aur_helper "$OPT_AUR_HELPER") || helper=""
        # no helper installed, but the repositories ship one (CachyOS): install it with pacman first
        local repo_helper=""
        if [[ -z $helper ]] && (( ! OPT_NO_AUR )) && command -v sudo >/dev/null 2>&1 &&
            repo_helper=$(aur_helper_in_repos "$OPT_AUR_HELPER") && ui_confirm "$(t pkg.confirm_helper "$repo_helper")" y; then
            local -a hcmd=(sudo pacman -S --needed)
            (( OPT_YES )) && hcmd+=(--noconfirm)
            if run_cmd "${hcmd[@]}" "$repo_helper"; then
                helper=$repo_helper
                log INFO "aur helper installed from the repositories: $helper"
            fi
        fi
        if [[ -z $helper ]]; then
            warn_later "$(t pkg.no_aur_helper)"
            ui_warn "$(t pkg.no_aur_helper)"
            ui_dim "paru -S --needed ${aur[*]}"
        elif ui_confirm "$(t pkg.confirm_aur "$helper")" y; then
            local -a acmd=("$helper" -S --needed)
            (( OPT_YES )) && acmd+=(--noconfirm)
            if run_cmd "${acmd[@]}" "${aur[@]}"; then
                log INFO "aur install ok via $helper"
                ui_ok "$(t pkg.aur_done)"
            else
                warn_later "$(t pkg.aur_failed)"
                ui_warn "$(t pkg.aur_failed)"
            fi
        else
            warn_later "$(t pkg.declined)"
        fi
    fi
}

# NVIDIA GPU (scripts/lib/nvidia.sh): the driver (open kernel modules) for each installed kernel, its libraries,
# VA-API and prime-run on a hybrid laptop, after asking; then the units that keep the video memory across a
# suspend. A driver already installed is kept. Hyprland's NVIDIA variables are set at login by
# hypr/modules/environment.lua, which detects the GPU itself.
configure_nvidia() {
    (( OPT_NO_NVIDIA )) && return 0
    nvidia_detect || return 0
    local i
    for i in "${!NV_GPUS[@]}"; do ui_info "$(t nv.found "${NV_NAMES[i]}" "${NV_GPUS[i]}")"; done
    log INFO "nvidia: gpus=${NV_GPUS[*]} modern=$NV_MODERN hybrid=$NV_HYBRID loaded=$NV_LOADED modeset=${NV_MODESET:-none}"
    if (( OPT_NO_DEPS || ! PACMAN_AVAILABLE )); then
        ui_dim "$(t nv.skipped)"
        return 0
    fi
    nvidia_plan
    log INFO "nvidia: missing=${NV_PKGS[*]-} legacy=$NV_LEGACY"
    if (( NV_LEGACY )); then
        warn_later "$(t nv.legacy)"
        ui_warn "$(t nv.legacy)"
        ui_dim "paru -S --needed nvidia-580xx-dkms nvidia-580xx-utils"
    fi
    local installed=0
    if (( ${#NV_PKGS[@]} )); then
        ui_dim "${NV_PKGS[*]}"
        if ! command -v sudo >/dev/null 2>&1; then
            warn_later "$(t pkg.no_sudo)"
            ui_dim "sudo pacman -S --needed ${NV_PKGS[*]}"
        elif ui_confirm "$(t nv.confirm)" y; then
            local -a cmd=(sudo pacman -S --needed)
            (( OPT_YES )) && cmd+=(--noconfirm)
            if run_cmd "${cmd[@]}" "${NV_PKGS[@]}"; then
                ui_ok "$(t nv.installed)"
                installed=1
            else
                warn_later "$(t nv.failed)"
                ui_warn "$(t nv.failed)"
            fi
        else
            warn_later "$(t nv.declined)"
        fi
    elif (( ! NV_LEGACY )); then
        ui_ok "$(t nv.ready)"
    fi
    nvidia_sleep_units
    if (( NV_LOADED )) && [[ $NV_MODESET == N ]]; then
        warn_later "$(t nv.modeset)"
        ui_warn "$(t nv.modeset)"
    fi
    (( installed || ! NV_LOADED )) && ! (( NV_LEGACY )) && ui_dim "$(t nv.reboot)"
    (( NV_HYBRID )) && ui_dim "$(t nv.hybrid)"
    return 0
}

# Suspend / hibernate keep what is in the video memory only through nvidia-utils' units; enable the ones that
# are installed and still off. The real system only (not with MONOLITH_TARGET_HOME, the tests).
nvidia_sleep_units() {
    [[ -z ${MONOLITH_TARGET_HOME-} ]] && command -v systemctl >/dev/null 2>&1 && command -v sudo >/dev/null 2>&1 || return 0
    local u state
    local -a off=()
    for u in nvidia-suspend.service nvidia-hibernate.service nvidia-resume.service; do
        state=$(systemctl is-enabled "$u" 2>/dev/null) || true
        [[ $state == disabled ]] && off+=("$u")
    done
    (( ${#off[@]} )) || return 0
    if run_cmd sudo systemctl enable "${off[@]}"; then
        ui_ok "$(t nv.sleep)"
    else
        warn_later "$(t nv.sleep_failed)"
    fi
}

step_plan() {
    ui_step 4 "$TOTAL_STEPS" "$(t step.plan)"
    local rel kind i=0 total=${#MANAGED[@]}
    for rel in "${MANAGED[@]}"; do
        kind=$(classify_file "$rel")
        case $kind in
            new) PLAN_NEW+=("$rel") ;;
            diff) PLAN_DIFF+=("$rel"); IS_DIFF[$rel]=1 ;;
            same) PLAN_SAME+=("$rel") ;;
            conflict) die "$(t plan.conflict "$TARGET_HOME/$rel")" 4 ;;
        esac
        i=$(( i + 1 ))
        ui_progress "$i" "$total" "$rel"
    done
    ui_progress_end
    ui_kv "$(t plan.new)" "${#PLAN_NEW[@]}"
    ui_kv "$(t plan.changed)" "${#PLAN_DIFF[@]}"
    ui_kv "$(t plan.same)" "${#PLAN_SAME[@]}"
    log INFO "plan: new=${#PLAN_NEW[@]} changed=${#PLAN_DIFF[@]} same=${#PLAN_SAME[@]}"

    if (( ${#PLAN_DIFF[@]} > 0 )); then
        printf '\n'
        ui_info "$(t plan.will_replace)"
        local shown=0
        for rel in "${PLAN_DIFF[@]}"; do
            (( shown < 10 )) || break
            # shellcheck disable=SC2088  # a literal "~/" is intended: it is only displayed
            ui_dim "~/$rel"
            shown=$(( shown + 1 ))
        done
        (( ${#PLAN_DIFF[@]} <= 10 )) || ui_dim "$(t plan.and_more $(( ${#PLAN_DIFF[@]} - 10 )))"
    fi
}

step_backup() {
    ui_step 5 "$TOTAL_STEPS" "$(t step.backup)"
    if (( ${#PLAN_NEW[@]} + ${#PLAN_DIFF[@]} == 0 )); then
        ui_ok "$(t backup.not_needed)"
        return 0
    fi
    if (( ${#PLAN_DIFF[@]} > 0 && ! OPT_DRY )); then
        ui_confirm "$(t backup.confirm "${#PLAN_DIFF[@]}")" y || { ui_warn "$(t common.aborted)"; exit 3; }
    fi
    TMP_DIR=$(mktemp -d)
    local plan="$TMP_DIR/plan.tsv" rel
    {
        for rel in "${PLAN_DIFF[@]}"; do printf 'replace\t%s\n' "$rel"; done
        for rel in "${PLAN_NEW[@]}"; do printf 'new\t%s\n' "$rel"; done
    } >"$plan"
    if (( OPT_DRY )); then
        ui_info "$(t backup.dry_run "${#PLAN_DIFF[@]}" "$(short_path "$BACKUP_ROOT")")"
        return 0
    fi
    BACKUP_DIR=$(bash "$SCRIPT_DIR/backup.sh" --plan "$plan" --porcelain --lang "$MONOLITH_LANG") \
        || die "$(t backup.failed_abort)" 6
    ui_ok "$(t backup.created "${#PLAN_DIFF[@]}" "$(short_path "$BACKUP_DIR")")"
    log INFO "backup directory: $BACKUP_DIR"
}

# apply_one <rel>: write one file atomically (temp file + rename), recording the journal.
apply_one() {
    local rel=$1 kind=$2 src="$MONOLITH_CONFIGS_DIR/$1" dst="$TARGET_HOME/$1" dir tmp d
    dir=$(dirname "$dst")
    if [[ ! -d $dir ]]; then
        d=$dir
        local -a missing=()
        while [[ ! -d $d && $d != / ]]; do
            missing+=("$d")
            d=$(dirname "$d")
        done
        mkdir -p -- "$dir" || return 1
        for d in "${missing[@]}"; do CREATED_DIRS+=("$d"); done
    fi
    tmp="$dst.monolith-tmp.$$"
    if [[ -L $src ]]; then
        ln -s -- "$(readlink "$src")" "$tmp" || return 1
    else
        cp -p -- "$src" "$tmp" || { rm -f -- "$tmp"; return 1; }
    fi
    mv -fT -- "$tmp" "$dst" || { rm -f -- "$tmp"; return 1; }
    if [[ $kind == new ]]; then JOURNAL_NEW+=("$rel"); else JOURNAL_DIFF+=("$rel"); fi
    log INFO "deployed ($kind): $rel"
}

step_deploy() {
    ui_step 6 "$TOTAL_STEPS" "$(t step.deploy)"
    local total=$(( ${#PLAN_NEW[@]} + ${#PLAN_DIFF[@]} )) i=0 rel
    if (( total == 0 )); then
        ui_ok "$(t deploy.nothing)"
        return 0
    fi
    if (( OPT_DRY )); then
        ui_info "$(t deploy.dry_run "$total")"
        return 0
    fi
    DEPLOY_STARTED=1
    for rel in "${PLAN_DIFF[@]}" "${PLAN_NEW[@]}"; do
        if [[ ${MONOLITH_TEST_FAIL_AT-} == "$(( i + 1 ))" ]]; then
            log ERROR "simulated failure (MONOLITH_TEST_FAIL_AT=$MONOLITH_TEST_FAIL_AT)"
            ui_progress_end
            ui_err "$(t deploy.failed "$rel")"
            rollback
            exit 7
        fi
        local kind=new
        [[ -n ${IS_DIFF[$rel]-} ]] && kind="diff"
        if ! apply_one "$rel" "$kind"; then
            ui_progress_end
            ui_err "$(t deploy.failed "$rel")"
            rollback
            exit 7
        fi
        i=$(( i + 1 ))
        ui_progress "$i" "$total" "$rel"
    done
    ui_progress_end
    ui_ok "$(t deploy.done "$total")"
    # scripts keep their executable bit even when the repository was extracted from a zip
    local fixed=0
    for rel in "${MANAGED[@]}"; do
        if has_shebang "$MONOLITH_CONFIGS_DIR/$rel" && [[ ! -x $TARGET_HOME/$rel ]]; then
            chmod u+x -- "$TARGET_HOME/$rel" && fixed=$(( fixed + 1 ))
        fi
    done
    (( fixed == 0 )) || ui_ok "$(t deploy.exec_fixed "$fixed")"
}

# Folders that must exist after the installation (created empty when missing; content is never touched).
USER_DIRS=(Pictures/Wallpapers Videos/wallpaper-live .config/nwg-look .config/wpg)

ensure_user_dirs() {
    local d
    for d in "${USER_DIRS[@]}"; do
        [[ -d $TARGET_HOME/$d ]] && continue
        if (( OPT_DRY )); then
            ui_info "$(t dirs.would_create "$d")"
        elif mkdir -p -- "$TARGET_HOME/$d"; then
            ui_ok "$(t dirs.created "$d")"
            log INFO "created folder: $d"
        fi
    done
}

# Copy the wallpapers shipped in wallpapers/{static,live} into the folders used by wallpaper-menu.
# An existing file with the same name is never overwritten.
install_wallpapers() {
    local root=$MONOLITH_WALLPAPERS_DIR pair sub dest f name tmp
    [[ -d $root ]] || return 0
    for pair in "static:Pictures/Wallpapers" "live:Videos/wallpaper-live"; do
        sub=${pair%%:*}
        dest=${pair#*:}
        [[ -d $root/$sub ]] || continue
        while IFS= read -r -d '' f; do
            name=${f##*/}
            if [[ -e $TARGET_HOME/$dest/$name ]]; then
                cmp -s -- "$f" "$TARGET_HOME/$dest/$name" || ui_dim "$(t wallpapers.kept "$dest/$name")"
                continue
            fi
            if (( OPT_DRY )); then
                ui_info "$(t wallpapers.would_copy "$dest/$name")"
                continue
            fi
            mkdir -p -- "$TARGET_HOME/$dest"
            tmp="$TARGET_HOME/$dest/.$name.monolith-tmp.$$"
            if cp -p -- "$f" "$tmp" && mv -f -- "$tmp" "$TARGET_HOME/$dest/$name"; then
                ui_ok "$(t wallpapers.copied "$dest/$name")"
                log INFO "wallpaper copied: $dest/$name"
            else
                rm -f -- "$tmp"
                warn_later "$(t wallpapers.failed "$name")"
            fi
        done < <(find "$root/$sub" -maxdepth 1 -type f ! -name '.gitkeep' -print0 | LC_ALL=C sort -z)
    done
}

# True when deploying to the real home (gsettings and the running session are per-user).
# MONOLITH_APPLY_GSETTINGS=1 lets the tests exercise these steps against fixtures.
real_session() { [[ -z ${MONOLITH_TARGET_HOME-} || ${MONOLITH_APPLY_GSETTINGS-0} == 1 ]]; }

# Quickshell replaces Waybar: check the binary and, in an interactive Wayland session, offer to switch now.
configure_quickshell() {
    [[ -f $TARGET_HOME/.config/quickshell/shell.qml ]] || return 0
    ui_ok "$(t shell.ready)"
    if ! command -v quickshell >/dev/null 2>&1; then
        warn_later "$(t shell.no_binary)"
        return 0
    fi
    real_session || return 0
    # Quickshell hot-reloads each file as it is copied: an intermediate state (a new file not there yet)
    # can stay loaded, so finish with one full reload of the deployed tree.
    if (( ! OPT_DRY )) && pgrep -x quickshell >/dev/null 2>&1 && command -v qs >/dev/null 2>&1; then
        qs ipc call shell reload >/dev/null 2>&1 || true
    fi
    if (( ! OPT_DRY && ! OPT_YES && UI_INTERACTIVE )) && [[ -n ${WAYLAND_DISPLAY-} ]] && pgrep -x waybar >/dev/null 2>&1; then
        if ui_confirm "$(t shell.ask_switch)" n; then
            pkill -x waybar 2>/dev/null
            setsid -f bash "$TARGET_HOME/.config/quickshell/scripts/start.sh" >/dev/null 2>&1
            ui_ok "$(t shell.started)"
        fi
    fi
}

# Monolith Icons (branding/icons.py): flat grey folders and files of the default theme, written to
# ~/.local/share/icons. The icon theme is switched only from Adwaita (the default), so a theme picked by
# the user, or Monolith-Dots-Icons of the Nothing theme, is kept.
install_icons() {
    local dest=$TARGET_HOME/.local/share/icons/Monolith-Icons tmp cur
    if ! command -v python3 >/dev/null 2>&1; then
        warn_later "$(t icons.no_python)"
        return 0
    fi
    if (( OPT_DRY )); then
        ui_info "$(t icons.would_install)"
        return 0
    fi
    mkdir -p -- "${dest%/*}" || { warn_later "$(t icons.failed)"; return 0; }
    tmp="${dest%/*}/.Monolith-Icons.monolith-tmp.$$"
    rm -rf -- "$tmp"
    if ! python3 -I "$SCRIPT_DIR/../branding/icons.py" "$tmp" --name Monolith-Icons >>"$LOG_FILE" 2>&1; then
        rm -rf -- "$tmp"
        warn_later "$(t icons.failed)"
        return 0
    fi
    rm -rf -- "$dest" && mv -T -- "$tmp" "$dest" || { rm -rf -- "$tmp"; warn_later "$(t icons.failed)"; return 0; }
    log INFO "icon theme written: $dest"
    ui_ok "$(t icons.installed)"
    real_session && command -v gsettings >/dev/null 2>&1 || return 0
    local -a runner=()
    [[ -z ${DBUS_SESSION_BUS_ADDRESS-} ]] && command -v dbus-run-session >/dev/null 2>&1 && runner=(dbus-run-session --)
    cur=$("${runner[@]}" gsettings get org.gnome.desktop.interface icon-theme 2>/dev/null) || return 0
    case $cur in
        "'Monolith-Icons'" | "'Monolith-Dots-Icons'") ;;
        "'Adwaita'" | "''")
            "${runner[@]}" gsettings set org.gnome.desktop.interface icon-theme Monolith-Icons >>"$LOG_FILE" 2>&1 \
                && log INFO "gsettings icon-theme = Monolith-Icons" ;;
        *) ui_dim "$(t icons.kept "${cur//\'/}")" ;;
    esac
}

# Materia-dark is what makes the transparency in gtk-4.0/gtk.css work (Nautilus).
# Skipped when deploying to another home (MONOLITH_TARGET_HOME), because gsettings is per-user.
apply_gtk_theme() {
    local schema=org.gnome.desktop.interface pair key want cur
    local -a runner=()
    real_session || return 0
    if ! command -v gsettings >/dev/null 2>&1; then
        warn_later "$(t gtk.no_gsettings)"
        return 0
    fi
    # outside a graphical session there is no D-Bus session: use a temporary one so dconf can persist it
    if [[ -z ${DBUS_SESSION_BUS_ADDRESS-} ]] && command -v dbus-run-session >/dev/null 2>&1; then
        runner=(dbus-run-session --)
    fi
    local changed=0
    for pair in "gtk-theme:Materia-dark" "color-scheme:prefer-dark"; do
        key=${pair%%:*}
        want=${pair#*:}
        cur=$("${runner[@]}" gsettings get "$schema" "$key" 2>/dev/null) || cur=""
        [[ $cur == "'$want'" ]] && continue
        changed=1
        (( OPT_DRY )) && continue
        if ! "${runner[@]}" gsettings set "$schema" "$key" "$want" >>"$LOG_FILE" 2>&1; then
            warn_later "$(t gtk.failed)"
            return 0
        fi
        log INFO "gsettings $schema $key = $want"
    done
    if (( ! changed )); then
        ui_ok "$(t gtk.already)"
    elif (( OPT_DRY )); then
        ui_info "$(t gtk.would_apply)"
    else
        ui_ok "$(t gtk.applied)"
    fi
}

# VS Code / Code - OSS / VSCodium: Vibrancy Continued + settings.json for the shell's colours (monolith-vscode).
# An editor installed later is set up by the shell on its next start.
configure_vscode() {
    local tool=$TARGET_HOME/.local/bin/monolith-vscode rc
    real_session || return 0
    [[ -x $tool ]] || return 0
    if ! command -v code >/dev/null 2>&1 && ! command -v code-oss >/dev/null 2>&1 && ! command -v codium >/dev/null 2>&1; then
        ui_info "$(t vscode.absent)"
        return 0
    fi
    if (( OPT_DRY )); then
        ui_info "$(t vscode.would_apply)"
        return 0
    fi
    HOME=$TARGET_HOME "$tool" >>"$LOG_FILE" 2>&1 && rc=0 || rc=$?
    if (( rc == 0 )); then ui_ok "$(t vscode.applied)"; else warn_later "$(t vscode.failed)"; fi
}

# Bluetooth after a reboot: bluetoothd starts with the system (bluetooth.service, enabled after asking; a masked
# unit is left alone), and monolith-bt-reconnect, a user unit (~/.config/systemd/user), connects again the
# devices that were connected (docs/config.md, "Bluetooth"). The unit is enabled with the link
# `systemctl --user enable` makes, so this also works without a running user manager (a TTY, a chroot).
configure_bluetooth() {
    local name=monolith-bt-reconnect.service state
    local dir=$TARGET_HOME/.config/systemd/user
    [[ -f $dir/$name ]] || return 0
    if (( OPT_DRY )); then
        ui_info "$(t bt.reconnect_would)"
        return 0
    fi
    if real_session && command -v systemctl >/dev/null 2>&1 && [[ -d /run/systemd/system ]]; then
        state=$(systemctl is-enabled bluetooth.service 2>/dev/null) || true
        case $state in
            disabled)
                if command -v sudo >/dev/null 2>&1 && ui_confirm "$(t bt.service_ask)" y; then
                    if run_cmd sudo systemctl enable --now bluetooth.service; then
                        ui_ok "$(t bt.service_enabled)"
                    else
                        warn_later "$(t bt.service_failed)"
                    fi
                else
                    warn_later "$(t bt.service_failed)"
                fi
                ;;
            masked*) ui_warn "$(t bt.service_masked)" ;;
            *) ;; # enabled, or bluez not installed (reported by check-dependencies.sh)
        esac
    fi
    if ! python3 -c 'import gi; gi.require_version("Gio", "2.0")' >/dev/null 2>&1; then
        warn_later "$(t bt.no_gi)"
        return 0
    fi
    mkdir -p -- "$dir/default.target.wants" && ln -sfn "../$name" "$dir/default.target.wants/$name" || return 0
    log INFO "user unit enabled: $name"
    if real_session && systemctl --user daemon-reload >>"$LOG_FILE" 2>&1 &&
        systemctl --user restart "$name" >>"$LOG_FILE" 2>&1; then
        ui_ok "$(t bt.reconnect_on)"
    else
        ui_ok "$(t bt.reconnect_later)"
    fi
}

# da_backup <plan>: the files of the plan ("replace|new<TAB>path") go to this run's backup, or to one of their own when
# the run made none. One per run: restore.sh takes the newest, so a second one would hide the configurations' own.
da_backup() {
    local status rel
    if [[ -z $BACKUP_DIR ]]; then
        BACKUP_DIR=$(bash "$SCRIPT_DIR/backup.sh" --plan "$1" --porcelain --lang "$MONOLITH_LANG") || BACKUP_DIR=""
        [[ -n $BACKUP_DIR ]]
        return
    fi
    while IFS=$'\t' read -r status rel; do
        if [[ $status == replace ]]; then
            mkdir -p -- "$BACKUP_DIR/files/${rel%/*}" && cp -a -- "$TARGET_HOME/$rel" "$BACKUP_DIR/files/$rel" || return 1
            [[ -L $TARGET_HOME/$rel ]] || cmp -s -- "$TARGET_HOME/$rel" "$BACKUP_DIR/files/$rel" || return 1
        fi
        printf '%s\t%s\n' "$status" "$rel" >>"$BACKUP_DIR/manifest.tsv" || return 1
    done <"$1"
}

# Default apps (lib/default-apps.sh): asks, then fills only the types that have no app chosen and whose app is
# installed. Never with --yes. The old mimeapps.list goes to this run's backup first.
configure_default_apps() {
    local rel=.config/mimeapps.list micro=.local/share/applications/monolith-micro.desktop names list tmp plan f
    list=$TARGET_HOME/$rel
    (( ! OPT_YES )) || return 0
    if [[ -L $list || ( -e $list && ! -w $list ) ]]; then
        ui_dim "$(t apps.linked)"
        return 0
    fi
    da_plan "$TARGET_HOME" || { warn_later "$(t apps.failed)"; return 0; }
    (( ${#DA_NEW[@]} )) || return 0
    names=$(printf '%s, ' "${DA_USED[@]}"); names=${names%, }
    if (( OPT_DRY )); then
        ui_info "$(t apps.would "$names" "${#DA_NEW[@]}")"
        return 0
    fi
    ui_confirm "$(t apps.ask "$names" "${#DA_NEW[@]}")" y || return 0

    # what this step writes: a new file, or one kept in the backup first
    plan=$(mktemp) || { warn_later "$(t apps.failed)"; return 0; }
    for f in "$rel" "$micro"; do
        [[ $f == "$rel" || " ${DA_USED[*]} " == *" micro "* ]] || continue
        if [[ $f == "$micro" ]] && da_micro_entry | cmp -s -- - "$TARGET_HOME/$f"; then continue; fi
        if [[ -e $TARGET_HOME/$f || -L $TARGET_HOME/$f ]]; then printf 'replace\t%s\n' "$f"; else printf 'new\t%s\n' "$f"; fi
    done >"$plan"
    if ! da_backup "$plan"; then rm -f -- "$plan"; warn_later "$(t apps.failed)"; return 0; fi

    if grep -qF "$micro" "$plan"; then
        tmp="$TARGET_HOME/$micro.monolith-tmp.$$"
        if ! { mkdir -p -- "$TARGET_HOME/${micro%/*}" && da_micro_entry >"$tmp" && mv -fT -- "$tmp" "$TARGET_HOME/$micro"; }; then
            rm -f -- "$tmp" "$plan"
            warn_later "$(t apps.failed)"
            return 0
        fi
    fi
    rm -f -- "$plan"
    tmp="$list.monolith-tmp.$$"
    mkdir -p -- "${list%/*}" || { warn_later "$(t apps.failed)"; return 0; }
    # a copy first, so the new file keeps the old one's permissions
    if { [[ ! -e $list ]] || cp -p -- "$list" "$tmp"; } && da_merge "$list" >"$tmp" && mv -fT -- "$tmp" "$list"; then
        log INFO "default apps set: ${DA_NEW[*]}"
        ui_ok "$(t apps.done "$names")"
    else
        rm -f -- "$tmp"
        warn_later "$(t apps.failed)"
    fi
}

# The theme chosen (scripts/nothing-theme.sh): Nothing turns it on; default turns it off when it was on; with
# no choice, a Nothing theme already on is brought up to date from this checkout (renderer, cursor, icons...).
# "on --refresh" keeps the parts chosen before.
configure_nothing() {
    local -a args=(--lang "$MONOLITH_LANG")
    if [[ $OPT_THEME == default ]]; then
        nothing_on || { ui_ok "$(t theme.default_ok)"; return 0; }
        args=(off "${args[@]}")
    elif [[ $OPT_THEME == nothing ]] || nothing_on; then
        args=(on "${args[@]}")
        nothing_on && args+=(--refresh)
    else
        return 0
    fi
    (( OPT_DRY )) && args+=(--dry-run)
    (( OPT_YES )) && args+=(--yes)
    (( OPT_NO_COLOR )) && args+=(--no-color)
    log INFO "nothing-theme.sh ${args[*]}"
    bash "$SCRIPT_DIR/nothing-theme.sh" "${args[@]}" || warn_later "$(t nt.install_failed)"
}

step_verify() {
    ui_step 7 "$TOTAL_STEPS" "$(t step.verify)"
    if (( OPT_DRY )); then
        ui_info "$(t verify.dry_run)"
        ensure_user_dirs
        install_wallpapers
        install_icons
        apply_gtk_theme
        configure_vscode
        configure_bluetooth
        configure_quickshell
        configure_default_apps
        configure_nothing
        return 0
    fi
    local rel bad=0 ok=0
    for rel in "${MANAGED[@]}"; do
        if [[ -L $MONOLITH_CONFIGS_DIR/$rel ]]; then
            [[ -L $TARGET_HOME/$rel ]] && ok=$(( ok + 1 )) || bad=$(( bad + 1 ))
        elif cmp -s -- "$MONOLITH_CONFIGS_DIR/$rel" "$TARGET_HOME/$rel"; then
            ok=$(( ok + 1 ))
        else
            bad=$(( bad + 1 ))
            ui_err "$(t verify.mismatch "$rel")"
        fi
    done
    if (( bad > 0 )); then
        warn_later "$(t verify.failed "$bad")"
        return 0
    fi
    ui_ok "$(t verify.ok "$ok")"
    ensure_user_dirs
    install_wallpapers
    install_icons
    apply_gtk_theme
    configure_vscode
    configure_bluetooth
    configure_quickshell
    configure_default_apps
    configure_nothing
    printf '\n'
    bash "$SCRIPT_DIR/check-dependencies.sh" --section advice --where target ${OPT_NO_COLOR:+--no-color} || true
}

summary() {
    local -a lines=()
    lines+=("")
    if (( OPT_DRY )); then
        lines+=("  $(t summary.dry_run)")
    else
        lines+=("  $(t summary.deployed "${#PLAN_NEW[@]}" "${#PLAN_DIFF[@]}" "${#PLAN_SAME[@]}")")
    fi
    [[ -z $BACKUP_DIR ]] || lines+=("  $(t summary.backup "$(short_path "$BACKUP_DIR")")")
    lines+=("  $(t summary.log "$(short_path "$LOG_FILE")")")
    if (( ${#WARNINGS[@]} > 0 )); then
        lines+=("" "  $(t summary.warnings "${#WARNINGS[@]}")")
    fi
    lines+=("" "  $(t summary.next)" "   - $(t summary.next1)" "   - $(t summary.next2)" "   - $(t summary.next3)" "")
    printf '\n'
    ui_panel "$(t summary.title)" "${lines[@]}"
    printf '\n'
    if (( ${#WARNINGS[@]} > 0 )); then
        local w
        for w in "${WARNINGS[@]}"; do ui_warn "$w"; done
        printf '\n'
    fi
}

main() {
    parse_args "$@"
    ui_init
    init_logging install
    log INFO "MONOLITH installer $MONOLITH_VERSION started (dry_run=$OPT_DRY)"
    log INFO "args: $*"
    log INFO "options: yes=$OPT_YES no_deps=$OPT_NO_DEPS with_optional=$OPT_OPTIONAL no_optional=$OPT_NO_OPTIONAL no_aur=$OPT_NO_AUR aur_helper=${OPT_AUR_HELPER:-auto} force_symlinks=$OPT_FORCE_SYMLINKS theme=${OPT_THEME:-ask}"
    log INFO "user=$(id -un 2>/dev/null) uid=$(id -u) home=$HOME target_home=${TARGET_HOME:-$HOME} interactive=$UI_INTERACTIVE tty=$UI_TTY"
    log INFO "system: $(uname -srm 2>/dev/null) / $( . /etc/os-release 2>/dev/null; echo "${PRETTY_NAME:-unknown}")"
    log INFO "session: XDG_CURRENT_DESKTOP=${XDG_CURRENT_DESKTOP-} WAYLAND_DISPLAY=${WAYLAND_DISPLAY-} shell=${SHELL-}"
    log INFO "repo: $(git -C "$SCRIPT_DIR/.." rev-parse --short HEAD 2>/dev/null || echo none)"

    if (( ! UI_INTERACTIVE && ! OPT_YES )); then
        # no terminal to ask questions on: refuse to guess
        MONOLITH_LANG=${OPT_LANG:+$(normalize_lang "$OPT_LANG" || echo en)}
        MONOLITH_LANG=${MONOLITH_LANG:-$(detect_system_lang)}
        export MONOLITH_LANG
        die "$(t common.need_yes)" 1
    fi

    trap 'on_error $? $LINENO' ERR
    trap on_exit EXIT
    trap on_signal INT TERM

    select_language
    welcome
    if (( UI_INTERACTIVE && ! OPT_YES )); then
        ui_confirm "$(t welcome.continue)" y || { ui_warn "$(t common.aborted)"; exit 3; }
    fi
    choose_theme

    step_preflight
    step_dependency_report
    step_packages
    configure_nvidia
    step_plan
    step_backup
    step_deploy
    step_verify
    summary
    local w
    for w in "${WARNINGS[@]}"; do log WARN "summary: $w"; done
    log INFO "finished in ${SECONDS}s (warnings=${#WARNINGS[@]} new=${#PLAN_NEW[@]} changed=${#PLAN_DIFF[@]} backup=${BACKUP_DIR:-none})"
}

main "$@"