#!/usr/bin/env bash
# =================================================================
#  modules/delete.sh
#  Delete operations: single item, by extension, older than N days,
#  empty files/folders. Everything goes to the trash first.
#  Developed by: M. M. Abir Anjum Aongkon (20255103272)
# =================================================================

# ask_recursive varname : sets "" (current folder only) or "yes"
ask_recursive() {
    if confirm "Also search inside sub-folders?"; then printf -v "$1" 'yes'; else printf -v "$1" ''; fi
}

# find_into ARRAY DIR RECURSIVE find-tests...  -> fills ARRAY with matches (safe for spaces)
find_into() {
    local -n __out="$1"; local dir="$2" rec="$3"; shift 3
    local depth=(-maxdepth 1)
    [[ -n "$rec" ]] && depth=()
    mapfile -d '' -t __out < <(find "$dir" -mindepth 1 "${depth[@]}" "$@" -print0 2>/dev/null | sort -z)
}

safe_delete_item() {
    print_header "Safe Delete a File or Folder"
    local p type size
    while true; do
        ask_path p "Path of file/folder to delete" || return
        is_protected "$p" || break
        msg_err "This is a protected path and cannot be deleted: $p"
    done
    if [[ -d "$p" && ! -L "$p" ]]; then type="Folder ($(find "$p" -mindepth 1 2>/dev/null | wc -l) items inside)"
    else type="File"; fi
    size="$(path_size "$p")"
    echo
    echo "  Path : $p"
    echo "  Type : $type"
    echo "  Size : $(human_size "${size:-0}")"
    echo "  Last modified: $(date -r "$p" '+%F %T' 2>/dev/null)"
    echo
    confirm "Move this to trash?" || { msg_info "Cancelled."; return; }
    trash_path "$p"
}

delete_by_extension() {
    print_header "Delete Files by Extension"
    local dir ext rec
    local -a found
    ask_path dir "Folder to search in" dir || return
    while true; do
        prompt "File extension without dot (e.g. log, tmp, bak, q = cancel): " ext
        is_cancel "$ext" && return
        ext="${ext#.}"
        [[ "$ext" =~ ^[A-Za-z0-9]{1,10}$ ]] && break
        msg_err "Extension must be 1-10 letters/digits, e.g. tmp"
    done
    ask_recursive rec
    find_into found "$dir" "$rec" -type f -iname "*.$ext"
    echo
    trash_list_confirm found ".$ext file(s)"
}

delete_old_files() {
    print_header "Delete Files Older Than N Days"
    local dir days rec
    local -a found
    ask_path dir "Folder to search in" dir || return
    ask_number days "Delete files not modified for more than how many days" 1 3650 || return
    ask_recursive rec
    find_into found "$dir" "$rec" -type f -mtime "+$((days - 1))"
    echo
    trash_list_confirm found "file(s) older than $days day(s)"
}

delete_empty() {
    print_header "Delete Empty Files and Folders"
    local dir rec
    local -a files folders all
    ask_path dir "Folder to clean" dir || return
    ask_recursive rec
    find_into files   "$dir" "$rec" -type f -empty
    find_into folders "$dir" "$rec" -type d -empty
    all=("${files[@]}" "${folders[@]}")
    echo
    msg_info "${#files[@]} empty file(s) and ${#folders[@]} empty folder(s)."
    trash_list_confirm all "empty item(s)"
}
