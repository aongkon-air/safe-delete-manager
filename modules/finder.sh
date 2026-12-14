#!/usr/bin/env bash
# =================================================================
#  modules/finder.sh
#  Find large files and duplicate files, then delete the chosen ones.
#  Developed by: M. M. Abir Anjum Aongkon (20255103272)
# =================================================================

# pick_numbers varname count : user types "1 3 5", "2-4", "a" (all) or q
pick_numbers() {
    local __var="$1" count="$2" input tok a b i
    local -A seen=()
    while true; do
        prompt "Select numbers to delete (e.g. 1 3 5 or 2-4, a = all, q = cancel): " input
        is_cancel "$input" && return 1
        [[ -z "$input" ]] && { msg_err "Nothing selected."; continue; }
        if [[ "$input" == "a" || "$input" == "A" ]]; then input="1-$count"; fi
        seen=(); local ok=1
        for tok in ${input//,/ }; do
            if [[ "$tok" =~ ^([0-9]+)-([0-9]+)$ ]]; then a=${BASH_REMATCH[1]}; b=${BASH_REMATCH[2]}
            elif [[ "$tok" =~ ^[0-9]+$ ]]; then a=$tok; b=$tok
            else ok=0; break; fi
            if (( a < 1 || b > count || a > b )); then ok=0; break; fi
            for ((i = a; i <= b; i++)); do seen[$i]=1; done
        done
        if (( ok )); then printf -v "$__var" '%s' "${!seen[*]}"; return 0; fi
        msg_err "Invalid selection '$input'. Use numbers between 1 and $count."
    done
}

find_large_files() {
    print_header "Find and Delete Large Files"
    local dir mb sel i f
    local -a found chosen=()
    ask_path dir "Folder to search in" dir || return
    ask_number mb "Show files bigger than how many MB" 1 100000 || return
    msg_info "Searching..."
    mapfile -d '' -t found < <(find "$dir" -type f -size "+${mb}M" -printf '%s\t%p\0' 2>/dev/null \
                                | sort -z -t $'\t' -k1,1nr | cut -z -f2-)
    if (( ${#found[@]} == 0 )); then msg_info "No file bigger than $mb MB found."; return; fi
    echo
    for i in "${!found[@]}"; do
        printf "  %3d. %9s  %s\n" $((i + 1)) "$(human_size "$(stat -c %s -- "${found[$i]}")")" "${found[$i]}"
    done
    echo
    pick_numbers sel "${#found[@]}" || { msg_info "Cancelled."; return; }
    for i in $sel; do chosen+=("${found[$((i - 1))]}"); done
    echo
    trash_list_confirm chosen "selected large file(s)"
}

find_duplicates() {
    print_header "Find and Delete Duplicate Files"
    local dir f h size key i
    local -a files dupes=()
    local -A first=()
    ask_path dir "Folder to search in" dir || return
    msg_info "Checking file contents (md5sum)..."
    mapfile -d '' -t files < <(find "$dir" -type f -size +0 -print0 2>/dev/null | sort -z)

    for f in "${files[@]}"; do
        [[ -r "$f" ]] || continue
        size="$(stat -c %s -- "$f")"
        h="$(md5sum < "$f" | cut -d' ' -f1)"
        key="$size:$h"
        if [[ -z "${first[$key]:-}" ]]; then
            first[$key]="$f"
        else
            dupes+=("$f")
            echo "  ${YELLOW}DUPLICATE${RESET} $f"
            echo "      same as ${first[$key]}"
        fi
    done
    echo
    if (( ${#dupes[@]} == 0 )); then msg_ok "No duplicate files found in ${#files[@]} file(s)."; return; fi
    msg_info "The first copy of each file is kept. Only the extra copies are deleted."
    trash_list_confirm dupes "duplicate file(s)"
}
