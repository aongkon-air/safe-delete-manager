#!/usr/bin/env bash
# =================================================================
#  modules/trash.sh
#  Trash manager: view, search, restore, permanent delete,
#  empty trash, auto-clean, statistics, activity log.
#  Developed by: M. M. Abir Anjum Aongkon (20255103272)
# =================================================================

trash_count() { awk 'NR > 1' "$INDEX_FILE" | wc -l; }

trash_field() {   # id column
    awk -F'\t' -v id="$1" -v c="$2" 'NR > 1 && $1 == id { print $c; exit }' "$INDEX_FILE"
}

remove_index_entry() {
    local tmp
    tmp="$(mktemp "$INDEX_FILE.XXXX")" || return 1
    awk -F'\t' -v id="$1" 'NR == 1 || $1 != id' "$INDEX_FILE" > "$tmp" && mv "$tmp" "$INDEX_FILE"
}

# print_trash_table [keyword]
print_trash_table() {
    printf "%s%-6s %-20s %-30s %-16s %9s%s\n" "$BOLD" "ID" "Name" "Original folder" "Deleted on" "Size" "$RESET"
    print_line 85
    awk -F'\t' -v k="${1:-}" '
        function hs(b) { if (b >= 1048576) return sprintf("%.1f MB", b / 1048576); if (b >= 1024) return sprintf("%.1f KB", b / 1024); return b " B" }
        NR > 1 && (k == "" || index(tolower($2), tolower(k)) || index(tolower($3), tolower(k))) {
            dir = $3; sub(/\/[^\/]*$/, "", dir); if (dir == "") dir = "/"
            if (length(dir) > 30) dir = "..." substr(dir, length(dir) - 26)
            cmd = "date -d @" $4 " \"+%F %H:%M\""; cmd | getline when; close(cmd)
            s = $5; u = "B"
            if (s >= 1073741824) { s /= 1073741824; u = "G" } else if (s >= 1048576) { s /= 1048576; u = "M" } else if (s >= 1024) { s /= 1024; u = "K" }
            size = (u == "B") ? sprintf("%d B", s) : sprintf("%.1f %sB", s, u)
            printf "%-6s %-20.20s %-30s %-16s %9s\n", $1, ($6 == "folder" ? $2 "/" : $2), dir, when, size
            n++; t += $5
        }
        END {
            if (!n) { print "  (nothing found)"; exit }
            printf "\n%d item(s), total %s\n", n, hs(t)
        }' "$INDEX_FILE"
}

# ask_trash_id varname
ask_trash_id() {
    local __var="$1" __id
    while true; do
        prompt "Trash ID (e.g. T0001, l = list, q = cancel): " __id
        __id="${__id^^}"
        case "$__id" in
            Q) return 1 ;;
            L) print_trash_table; continue ;;
        esac
        if [[ ! "$__id" =~ ^T[0-9]{4,}$ ]]; then msg_err "Invalid ID format. Example: T0001"; continue; fi
        if [[ -z "$(trash_field "$__id" 1)" ]]; then msg_err "No item with ID $__id in trash."; continue; fi
        printf -v "$__var" '%s' "$__id"; return 0
    done
}

# restore_id ID : move item back to its original place
restore_id() {
    local id="$1" orig target parent stored
    orig="$(trash_field "$id" 3)"
    stored="$TRASH_FILES/$id"
    if [[ ! -e "$stored" && ! -L "$stored" ]]; then
        msg_err "Trash data for $id is missing. Removing broken entry."
        remove_index_entry "$id"; return 1
    fi
    target="$orig"
    parent="$(dirname -- "$orig")"
    if [[ ! -d "$parent" ]]; then
        msg_warn "Original folder no longer exists: $parent"
        mkdir -p -- "$parent" 2>/dev/null || { msg_err "Cannot recreate $parent"; return 1; }
        msg_info "Folder recreated."
    fi
    if [[ -e "$target" || -L "$target" ]]; then
        target="${orig}.restored_$id"
        msg_warn "A file already exists at the original path. Restoring as: $(basename -- "$target")"
    fi
    if ! mv -- "$stored" "$target" 2>/dev/null; then
        msg_err "Restore failed (permission denied?): $target"; return 1
    fi
    remove_index_entry "$id"
    log_action "RESTORE $id $target"
    msg_ok "Restored $id -> $target"
}

restore_item() {
    print_header "Restore from Trash"
    (( $(trash_count) == 0 )) && { msg_info "Trash is empty."; return; }
    print_trash_table; echo
    local id
    ask_trash_id id || return
    restore_id "$id"
}

restore_all() {
    print_header "Restore Everything"
    local n id ok=0
    n="$(trash_count)"
    (( n == 0 )) && { msg_info "Trash is empty."; return; }
    confirm "Restore all $n item(s) to their original places?" || { msg_info "Cancelled."; return; }
    for id in $(awk -F'\t' 'NR > 1 { print $1 }' "$INDEX_FILE"); do
        restore_id "$id" && ok=$((ok + 1))
    done
    msg_ok "$ok of $n item(s) restored."
}

delete_forever() {
    print_header "Delete Permanently"
    (( $(trash_count) == 0 )) && { msg_info "Trash is empty."; return; }
    print_trash_table; echo
    local id
    ask_trash_id id || return
    msg_warn "This cannot be undone."
    confirm "Permanently delete $id ($(trash_field "$id" 2))?" || { msg_info "Cancelled."; return; }
    rm -rf -- "${TRASH_FILES:?}/$id" && remove_index_entry "$id"
    log_action "PERMANENT_DELETE $id"
    msg_ok "$id permanently deleted."
}

empty_trash() {
    print_header "Empty Trash"
    local n ans
    n="$(trash_count)"
    (( n == 0 )) && { msg_info "Trash is already empty."; return; }
    msg_warn "All $n item(s) will be deleted forever. This cannot be undone."
    prompt "Type YES (capital) to confirm: " ans
    [[ "$ans" == "YES" ]] || { msg_info "Cancelled."; return; }
    rm -rf -- "${TRASH_FILES:?}"/* 2>/dev/null
    echo "$INDEX_HEADER" > "$INDEX_FILE"
    log_action "EMPTY_TRASH $n items"
    msg_ok "Trash emptied ($n item(s) removed)."
}

auto_clean() {
    print_header "Auto-Clean Old Trash Items"
    local days cutoff id n=0
    local -a old
    ask_number days "Permanently delete trash items older than how many days" 1 365 || return
    cutoff=$(( $(date +%s) - days * 86400 ))
    mapfile -t old < <(awk -F'\t' -v c="$cutoff" 'NR > 1 && $4 < c { print $1 }' "$INDEX_FILE")
    (( ${#old[@]} == 0 )) && { msg_info "No trash item is older than $days day(s)."; return; }
    confirm "Permanently delete ${#old[@]} item(s) older than $days day(s)?" || { msg_info "Cancelled."; return; }
    for id in "${old[@]}"; do
        rm -rf -- "${TRASH_FILES:?}/$id" && remove_index_entry "$id" && n=$((n + 1))
    done
    log_action "AUTO_CLEAN $n items older than $days days"
    msg_ok "$n old item(s) removed from trash."
}

trash_stats() {
    print_header "Trash Statistics"
    echo "  Trash location : $TRASH_DIR"
    awk -F'\t' '
        function hs(b) { if (b >= 1048576) return sprintf("%.1f MB", b / 1048576); if (b >= 1024) return sprintf("%.1f KB", b / 1024); return b " B" }
        NR > 1 { n++; t += $5; c[$6]++; if (!old || $4 < old) { old = $4; on = $2 } if ($5 > big) { big = $5; bn = $2 } }
        END {
            printf "  Items in trash : %d (files: %d, folders: %d, links: %d)\n", n, c["file"], c["folder"], c["link"]
            printf "  Total size     : %s\n", hs(t)
            if (n) {
                cmd = "date -d @" old " +%F"; cmd | getline d; close(cmd)
                printf "  Oldest item    : %s (deleted %s)\n", on, d
                printf "  Biggest item   : %s (%s)\n", bn, hs(big)
            }
        }' "$INDEX_FILE"
    echo "  Total deletes  : $(grep -c ' | TRASH ' "$LOG_FILE")"
    echo "  Total restores : $(grep -c ' | RESTORE ' "$LOG_FILE")"
}

trash_menu() {
    local c kw
    while true; do
        print_header "Trash Manager"
        echo "  Items in trash: $(trash_count)"
        print_line 58
        cat <<EOF
  1. View trash
  2. Search in trash
  3. Restore an item
  4. Restore everything
  5. Delete an item permanently
  6. Empty trash
  7. Auto-clean (delete items older than N days)
  8. Trash statistics
  9. View activity log
  0. Back to main menu
EOF
        prompt "Enter your choice: " c
        case "$c" in
            1) print_header "Trash"; print_trash_table ;;
            2) print_header "Search Trash"; prompt "Search by name or path: " kw
               if [[ -n "$kw" ]]; then echo; print_trash_table "$kw"; else msg_err "Keyword cannot be empty."; fi ;;
            3) restore_item ;;
            4) restore_all ;;
            5) delete_forever ;;
            6) empty_trash ;;
            7) auto_clean ;;
            8) trash_stats ;;
            9) print_header "Activity Log (last 20)"
               if [[ -s "$LOG_FILE" ]]; then tail -n 20 "$LOG_FILE"; else msg_info "Log is empty."; fi ;;
            0) return ;;
            *) msg_err "Invalid choice '$c'. Please enter 0-9." ;;
        esac
        pause
    done
}
