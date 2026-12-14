#!/usr/bin/env bash
# =================================================================
#  setup_sample.sh
#  Creates a sample folder "test_area" with different kinds of
#  files so every feature of the tool can be tested safely.
#  Developed by: M. M. Abir Anjum Aongkon (20255103272)
# =================================================================

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/test_area"

if [[ -d "$DIR" ]]; then
    read -r -p "test_area already exists. Recreate it? [y/N]: " ans
    [[ "$ans" =~ ^[Yy]$ ]] || { echo "Cancelled."; exit 0; }
    rm -rf -- "$DIR"
fi

mkdir -p "$DIR"/{documents,downloads,logs,photos,empty_folder,projects/old_project}

# normal files
echo "Operating Systems lab notes" > "$DIR/documents/notes.txt"
echo "Bash project report draft"   > "$DIR/documents/report draft.txt"
echo "print('hello')"              > "$DIR/projects/main.py"

# temporary and backup files
for i in 1 2 3; do echo "temp data $i" > "$DIR/downloads/cache_$i.tmp"; done
echo "old version" > "$DIR/documents/notes.bak"

# old log files (modified 40 and 90 days ago)
for i in 1 2 3; do
    echo "log entry $i" > "$DIR/logs/app_$i.log"
    touch -d "$((i * 30 + 10)) days ago" "$DIR/logs/app_$i.log"
done
echo "today's log" > "$DIR/logs/today.log"

# empty files
touch "$DIR/downloads/empty_file.txt" "$DIR/projects/old_project/blank.md"

# duplicate files (same content, different names)
echo "Holiday photo data 12345" > "$DIR/photos/beach.jpg"
cp "$DIR/photos/beach.jpg" "$DIR/photos/beach (copy).jpg"
cp "$DIR/photos/beach.jpg" "$DIR/downloads/beach.jpg"

# large files
dd if=/dev/zero of="$DIR/downloads/movie.mp4"     bs=1M count=12 status=none
dd if=/dev/zero of="$DIR/downloads/installer.iso" bs=1M count=6  status=none

echo "Sample folder created: $DIR"
find "$DIR" | sed "s|$DIR|test_area|" | sort
