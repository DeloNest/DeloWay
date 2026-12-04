#!/usr/bin/env bash
# ==============================================================================
# DeloWay screen recorder (wf-recorder).
#
#   record.sh start [--mode area|full|window] [--audio none|system|mic]
#                   [--format mp4|gif] [--fps 30|60] [--countdown N]
#   record.sh stop | toggle [same options] | status
#   (old form still works: record.sh toggle area mp4 [audio])
#
# `start` stays running for the whole recording and reports on stdout, so the shell
# always knows the state:  SELECTING · COUNTDOWN n · RECORDING_STARTED pid path ·
# RECORDING_SAVED path · CANCELLED · FAILED_TO_START.  `stop` (Super+R, the Notch
# button) sends SIGINT to wf-recorder; the waiting `start` then finishes the file.
#
# Quality: H.264 (libx264, CRF 20, "veryfast"), yuv420p for every player, a fixed
# frame rate; GIF is made from that video with a 2-pass palette (lanczos, 15 fps).
# Sound: "system" records what you hear (the default output's monitor), "mic" the
# default microphone.
# ==============================================================================

ACTION="${1:-status}"; shift || true
MODE="area"; FORMAT="mp4"; AUDIO="none"; FPS="60"; COUNTDOWN="0"

# Old positional form: toggle area mp4 audio
if [ $# -gt 0 ] && [ "${1#--}" = "$1" ]; then
    MODE="${1:-area}"; FORMAT="${2:-mp4}"
    { [ "${3:-}" = "audio" ] || [ "${3:-}" = "true" ]; } && AUDIO="mic"
    set --
fi
while [ $# -gt 0 ]; do
    case "$1" in
        --mode) MODE="$2"; shift 2 ;;
        --audio) AUDIO="$2"; shift 2 ;;
        --format) FORMAT="$2"; shift 2 ;;
        --fps) FPS="$2"; shift 2 ;;
        --countdown) COUNTDOWN="$2"; shift 2 ;;
        *) shift ;;
    esac
done
case "$MODE" in area|full|window) ;; *) MODE="area" ;; esac
case "$FORMAT" in mp4|gif) ;; *) FORMAT="mp4" ;; esac
case "$AUDIO" in none|system|mic) ;; *) AUDIO="none" ;; esac
case "$FPS" in 30|60) ;; *) FPS="60" ;; esac
[[ "$COUNTDOWN" =~ ^[0-9]$ ]] || COUNTDOWN=0

VIDEOS_DIR="$(xdg-user-dir VIDEOS 2>/dev/null)"
# xdg-user-dir answers $HOME when no Videos folder is set: use ~/Videos then.
{ [ -z "$VIDEOS_DIR" ] || [ "$VIDEOS_DIR" = "$HOME" ]; } && VIDEOS_DIR="$HOME/Videos"
SAVE_DIR="$VIDEOS_DIR/Recordings"
STATE_FILE="${XDG_RUNTIME_DIR:-/tmp}/deloway-record.json"
CANCEL_FILE="$STATE_FILE.cancel"      # `stop` during the countdown

rec_pid() {
    [ -f "$STATE_FILE" ] || return 1
    local pid; pid=$(jq -r '.pid // empty' "$STATE_FILE" 2>/dev/null)
    [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null && [ "$(cat /proc/"$pid"/comm 2>/dev/null)" = "wf-recorder" ] && echo "$pid"
}

slurp_style=(-d -c ffffffee -b 00000088 -B ffffff22)

select_geometry() {
    case "$MODE" in
        area)
            slurp "${slurp_style[@]}" 2>/dev/null ;;
        window)
            # Click a window of the visible workspaces.
            local ws
            ws=$(hyprctl -j monitors | jq -r '[.[].activeWorkspace.id] | join(",")')
            hyprctl -j clients | jq -r --arg ws ",$ws," \
                '.[] | select(.mapped and (.hidden|not) and ($ws | contains("," + (.workspace.id|tostring) + ","))) |
                 "\(.at[0]),\(.at[1]) \(.size[0])x\(.size[1])"' \
                | slurp -r "${slurp_style[@]}" 2>/dev/null ;;
    esac
}

case "$ACTION" in
    toggle)
        if [ -n "$(rec_pid)" ]; then exec "$0" stop; fi
        exec "$0" start --mode "$MODE" --audio "$AUDIO" --format "$FORMAT" --fps "$FPS" --countdown "$COUNTDOWN"
        ;;

    start)
        if [ -n "$(rec_pid)" ]; then echo "ALREADY_RECORDING"; exit 0; fi
        command -v wf-recorder >/dev/null || { echo "FAILED_TO_START wf-recorder-missing"; exit 1; }
        mkdir -p "$SAVE_DIR"
        rm -f "$CANCEL_FILE"

        CMD=(wf-recorder)
        if [ "$MODE" = "full" ]; then
            OUT=$(hyprctl -j monitors | jq -r '.[] | select(.focused) | .name')
            [ -n "$OUT" ] && CMD+=(-o "$OUT")
        else
            echo "SELECTING"
            GEOM=$(select_geometry)
            if [ -z "$GEOM" ]; then echo "CANCELLED"; exit 0; fi
            CMD+=(-g "$GEOM")
        fi

        for ((i = COUNTDOWN; i > 0; i--)); do
            echo "COUNTDOWN $i"; sleep 1
            if [ -f "$CANCEL_FILE" ]; then rm -f "$CANCEL_FILE"; echo "COUNTDOWN 0"; echo "CANCELLED"; exit 0; fi
        done
        # Hide the countdown before the first frame, so it is not in the video.
        if [ "$COUNTDOWN" -gt 0 ]; then echo "COUNTDOWN 0"; sleep 0.3; fi

        TIMESTAMP="$(date +'%Y-%m-%d_%H-%M-%S')"
        FINAL_PATH="$SAVE_DIR/Recording_${TIMESTAMP}.${FORMAT}"
        TEMP_VIDEO="${XDG_RUNTIME_DIR:-/tmp}/deloway_rec_${TIMESTAMP}.mp4"
        TARGET="$FINAL_PATH"; [ "$FORMAT" = "gif" ] && TARGET="$TEMP_VIDEO"

        CMD+=(-f "$TARGET" -r "$FPS" -c libx264 -p preset=veryfast -p crf=20 --pixel-format yuv420p)
        case "$AUDIO" in
            system) SINK=$(pactl get-default-sink 2>/dev/null); [ -n "$SINK" ] && CMD+=("--audio=${SINK}.monitor") ;;
            mic)    SRC=$(pactl get-default-source 2>/dev/null); [ -n "$SRC" ] && CMD+=("--audio=${SRC}") ;;
        esac

        "${CMD[@]}" -y >/dev/null 2>&1 &
        REC_PID=$!
        sleep 0.4
        if ! kill -0 "$REC_PID" 2>/dev/null; then echo "FAILED_TO_START"; exit 1; fi

        printf '{"pid": %s, "format": "%s", "finalPath": "%s", "startTime": %s}\n' \
            "$REC_PID" "$FORMAT" "$FINAL_PATH" "$(date +%s)" > "$STATE_FILE"
        echo "RECORDING_STARTED $REC_PID $FINAL_PATH"

        # Until `stop` (or wf-recorder ending by itself), then finish the file.
        while kill -0 "$REC_PID" 2>/dev/null; do sleep 0.5; done
        rm -f "$STATE_FILE"

        if [ "$FORMAT" = "gif" ] && [ -f "$TEMP_VIDEO" ]; then
            echo "ENCODING"
            ffmpeg -y -i "$TEMP_VIDEO" -vf "fps=15,scale=iw:-2:flags=lanczos,split[s0][s1];[s0]palettegen=max_colors=192[p];[s1][p]paletteuse=dither=sierra2_4a" \
                "$FINAL_PATH" >/dev/null 2>&1
            rm -f "$TEMP_VIDEO"
        fi
        if [ -s "$FINAL_PATH" ]; then echo "RECORDING_SAVED $FINAL_PATH"; else echo "FAILED_TO_START"; fi
        ;;

    stop)
        PID=$(rec_pid)
        if [ -z "$PID" ]; then rm -f "$STATE_FILE"; touch "$CANCEL_FILE"; echo "NOT_RECORDING"; exit 0; fi
        kill -INT "$PID" 2>/dev/null
        echo "STOPPING"
        ;;

    status)
        if [ -n "$(rec_pid)" ]; then
            echo "RECORDING $(( $(date +%s) - $(jq -r '.startTime // 0' "$STATE_FILE") ))"
        else
            echo "IDLE"
        fi
        ;;

    *)
        echo "Usage: $0 {start|stop|toggle|status} [--mode area|full|window] [--audio none|system|mic] [--format mp4|gif] [--fps 30|60] [--countdown N]"
        exit 1
        ;;
esac
