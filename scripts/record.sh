#!/usr/bin/env bash
# ==============================================================================
# DeloWay Screen Recorder Utility
# Uses wf-recorder for high performance Wayland screen recording.
# Supports: MP4 video and animated GIF (via ffmpeg palettegen).
# ==============================================================================

ACTION="${1:-status}"
MODE="${2:-area}"     # area | full
FORMAT="${3:-mp4}"    # mp4 | gif
AUDIO="${4:-false}"   # audio | false

SAVE_DIR="$HOME/Videos/Recordings"
mkdir -p "$SAVE_DIR"

STATE_FILE="/tmp/deloway-record.json"

is_recording() {
    if [ -f "$STATE_FILE" ]; then
        local pid
        pid=$(jq -r '.pid // empty' "$STATE_FILE" 2>/dev/null)
        if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then
            return 0
        fi
    fi
    if pgrep -x wf-recorder >/dev/null 2>&1; then
        return 0
    fi
    return 1
}

notify_record() {
    local title="$1"
    local body="$2"
    if command -v notify-send >/dev/null 2>&1; then
        notify-send -a "DeloWay" -h string:x-canonical-private-synchronous:screenrecord "$title" "$body"
    fi
}

case "$ACTION" in
    toggle)
        if is_recording; then
            "$0" stop
        else
            "$0" start "$MODE" "$FORMAT" "$AUDIO"
        fi
        ;;

    start|start-area|start-full)
        if is_recording; then
            echo "ALREADY_RECORDING"
            exit 0
        fi

        [ "$ACTION" = "start-full" ] && MODE="full"
        [ "$ACTION" = "start-area" ] && MODE="area"

        GEOM=""
        if [ "$MODE" = "area" ]; then
            SLURP_BORDER="ffffffee"
            SLURP_BG="00000088"
            SLURP_SELECTION="ffffff22"
            GEOM=$(slurp -d -c "$SLURP_BORDER" -b "$SLURP_BG" -B "$SLURP_SELECTION" 2>/dev/null)
            if [ -z "$GEOM" ]; then
                echo "CANCELLED"
                exit 0
            fi
        fi

        TIMESTAMP="$(date +'%Y-%m-%d_%H-%M-%S')"
        FINAL_PATH="$SAVE_DIR/Recording_${TIMESTAMP}.${FORMAT}"
        TEMP_VIDEO="/tmp/deloway_rec_${TIMESTAMP}.mp4"

        RECORD_TARGET="$FINAL_PATH"
        [ "$FORMAT" = "gif" ] && RECORD_TARGET="$TEMP_VIDEO"

        CMD=(wf-recorder -f "$RECORD_TARGET")
        [ -n "$GEOM" ] && CMD+=(-g "$GEOM")
        if [ "$AUDIO" = "audio" ] || [ "$AUDIO" = "true" ]; then
            CMD+=(--audio)
        fi
        CMD+=(--pixel-format yuv420p)

        "${CMD[@]}" >/dev/null 2>&1 &
        REC_PID=$!

        sleep 0.3
        if ! kill -0 "$REC_PID" 2>/dev/null; then
            echo "FAILED_TO_START"
            exit 1
        fi

        cat <<EOF > "$STATE_FILE"
{
  "pid": $REC_PID,
  "format": "$FORMAT",
  "finalPath": "$FINAL_PATH",
  "tempVideo": "$TEMP_VIDEO",
  "startTime": $(date +%s)
}
EOF
        echo "RECORDING_STARTED $REC_PID $FINAL_PATH"
        ;;

    stop)
        if ! is_recording; then
            rm -f "$STATE_FILE"
            echo "NOT_RECORDING"
            exit 0
        fi

        REC_PID=$(jq -r '.pid // empty' "$STATE_FILE" 2>/dev/null)
        FMT=$(jq -r '.format // "mp4"' "$STATE_FILE" 2>/dev/null)
        FINAL_PATH=$(jq -r '.finalPath // empty' "$STATE_FILE" 2>/dev/null)
        TEMP_VIDEO=$(jq -r '.tempVideo // empty' "$STATE_FILE" 2>/dev/null)

        if [ -n "$REC_PID" ]; then
            kill -INT "$REC_PID" 2>/dev/null
            wait "$REC_PID" 2>/dev/null
        fi
        pkill -INT -x wf-recorder 2>/dev/null
        sleep 0.5

        if [ "$FMT" = "gif" ] && [ -f "$TEMP_VIDEO" ]; then
            # High quality 2-pass GIF encoding
            ffmpeg -y -i "$TEMP_VIDEO" -vf "fps=15,scale=flags=lanczos,split[s0][s1];[s0]palettegen=max_colors=128[p];[s1][p]paletteuse=dither=bayer" "$FINAL_PATH" >/dev/null 2>&1
            rm -f "$TEMP_VIDEO"
        fi

        rm -f "$STATE_FILE"
        echo "RECORDING_SAVED $FINAL_PATH"
        notify_record "DeloWay Screen Recording" "Saved to $(basename "$FINAL_PATH")"
        ;;

    status)
        if is_recording; then
            START_TIME=$(jq -r '.startTime // 0' "$STATE_FILE" 2>/dev/null)
            NOW=$(date +%s)
            ELAPSED=$((NOW - START_TIME))
            echo "RECORDING $ELAPSED"
        else
            echo "IDLE"
        fi
        ;;

    *)
        echo "Usage: $0 {start|start-area|start-full|toggle|stop|status} [area|full] [mp4|gif] [audio]"
        exit 1
        ;;
esac
