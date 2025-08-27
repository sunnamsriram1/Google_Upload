#!/data/data/com.termux/files/usr/bin/bash
# ☁️ Google Drive Manager v5 (Dialog + fzf Picker + Top10 Upgrades)
# Requirements: rclone, dialog, coreutils, grep, (fzf optional), tar, pv(optional)

REMOTE="gdrive"
LOCAL_DIR="$HOME/MyDrive"
LOG_FILE="$HOME/.gdrive_manager.log"
mkdir -p "$LOCAL_DIR"

# ---------- Helper: Log ----------
log_action() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1" >> "$LOG_FILE"
}

# ---------- Auto chunk size ----------
auto_chunk() {
    SRC="$1"
    if [ -f "$SRC" ]; then
        max_file=$(stat -c%s "$SRC")
    else
        max_file=$(find "$SRC" -type f -printf "%s\n" 2>/dev/null | sort -nr | head -n1)
    fi
    [ -z "$max_file" ] && max_file=0

    if [ "$max_file" -le $((100*1024*1024)) ]; then
        CHUNK="256M"
    elif [ "$max_file" -le $((1024*1024*1024)) ]; then
        CHUNK="512M"
    else
        CHUNK="1G"
    fi
    echo "$CHUNK"
}

# ---------- Dialog / fzf Helpers ----------
ask_input() { dialog --stdout --inputbox "$1" 8 70 "$2"; }
msg_box() { dialog --msgbox "$1" 7 60; }

pick_file() {
    if command -v fzf >/dev/null 2>&1; then
        find "$HOME" -type f 2>/dev/null | fzf --prompt="📂 Pick File: "
    else
        ask_input "Enter File Path:" "$HOME/"
    fi
}

pick_folder() {
    if command -v fzf >/dev/null 2>&1; then
        find "$HOME" -type d 2>/dev/null | fzf --prompt="📂 Pick Folder: "
    else
        ask_input "Enter Folder Path:" "$HOME/"
    fi
}

# ---------- Validate Remote ----------
validate_remote() {
    rclone listremotes | grep -q "^$REMOTE:"
    if [ $? -ne 0 ]; then
        msg_box "❌ Remote $REMOTE not found. Please configure with: rclone config"
        REMOTE=$(ask_input "Enter Valid Remote Name:" "")
    fi
}

# ---------- Archive Option ----------
archive_and_upload() {
    SRC="$1"
    REMOTE_PATH="$2"
    ARCHIVE="/tmp/$(basename "$SRC").tar.gz"
    tar -czf "$ARCHIVE" -C "$(dirname "$SRC")" "$(basename "$SRC")"
    CHUNK=$(auto_chunk "$ARCHIVE")
    clear
    echo "🔹 Chunk size: $CHUNK"
    rclone copy "$ARCHIVE" "$REMOTE:$REMOTE_PATH" --progress --transfers=4 --checkers=8 --drive-chunk-size=$CHUNK
    log_action "Archive uploaded: $ARCHIVE -> $REMOTE:$REMOTE_PATH"
    rm -f "$ARCHIVE"
    msg_box "✅ Folder archived & uploaded"
}

# ---------- Search Remote ----------
search_remote() {
    PATTERN=$(ask_input "Enter search keyword:" "")
    TMP=$(mktemp)
    rclone lsf "$REMOTE:" --recursive | grep -i "$PATTERN" > "$TMP"
    dialog --title "🔍 Search Results for $PATTERN" --textbox "$TMP" 20 70
    rm -f "$TMP"
}

# ---------- Menu ----------
while true; do
    validate_remote
    choice=$(dialog --clear --stdout \
        --title "☁️ Google Drive Manager (Upgraded v5)" \
        --menu "Remote: $REMOTE\nChoose action:" 22 75 12 \
        1 "📤 Upload File" \
        2 "📂 Upload Folder" \
        3 "📥 Download File" \
        4 "📂 Download Folder" \
        5 "📦 Archive + Upload Folder" \
        6 "🔄 Sync Local <-> Remote" \
        7 "❌ Safe Delete (Trash)" \
        8 "📂 List Remote Files" \
        9 "🔍 Search Remote Files" \
        10 "⚙️ Change Remote (current: $REMOTE)" \
        11 "📜 View Logs" \
        12 "🚪 Exit")

    case "$choice" in
        1)  # Upload File
            FILE=$(pick_file)
            REMOTE_PATH=$(ask_input "Remote Path (inside $REMOTE:)" "")
            [ -z "$FILE" ] && continue
            CHUNK=$(auto_chunk "$FILE")
            clear
            echo "🔹 Chunk size: $CHUNK"
            rclone copy "$FILE" "$REMOTE:$REMOTE_PATH" --progress --transfers=4 --checkers=8 --retries=3 --low-level-retries=5 --ignore-existing --drive-chunk-size=$CHUNK
            log_action "File uploaded: $FILE -> $REMOTE:$REMOTE_PATH"
            msg_box "✅ File uploaded with chunk $CHUNK"
            ;;
        2)  # Upload Folder
            LOCAL_DIR_PATH=$(pick_folder)
            REMOTE_DIR=$(ask_input "Remote Folder Path (inside $REMOTE:)" "")
            [ -z "$LOCAL_DIR_PATH" ] && continue
            CHUNK=$(auto_chunk "$LOCAL_DIR_PATH")
            clear
            echo "🔹 Chunk size: $CHUNK"
            rclone copy "$LOCAL_DIR_PATH" "$REMOTE:$REMOTE_DIR" --progress --create-empty-src-dirs --transfers=4 --checkers=8 --retries=3 --low-level-retries=5 --ignore-existing --drive-chunk-size=$CHUNK
            log_action "Folder uploaded: $LOCAL_DIR_PATH -> $REMOTE:$REMOTE_DIR"
            msg_box "✅ Folder uploaded with chunk $CHUNK"
            ;;
        3)  # Download File
            REMOTE_FILE=$(ask_input "Remote File Path (inside $REMOTE:)" "")
            LOCAL_SAVE=$(pick_folder)
            [ -z "$REMOTE_FILE" ] && continue
            mkdir -p "$LOCAL_SAVE"
            clear
            rclone copy "$REMOTE:$REMOTE_FILE" "$LOCAL_SAVE" --progress --transfers=4 --checkers=8 --retries=3 --low-level-retries=5
            log_action "File downloaded: $REMOTE:$REMOTE_FILE -> $LOCAL_SAVE"
            msg_box "✅ File downloaded to $LOCAL_SAVE"
            ;;
        4)  # Download Folder
            REMOTE_FOLDER=$(ask_input "Remote Folder Path (inside $REMOTE:)" "")
            LOCAL_SAVE=$(pick_folder)
            [ -z "$REMOTE_FOLDER" ] && continue
            mkdir -p "$LOCAL_SAVE"
            clear
            rclone copy "$REMOTE:$REMOTE_FOLDER" "$LOCAL_SAVE" --progress --create-empty-src-dirs --transfers=4 --checkers=8 --retries=3 --low-level-retries=5
            log_action "Folder downloaded: $REMOTE:$REMOTE_FOLDER -> $LOCAL_SAVE"
            msg_box "✅ Folder downloaded to $LOCAL_SAVE"
            ;;
        5)  # Archive Upload
            SRC=$(pick_folder)
            REMOTE_DIR=$(ask_input "Remote Folder Path (inside $REMOTE:)" "")
            [ -z "$SRC" ] && continue
            archive_and_upload "$SRC" "$REMOTE_DIR"
            ;;
        6)  # Sync
            SRC=$(pick_folder)
            REMOTE_DIR=$(ask_input "Remote Folder Path (inside $REMOTE:)" "")
            [ -z "$SRC" ] && continue
            clear
            rclone sync "$SRC" "$REMOTE:$REMOTE_DIR" --progress --transfers=4 --checkers=8
            log_action "Synced: $SRC <-> $REMOTE:$REMOTE_DIR"
            msg_box "✅ Synced $SRC with $REMOTE:$REMOTE_DIR"
            ;;
        7)  # Safe Delete
            DEL_PATH=$(ask_input "Remote File/Folder to Delete (Trash):" "")
            [ -z "$DEL_PATH" ] && continue
            dialog --yesno "Move $REMOTE:$DEL_PATH to Trash?" 7 60
            [ $? -eq 0 ] && rclone delete "$REMOTE:$DEL_PATH" --drive-use-trash && log_action "Moved to Trash: $REMOTE:$DEL_PATH" && msg_box "🗑️ Moved $DEL_PATH to Trash"
            ;;
        8)  # List
            TMP=$(mktemp)
            rclone lsl "$REMOTE:" > "$TMP"
            dialog --title "📂 Files in $REMOTE:" --textbox "$TMP" 20 70
            rm -f "$TMP"
            ;;
        9)  # Search Remote
            search_remote
            ;;
        10) # Change Remote
            REMOTE=$(ask_input "Enter Remote Name (example: gdrive, gdrive2):" "$REMOTE")
            ;;
        11) # View Logs
            dialog --title "📜 Logs" --textbox "$LOG_FILE" 20 70
            ;;
        12) # Exit
            clear; exit 0 ;;
    esac
done
