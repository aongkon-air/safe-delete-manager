#!/usr/bin/env bash
# =================================================================
#  main.sh - Entry point of Safe Delete Manager
#  A menu-driven Bash tool that deletes files safely (to a trash
#  folder), finds unwanted files and restores deleted ones.
#  CSE 210 Operating Systems Lab
#  Developed by: M. M. Abir Anjum Aongkon (20255103272) - Team Leader
# =================================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

for f in lib/common.sh modules/delete.sh modules/finder.sh modules/trash.sh modules/help.sh; do
    if [[ ! -r "$SCRIPT_DIR/$f" ]]; then
        echo "[ERROR] Missing required file: $f" >&2; exit 1
    fi
    # shellcheck source=/dev/null
    source "$SCRIPT_DIR/$f"
done

trap 'echo; msg_info "Interrupted. Goodbye!"; exit 130' INT

main_menu() {
    local c
    while true; do
        print_header "Main Menu"
        echo "  Trash: $(trash_count) item(s)   |   $(date '+%d %b %Y, %I:%M %p')"
        print_line 58
        cat <<EOF
  1. Safe delete a file or folder
  2. Delete files by extension (.tmp, .log ...)
  3. Delete files older than N days
  4. Delete empty files and folders
  5. Find and delete large files
  6. Find and delete duplicate files
  7. Trash Manager (view / restore / empty)
  8. Help
  9. About
  0. Exit
EOF
        prompt "Enter your choice: " c
        case "$c" in
            1) safe_delete_item ;;
            2) delete_by_extension ;;
            3) delete_old_files ;;
            4) delete_empty ;;
            5) find_large_files ;;
            6) find_duplicates ;;
            7) trash_menu; continue ;;
            8) show_help ;;
            9) show_about ;;
            0) msg_info "Goodbye!"; exit 0 ;;
            *) msg_err "Invalid choice '$c'. Please enter 0-9." ;;
        esac
        pause
    done
}

check_dependencies || exit 1
init_trash || exit 1

case "${1:-}" in
    "")          main_menu ;;
    -h|--help)   show_help ;;
    -v|--version) echo "$APP_NAME v$APP_VERSION" ;;
    -l|--list)   print_trash_table ;;
    -d|--delete)
        shift
        (( $# == 0 )) && { msg_err "Give at least one path. Example: ./main.sh -d old.txt"; exit 1; }
        status=0
        for p in "$@"; do trash_path "$p" || status=1; done
        exit "$status" ;;
    -r|--restore)
        id="${2^^}"
        if [[ ! "$id" =~ ^T[0-9]{4,}$ ]]; then msg_err "Give a valid trash ID. Example: ./main.sh -r T0001"; exit 1; fi
        [[ -z "$(trash_field "$id" 1)" ]] && { msg_err "No item with ID $id in trash."; exit 1; }
        restore_id "$id" ;;
    *)  msg_err "Unknown option: $1"; echo "Use ./main.sh -h for help."; exit 1 ;;
esac
