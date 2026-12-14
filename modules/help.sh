#!/usr/bin/env bash
# =================================================================
#  modules/help.sh
#  Help and About screens
#  Developed by: M. M. Abir Anjum Aongkon (20255103272)
# =================================================================

show_help() {
    print_header "Help"
    cat <<EOF
  How this tool works
  -------------------
  Nothing is deleted directly. Every deleted file or folder is moved
  to the trash folder first, so it can be restored later.

  Trash location: $TRASH_DIR

  Tips
  - Type a path like /home/user/Downloads or ~/Downloads
  - Type q at any question to cancel
  - System folders (/, /etc, /usr, home folder ...) are protected
  - Items stay in the trash until you empty it or auto-clean it

  Command-line usage
    ./main.sh                 Start the menu
    ./main.sh -d FILE...      Move files/folders to trash
    ./main.sh -l              List trash
    ./main.sh -r ID           Restore an item (e.g. T0001)
    ./main.sh -h              Show help
EOF
}

show_about() {
    print_header "About"
    echo "  $APP_NAME v$APP_VERSION"
    echo "  CSE 210: Operating Systems Lab - Bash Project"
    echo "  A safe file deletion tool with trash and restore."
}
