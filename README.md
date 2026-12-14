# Safe Delete Manager

A menu-driven **Bash** tool for deleting files safely on Linux. Instead of removing files permanently with `rm`, it moves them to a **trash folder**, so any mistake can be undone. It also finds unwanted files (temporary files, old files, empty files, large files and duplicates) and cleans them up.

> CSE 210: Operating Systems Lab — Bash Project

## Problem Statement

`rm` in Linux deletes files permanently. There is no recycle bin, so one wrong command can delete important work forever. At the same time, folders like Downloads slowly fill up with temporary files, old logs, duplicates and huge files that are hard to find by hand.

**Safe Delete Manager** solves both problems: it deletes safely with a restore option, and it helps find and remove unwanted files.

## Features

**Deleting**
- Safe delete any file or folder (shows type, size and date before asking)
- Delete files by extension (`.tmp`, `.log`, `.bak` ...)
- Delete files older than N days
- Delete empty files and empty folders
- Find large files (bigger than N MB) and delete the selected ones (`1 3`, `2-4`, `a`)
- Find duplicate files by content (`md5sum`), keep the first copy, delete the rest
- Option to search only the given folder or inside sub-folders too

**Trash Manager**
- View and search the trash
- Restore one item or everything to the original location
- If the original folder was deleted, it is recreated
- If a file with the same name exists, the item is restored as `name.restored_ID` (nothing is overwritten)
- Delete an item permanently, empty the whole trash (must type `YES`)
- Auto-clean items older than N days
- Statistics and activity log

**Safety**
- System folders and everything inside them (`/`, `/etc`, `/usr`, `/home/<user>` ...) are protected
- On WSL, Windows folders are protected too (`/mnt/c`, `/mnt/c/Windows`, `/mnt/c/Program Files`, `/mnt/c/Users/<name>`)
- The tool cannot delete itself or its own trash
- Every bulk delete shows a preview list and total size before asking
- File names with spaces are handled correctly

## Requirements

- Linux (Ubuntu, or WSL on Windows)
- Bash 4.4 or newer
- Standard tools: `find`, `mv`, `rm`, `du`, `awk`, `md5sum`, `realpath`, `numfmt`, `stat`, `sort`

## How to Run

```bash
git clone https://github.com/aongkon-air/safe-delete-manager.git
cd safe-delete-manager
chmod +x main.sh setup_sample.sh lib/*.sh modules/*.sh
./setup_sample.sh      # creates test_area/ with sample files to test on
./main.sh
```

> Windows users: run it inside **WSL** (Ubuntu), not PowerShell.

### Command-line options

```bash
./main.sh                       # interactive menu
./main.sh -d file1 "my file"    # move files/folders to trash
./main.sh -l                    # list trash
./main.sh -r T0001              # restore an item
./main.sh -h                    # help
./main.sh -v                    # version
```

The trash is stored in `~/.safe_trash`. To use another location:
`SAFE_TRASH_DIR=/path/to/trash ./main.sh`

## Directory Structure

```
safe-delete-manager/
├── main.sh            # Entry point: loads modules, main menu, command-line options
├── setup_sample.sh    # Creates test_area/ with sample files for testing
├── lib/
│   └── common.sh      # Settings, input helpers, validation, protected paths, move-to-trash core
├── modules/
│   ├── delete.sh      # Safe delete, delete by extension, old files, empty files/folders
│   ├── finder.sh      # Large file finder, duplicate finder
│   ├── trash.sh       # Trash manager: view, search, restore, permanent delete, stats
│   └── help.sh        # Help and About screens
└── README.md
```

Trash folder (created automatically):

```
~/.safe_trash/
├── files/          # deleted items, stored as T0001, T0002 ...
├── index.tsv       # id, name, original path, delete time, size, type
├── .counter        # last used ID
└── activity.log    # every delete / restore / clean action
```

## How It Works

1. When an item is deleted, its full path is checked against the protected list.
2. It gets a new ID (`T0001`, `T0002` ...) and is moved with `mv` into `~/.safe_trash/files/<ID>`.
3. Its original path, time, size and type are saved in `index.tsv`.
4. Restore reads the original path from the index and moves the item back.

## Bash Concepts Used

Variables, indexed and associative arrays, functions with return codes, `if`/`case`/`while`/`for`, regular expressions (`[[ =~ ]]`), `read -p` input, `printf -v` and `local -n` (name references) to return values, here-documents, process substitution, null-separated file lists (`find -print0`, `mapfile -d ''`) for names with spaces, `trap` for Ctrl+C, `source` for modular code, and tools such as `find` (`-name`, `-mtime`, `-size`, `-empty`), `md5sum`, `awk`, `du`, `stat`, `realpath`, `numfmt`, `sort`, `mv`, `rm`.

## Input Validation and Error Handling

| Input / Situation | Handling |
|---|---|
| Wrong menu choice | Error message, menu shown again |
| Path does not exist | Error, asks again |
| File given where a folder is needed | "Not a directory" error |
| Protected path (`/`, `/etc`, home ...) | Refused |
| Extension like `.t mp` | Only 1–10 letters/digits allowed |
| Days / size not a number or out of range | Error, asks again |
| Wrong selection (`9` when only 2 files) | Error, asks again |
| Wrong trash ID (`abc`, `T9999`) | Format / not found error |
| Restore when file already exists | Restored with a new name |
| Restore when original folder is deleted | Folder recreated |
| No permission | "Permission denied" error |
| Trash index corrupted | Program stops safely |
| `q` at any question | Cancels the action |
| Ctrl+C / Ctrl+D | Exits cleanly |

## Test Cases

Run `./setup_sample.sh` first. All tests below were run on `test_area/`.

| # | Test | Input | Expected Result | Actual Result |
|---|---|---|---|---|
| 1 | Invalid menu choice | `99` | Error: enter 0–9 | Passed |
| 2 | Path that does not exist | `/nope` | "Path does not exist" | Passed |
| 3 | Delete protected path | `/`, `/etc`, `~` | Refused | Passed |
| 4 | Invalid extension | `.t mp` | Error, asks again | Passed |
| 5 | Delete by extension | `test_area/downloads`, `tmp` | 3 `.tmp` files moved to trash | Passed |
| 6 | Invalid number of days | `0`, `abc` | Error, asks again | Passed |
| 7 | Delete files older than 30 days | `test_area`, `30`, sub-folders `y` | 3 old `.log` files moved | Passed |
| 8 | Delete empty items | `test_area`, sub-folders `y` | 2 empty files + 1 empty folder moved | Passed |
| 9 | Large files > 5 MB | `test_area`, `5` | `movie.mp4` (12 MB) and `installer.iso` (6 MB) listed | Passed |
| 10 | Invalid selection | `9` (2 files listed) | Error, asks again | Passed |
| 11 | Duplicate files | `test_area` | 2 extra copies of `beach.jpg` moved, 1 kept | Passed |
| 12 | Restore an item | `T0004` | File back in original folder | Passed |
| 13 | Restore when name already exists | `T0001` | Restored as `notes.bak.restored_T0001` | Passed |
| 14 | Restore after folder was deleted | deleted parent folder | Folder recreated, file restored | Passed |
| 15 | Invalid trash ID | `abc`, `T9999` | Format / not found error | Passed |
| 16 | Empty trash | `yes` then `YES` | First cancelled, second empties trash | Passed |
| 17 | Corrupted trash index | wrong header | Error, program stops | Passed |
| 18 | File name with space | `"report draft.txt"` | Deleted and restored correctly | Passed |

## Team and Contributions

| Member | Name / ID | Contribution |
|---|---|---|
| 1 (Leader) | M. M. Abir Anjum Aongkon / 20255103272 | Project design and all core code: `main.sh` (menu, command-line options), `lib/common.sh` (validation, protected paths, trash core), `modules/delete.sh`, `modules/finder.sh` (large & duplicate finder), `modules/trash.sh` (restore, permanent delete, auto-clean, stats), README |
| 2 | Rafin Ahmed / 20255103269 | `setup_sample.sh` (sample test folder) |
| 3 | Md. Shanto Nayon Ali / 20255103261 | `modules/help.sh` (help and about screens) |
| 4 | Adil Ahmed Rahim / 20255103208 | Test case table and screenshots |

## Limitations

- Only the trash created by this tool is used, not the desktop (GNOME) trash
- File names containing tab or newline characters are not supported
- Duplicate check reads every file, so it can be slow on very large folders
- Single user; no locking if two copies of the tool run at the same time
