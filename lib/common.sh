#!/usr/bin/env bash
# =================================================================
#  lib/common.sh
#  Shared settings, messages, input helpers, path safety checks
#  and the core "move to trash" function.
#  Safe Delete Manager | CSE 210 Operating Systems Lab
#  Developed by: M. M. Abir Anjum Aongkon (20255103272)
# =================================================================

APP_NAME="Safe Delete Manager"
APP_VERSION="1.0"

BASE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TRASH_DIR="${SAFE_TRASH_DIR:-$HOME/.safe_trash}"   # can be changed with SAFE_TRASH_DIR
TRASH_FILES="$TRASH_DIR/files"
INDEX_FILE="$TRASH_DIR/index.tsv"
COUNTER_FILE="$TRASH_DIR/.counter"
LOG_FILE="$TRASH_DIR/activity.log"
INDEX_HEADER=$'id\tname\toriginal_path\tdeleted_epoch\tsize_bytes\ttype'

# Paths that must never be deleted
PROTECTED_PATHS=(/ /bin /boot /dev /etc /home /lib /lib32 /lib64 /media /mnt /opt
                 /proc /root /run /sbin /srv /sys /tmp /usr /var /mnt/c /mnt/d)

# ---------- Colors (off when output is not a terminal) ----------
if [[ -t 1 ]]; then
    RED=$'\e[31m'; GREEN=$'\e[32m'; YELLOW=$'\e[33m'; BLUE=$'\e[34m'
    CYAN=$'\e[36m'; BOLD=$'\e[1m'; RESET=$'\e[0m'
else
    RED=""; GREEN=""; YELLOW=""; BLUE=""; CYAN=""; BOLD=""; RESET=""
fi

msg_ok()   { echo "${GREEN}[OK]${RESET} $*"; }
msg_err()  { echo "${RED}[ERROR]${RESET} $*" >&2; }
msg_warn() { echo "${YELLOW}[WARNING]${RESET} $*"; }
msg_info() { echo "${CYAN}[INFO]${RESET} $*"; }

print_header() {
    [[ -t 1 ]] && clear
    echo "${BLUE}${BOLD}==========================================================${RESET}"
    echo "${BOLD}  $APP_NAME  |  $1${RESET}"
    echo "${BLUE}${BOLD}==========================================================${RESET}"
}

print_line() { printf '%*s\n' "${1:-58}" '' | tr ' ' '-'; }

log_action() { echo "$(date '+%F %T') | $*" >> "$LOG_FILE"; }

# ---------- Input helpers ----------
# prompt "message" varname : read one line, trim spaces, exit cleanly on Ctrl+D
prompt() {
    local __msg="$1" __var="$2" __val
    if ! IFS= read -r -p "$__msg" __val; then
        echo; msg_info "Input closed. Goodbye!"; exit 0
    fi
    __val="${__val#"${__val%%[![:space:]]*}"}"
    __val="${__val%"${__val##*[![:space:]]}"}"
    printf -v "$__var" '%s' "$__val"
}

pause()   { local _x; prompt "Press Enter to continue..." _x; }
confirm() { local a; prompt "$1 [y/N]: " a; [[ "$a" =~ ^[Yy]([Ee][Ss])?$ ]]; }
is_cancel() { [[ "$1" == "q" || "$1" == "Q" ]]; }

# ask_path varname label [dir]  -> asks until an existing path is given
ask_path() {
    local __var="$1" __label="$2" __mode="${3:-any}" __p
    while true; do
        prompt "$__label (q = cancel): " __p
        is_cancel "$__p" && return 1
        [[ -z "$__p" ]] && { msg_err "Path cannot be empty."; continue; }
        [[ "$__p" == "~"* ]] && __p="$HOME${__p:1}"          # expand ~
        if [[ ! -e "$__p" && ! -L "$__p" ]]; then
            msg_err "Path does not exist: $__p"; continue
        fi
        if [[ "$__mode" == "dir" && ! -d "$__p" ]]; then
            msg_err "Not a directory: $__p"; continue
        fi
        if [[ "$__mode" == "dir" && ! -r "$__p" ]]; then
            msg_err "No permission to read: $__p"; continue
        fi
        printf -v "$__var" '%s' "$(realpath -s -- "$__p")"
        return 0
    done
}

# ask_number varname label min max
ask_number() {
    local __var="$1" __label="$2" __min="$3" __max="$4" __n
    while true; do
        prompt "$__label ($__min-$__max, q = cancel): " __n
        is_cancel "$__n" && return 1
        if [[ "$__n" =~ ^[0-9]+$ ]] && (( 10#$__n >= __min && 10#$__n <= __max )); then
            printf -v "$__var" '%d' "$((10#$__n))"; return 0
        fi
        msg_err "Please enter a whole number between $__min and $__max."
    done
}

# ---------- Formatting ----------
human_size() { numfmt --to=iec --suffix=B "${1:-0}" 2>/dev/null || echo "${1}B"; }
path_size()  { du -sb -- "$1" 2>/dev/null | cut -f1; }

# ---------- Safety ----------
# is_protected PATH : true if deleting PATH could damage the system or this tool
is_protected() {
    local p="$1" sys
    p="${p%/}"; [[ -z "$p" ]] && p="/"
    for sys in "${PROTECTED_PATHS[@]}"; do [[ "$p" == "$sys" ]] && return 0; done
    [[ "$p" == "$HOME" ]] && return 0
    # everything inside Linux system folders (/etc/passwd, /usr/bin ...)
    [[ "$p" =~ ^/(bin|boot|dev|etc|lib|lib32|lib64|opt|proc|root|run|sbin|srv|sys|usr|var)/ ]] && return 0
    # every user's home folder itself (/home/name)
    [[ "$p" =~ ^/home/[^/]+$ ]] && return 0
    # Windows drives in WSL: /mnt/c, its top folders (Users, Windows ...),
    # each Windows user folder, and everything inside Windows / Program Files
    [[ "$p" =~ ^/mnt/[^/]+(/[^/]+)?$ ]] && return 0
    [[ "$p" =~ ^/mnt/[^/]+/[Uu]sers/[^/]+$ ]] && return 0
    [[ "$p" =~ ^/mnt/[^/]+/([Ww]indows|Program\ Files|Program\ Files\ \(x86\)|ProgramData)/ ]] && return 0
    # the tool's own folder, any folder containing it, and its code
    [[ "$BASE_DIR" == "$p" || "$BASE_DIR" == "$p"/* ]] && return 0
    [[ "$p" == "$BASE_DIR/main.sh" || "$p" == "$BASE_DIR/lib"* || "$p" == "$BASE_DIR/modules"* ]] && return 0
    # the trash itself
    [[ "$TRASH_DIR" == "$p" || "$TRASH_DIR" == "$p"/* || "$p" == "$TRASH_DIR"/* ]] && return 0
    return 1
}

# ---------- Trash core ----------
init_trash() {
    mkdir -p "$TRASH_FILES" 2>/dev/null || { msg_err "Cannot create trash folder: $TRASH_DIR"; return 1; }
    [[ -s "$INDEX_FILE" ]] || echo "$INDEX_HEADER" > "$INDEX_FILE"
    [[ -s "$COUNTER_FILE" ]] || echo 0 > "$COUNTER_FILE"
    touch "$LOG_FILE"
    if [[ ! -w "$INDEX_FILE" || ! -w "$TRASH_FILES" ]]; then
        msg_err "Trash is not writable: $TRASH_DIR"; return 1
    fi
    if [[ "$(head -n 1 "$INDEX_FILE")" != "$INDEX_HEADER" ]]; then
        msg_err "Trash index is corrupted: $INDEX_FILE"; return 1
    fi
}

next_trash_id() {
    local n
    n="$(cat "$COUNTER_FILE" 2>/dev/null)"
    [[ "$n" =~ ^[0-9]+$ ]] || n=0
    n=$((n + 1))
    echo "$n" > "$COUNTER_FILE"
    printf 'T%04d\n' "$n"
}

# trash_path PATH [quiet] : move one file/folder into the trash and record it
trash_path() {
    local p="$1" quiet="${2:-}" id size type parent
    p="$(realpath -s -- "$p" 2>/dev/null)" || { msg_err "Invalid path."; return 1; }
    if [[ ! -e "$p" && ! -L "$p" ]]; then msg_err "Not found: $p"; return 1; fi
    if is_protected "$p"; then msg_err "Protected path, refusing to delete: $p"; return 1; fi
    if [[ "$p" == *$'\n'* || "$p" == *$'\t'* ]]; then
        msg_err "File names with tab/newline characters are not supported: $p"; return 1
    fi
    parent="$(dirname -- "$p")"
    if [[ ! -w "$parent" ]]; then msg_err "Permission denied (cannot modify $parent)"; return 1; fi

    if   [[ -L "$p" ]]; then type="link"
    elif [[ -d "$p" ]]; then type="folder"
    else                     type="file"; fi
    size="$(path_size "$p")"; size="${size:-0}"
    id="$(next_trash_id)"

    if ! mv -- "$p" "$TRASH_FILES/$id" 2>/dev/null; then
        msg_err "Could not move to trash: $p"; return 1
    fi
    printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$id" "$(basename -- "$p")" "$p" "$(date +%s)" "$size" "$type" >> "$INDEX_FILE"
    log_action "TRASH $id $p"
    [[ -z "$quiet" ]] && msg_ok "Moved to trash: $p  (ID $id, $(human_size "$size"))"
    return 0
}

# trash_list_confirm ARRAY_NAME "description"
# Shows the files found, asks once, and moves them all to trash.
trash_list_confirm() {
    local -n __files="$1"
    local what="$2" total=0 ok=0 fail=0 f s i
    if (( ${#__files[@]} == 0 )); then msg_info "No $what found."; return; fi

    echo "${BOLD}Found ${#__files[@]} $what:${RESET}"
    for i in "${!__files[@]}"; do
        s="$(path_size "${__files[$i]}")"; total=$((total + ${s:-0}))
        (( i < 25 )) && printf "  %3d. %-48s %8s\n" $((i + 1)) "${__files[$i]}" "$(human_size "${s:-0}")"
    done
    (( ${#__files[@]} > 25 )) && echo "  ... and $(( ${#__files[@]} - 25 )) more"
    echo "  Total size: $(human_size "$total")"
    echo
    confirm "Move all ${#__files[@]} item(s) to trash?" || { msg_info "Cancelled. Nothing deleted."; return; }
    for f in "${__files[@]}"; do
        if trash_path "$f" quiet; then ok=$((ok + 1)); else fail=$((fail + 1)); fi
    done
    msg_ok "$ok item(s) moved to trash ($(human_size "$total")). Use 'Trash Manager' to restore."
    (( fail > 0 )) && msg_warn "$fail item(s) could not be deleted."
}

check_dependencies() {
    local c missing=0
    for c in find mv rm du awk md5sum realpath numfmt date stat sort; do
        command -v "$c" >/dev/null 2>&1 || { msg_err "Required command not found: $c"; missing=1; }
    done
    if (( BASH_VERSINFO[0] < 4 || (BASH_VERSINFO[0] == 4 && BASH_VERSINFO[1] < 4) )); then
        msg_err "Bash 4.4 or newer is required."; missing=1
    fi
    return "$missing"
}
