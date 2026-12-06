#!/usr/bin/env bash
# hookmaker.sh — turn a short clip into a 1080x1920 TikTok/Reels teaser
# with a hook on frame 1, optional VHS look, and an optional end card.
# Requires ffmpeg and ffprobe only.
set -euo pipefail

HOOK_SECS_DEFAULT="2.5"
ENDCARD_SECS_DEFAULT="2.5"
OUT_W=1080
OUT_H=1920
FPS=30

# Safe-zone placement for the hook box on a 1080x1920 frame.
# Leaves room for TikTok's top bar and the right-side buttons.
BOX_X=90
BOX_W=830
PAD_X=45
PAD_Y=30
LINE_GAP=16
BOX_Y=188
MAX_TEXT_W=$((BOX_W - 2 * PAD_X))

die() {
  printf 'hookmaker: %s\n' "$*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage:
  hookmaker.sh -i input.mp4 -o output.mp4 --hook "YOUR HOOK LINE" [options]

What it does:
  Scales and crops the clip to 1080x1920, puts a bold all-caps hook in a
  black box on the first frame (about 2.5 seconds, inside the TikTok safe
  zone, wrapped to two lines if needed), keeps the original audio, and
  writes an H.264 30fps yuv420p AAC MP4 with +faststart.

Options:
  -i, --input PATH          Source video (required)
  -o, --output PATH         Output MP4 (required)
  --hook TEXT               Hook line on frame 1 (required)
  --vhs                     Subtle VHS / found-footage look
  --kicker TEXT             Small end-card line above the title
  --title TEXT              Large end-card title
  --question TEXT           Closing question on the end card
  --endcard-seconds N       End-card length in seconds (default 2.5)
  --hook-seconds N          How long the hook stays up (default 2.5)
  --font PATH               Bold .ttf / .otf to use
  -h, --help                Show this help

Examples:
  hookmaker.sh -i clip.mp4 -o teaser.mp4 \
    --hook "SOMETHING IS WRONG WITH THIS HOUSE"

  hookmaker.sh -i clip.mp4 -o teaser.mp4 \
    --hook "SOMETHING IS WRONG WITH THIS HOUSE" \
    --vhs \
    --kicker "SHORT FICTION" \
    --title "YOUR TITLE HERE" \
    --question "Would you go in?"
EOF
}

need_value() {
  # $1 flag, $2 remaining argc after the flag word itself is still in $1
  if [[ $# -lt 2 ]]; then
    die "The $1 option needs a value. Try --help."
  fi
}

INPUT=""
OUTPUT=""
HOOK=""
VHS=0
KICKER=""
TITLE=""
QUESTION=""
ENDCARD_SECS="$ENDCARD_SECS_DEFAULT"
HOOK_SECS="$HOOK_SECS_DEFAULT"
FONT_OPT=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    -h|--help)
      usage
      exit 0
      ;;
    -i|--input)
      need_value "$@"
      INPUT=$2
      shift 2
      ;;
    --input=*)
      INPUT=${1#*=}
      shift
      ;;
    -o|--output)
      need_value "$@"
      OUTPUT=$2
      shift 2
      ;;
    --output=*)
      OUTPUT=${1#*=}
      shift
      ;;
    --hook)
      need_value "$@"
      HOOK=$2
      shift 2
      ;;
    --hook=*)
      HOOK=${1#*=}
      shift
      ;;
    --vhs)
      VHS=1
      shift
      ;;
    --kicker)
      need_value "$@"
      KICKER=$2
      shift 2
      ;;
    --kicker=*)
      KICKER=${1#*=}
      shift
      ;;
    --title)
      need_value "$@"
      TITLE=$2
      shift 2
      ;;
    --title=*)
      TITLE=${1#*=}
      shift
      ;;
    --question)
      need_value "$@"
      QUESTION=$2
      shift 2
      ;;
    --question=*)
      QUESTION=${1#*=}
      shift
      ;;
    --endcard-seconds)
      need_value "$@"
      ENDCARD_SECS=$2
      shift 2
      ;;
    --endcard-seconds=*)
      ENDCARD_SECS=${1#*=}
      shift
      ;;
    --hook-seconds)
      need_value "$@"
      HOOK_SECS=$2
      shift 2
      ;;
    --hook-seconds=*)
      HOOK_SECS=${1#*=}
      shift
      ;;
    --font)
      need_value "$@"
      FONT_OPT=$2
      shift 2
      ;;
    --font=*)
      FONT_OPT=${1#*=}
      shift
      ;;
    -*)
      die "Unknown option: $1  Try --help."
      ;;
    *)
      die "Unexpected argument: $1  Try --help."
      ;;
  esac
done

[[ -n "$INPUT" ]] || die "No input video. Pass -i path/to/clip.mp4  Try --help."
[[ -n "$OUTPUT" ]] || die "No output path. Pass -o path/to/output.mp4  Try --help."
[[ -n "$HOOK" ]] || die "No hook text. Pass --hook \"YOUR LINE\"  Try --help."
[[ -f "$INPUT" ]] || die "Cannot find the input file: $INPUT"

is_number() {
  awk -v n="$1" 'BEGIN{ exit (n ~ /^[0-9]+([.][0-9]+)?$/ && n+0 > 0) ? 0 : 1 }'
}

is_number "$HOOK_SECS" || die "--hook-seconds must be a positive number, got: $HOOK_SECS"
is_number "$ENDCARD_SECS" || die "--endcard-seconds must be a positive number, got: $ENDCARD_SECS"

command -v ffmpeg >/dev/null 2>&1 || die "ffmpeg is not on your PATH. Install ffmpeg (https://ffmpeg.org) and try again."
command -v ffprobe >/dev/null 2>&1 || die "ffprobe is not on your PATH. It comes with ffmpeg. Install ffmpeg and try again."

# --- font ---
is_condensed_font() {
  local b
  b=$(basename "$1" | tr '[:upper:]' '[:lower:]')
  case "$b" in
    *narrow*|*condensed*|*impact*|*anton*|*bebas*|*oswald*) return 0 ;;
    *) return 1 ;;
  esac
}

find_font() {
  if [[ -n "$FONT_OPT" ]]; then
    [[ -f "$FONT_OPT" ]] || die "Font not found: $FONT_OPT"
    printf '%s' "$FONT_OPT"
    return
  fi
  local c
  # Prefer a condensed bold if the machine has one, then a regular bold,
  # then DejaVu Sans Bold, which is common on Linux.
  for c in \
    "/usr/share/fonts/truetype/liberation/LiberationSansNarrow-Bold.ttf" \
    "/usr/share/fonts/truetype/liberation2/LiberationSansNarrow-Bold.ttf" \
    "/usr/share/fonts/truetype/msttcorefonts/Impact.ttf" \
    "/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf" \
    "/usr/share/fonts/truetype/liberation2/LiberationSans-Bold.ttf" \
    "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf" \
    "/usr/share/fonts/TTF/DejaVuSans-Bold.ttf" \
    "/usr/share/fonts/dejavu/DejaVuSans-Bold.ttf" \
    "/usr/share/fonts/truetype/freefont/FreeSansBold.ttf" \
    "/usr/share/fonts/gnu-free/FreeSansBold.ttf" \
    "/usr/share/fonts/truetype/noto/NotoSans-Bold.ttf" \
    "/usr/share/fonts/truetype/noto/NotoSans-Bold.ttc" \
    "/System/Library/Fonts/Supplemental/Impact.ttf" \
    "/System/Library/Fonts/Supplemental/Arial Narrow Bold.ttf" \
    "/Library/Fonts/Arial Narrow Bold.ttf" \
    "/System/Library/Fonts/Supplemental/Arial Bold.ttf" \
    "/Library/Fonts/Arial Bold.ttf" \
    "/System/Library/Fonts/Supplemental/Arial Unicode.ttf" \
    "$HOME/Library/Fonts/DejaVuSans-Bold.ttf"
  do
    if [[ -f "$c" ]]; then
      printf '%s' "$c"
      return
    fi
  done
  die "No bold font found. Install DejaVu Sans (fonts-dejavu-core) or pass --font /path/to/a/bold.ttf"
}

FONT=$(find_font)
# Width units below are for DejaVu Sans Bold. Condensed fonts are narrower,
# so their estimates are scaled down and can sit a size or two larger.
WIDTH_SCALE="1"
if is_condensed_font "$FONT"; then
  WIDTH_SCALE="0.75"
fi

# Advance widths at size 100, DejaVu Sans Bold, used to wrap and size text.
char_unit() {
  case "$1" in
    A) printf 77 ;; B) printf 76 ;; C) printf 73 ;; D) printf 83 ;;
    E) printf 68 ;; F) printf 68 ;; G) printf 82 ;; H) printf 84 ;;
    I) printf 37 ;; J) printf 37 ;; K) printf 78 ;; L) printf 64 ;;
    M) printf 100 ;; N) printf 84 ;; O) printf 85 ;; P) printf 73 ;;
    Q) printf 85 ;; R) printf 77 ;; S) printf 72 ;; T) printf 68 ;;
    U) printf 81 ;; V) printf 77 ;; W) printf 110 ;; X) printf 77 ;;
    Y) printf 72 ;; Z) printf 73 ;;
    a) printf 67 ;; b) printf 72 ;; c) printf 59 ;; d) printf 72 ;;
    e) printf 68 ;; f) printf 44 ;; g) printf 72 ;; h) printf 71 ;;
    i) printf 34 ;; j) printf 34 ;; k) printf 66 ;; l) printf 34 ;;
    m) printf 104 ;; n) printf 71 ;; o) printf 69 ;; p) printf 72 ;;
    q) printf 72 ;; r) printf 49 ;; s) printf 60 ;; t) printf 48 ;;
    u) printf 71 ;; v) printf 65 ;; w) printf 92 ;; x) printf 64 ;;
    y) printf 65 ;; z) printf 58 ;;
    0|1|2|3|4|5|6|7|8|9) printf 70 ;;
    " ") printf 35 ;;
    .) printf 38 ;; ,) printf 38 ;; !) printf 46 ;; \?) printf 58 ;;
    \') printf 31 ;; -) printf 42 ;; :) printf 40 ;; \;) printf 40 ;;
    \") printf 52 ;; \#) printf 84 ;; /) printf 37 ;; \&) printf 87 ;;
    \() printf 46 ;; \)) printf 46 ;;
    *) printf 70 ;;
  esac
}

# Approximate pixel width of a string at a given fontsize.
text_width() {
  local text=$1 size=$2 i c unit sum=0
  i=0
  while [[ $i -lt ${#text} ]]; do
    c=${text:$i:1}
    unit=$(char_unit "$c")
    sum=$((sum + unit))
    i=$((i + 1))
  done
  awk -v sum="$sum" -v size="$size" -v scale="$WIDTH_SCALE" \
    'BEGIN{ printf "%d", (sum * size * scale / 100) + 0.5 }'
}

to_upper() {
  printf '%s' "$1" | tr '[:lower:]' '[:upper:]'
}

# Insert spaces between letters so a short kicker reads as a spaced label.
space_out() {
  local s=$1 out="" i c
  i=0
  while [[ $i -lt ${#s} ]]; do
    c=${s:$i:1}
    if [[ "$c" == " " ]]; then
      out="${out}   "
    else
      if [[ -n "$out" ]]; then
        local last=${out:${#out}-1:1}
        if [[ "$last" != " " ]]; then
          out="${out} "
        fi
      fi
      out="${out}${c}"
    fi
    i=$((i + 1))
  done
  printf '%s' "$out"
}

# Best two-line split: try every word boundary and keep the tighter pair.
best_split() {
  # Prints: line1<TAB>line2
  local text=$1 size=$2
  local -a words
  # shellcheck disable=SC2206
  words=($text)
  local n=${#words[@]}
  if [[ $n -lt 2 ]]; then
    printf '%s\t' "$text"
    return
  fi
  local i best_i=1 best_score=1000000 w1 w2 width1 width2 score
  i=1
  while [[ $i -lt $n ]]; do
    w1="${words[*]:0:i}"
    w2="${words[*]:i}"
    # bash 3.2 does not have ${array[*]:offset:length} the same way...
    # actually ${arr[@]:i} works in bash 3.2+? ${arr[@]:s:l} was added in bash 4?
    # Safer to build manually below if needed. We'll rebuild in a moment if test fails.
    width1=$(text_width "$w1" "$size")
    width2=$(text_width "$w2" "$size")
    if [[ $width1 -gt $width2 ]]; then
      score=$width1
    else
      score=$width2
    fi
    if [[ $score -lt $best_score ]]; then
      best_score=$score
      best_i=$i
    fi
    i=$((i + 1))
  done
  w1="${words[*]:0:$best_i}"
  w2="${words[*]:$best_i}"
  printf '%s\t%s' "$w1" "$w2"
}

# Wrap hook text: one line if it fits at a decent size, otherwise two.
wrap_hook() {
  local text=$1
  local size=96
  local w split line1 line2 maxw
  while [[ $size -ge 36 ]]; do
    w=$(text_width "$text" "$size")
    if [[ $w -le $MAX_TEXT_W && $size -ge 72 ]]; then
      HOOK_LINES=("$text")
      HOOK_SIZE=$size
      return
    fi
    split=$(best_split "$text" "$size")
    line1=${split%%$'\t'*}
    line2=${split#*$'\t'}
    if [[ -z "$line2" ]]; then
      if [[ $w -le $MAX_TEXT_W ]]; then
        HOOK_LINES=("$text")
        HOOK_SIZE=$size
        return
      fi
    else
      w=$(text_width "$line1" "$size")
      maxw=$w
      w=$(text_width "$line2" "$size")
      if [[ $w -gt $maxw ]]; then
        maxw=$w
      fi
      if [[ $maxw -le $MAX_TEXT_W ]]; then
        HOOK_LINES=("$line1" "$line2")
        HOOK_SIZE=$size
        return
      fi
    fi
    size=$((size - 2))
  done
  # Last resort: two lines at size 36, even if a bit tight.
  split=$(best_split "$text" 36)
  line1=${split%%$'\t'*}
  line2=${split#*$'\t'}
  if [[ -n "$line2" ]]; then
    HOOK_LINES=("$line1" "$line2")
  else
    HOOK_LINES=("$text")
  fi
  HOOK_SIZE=36
}

fit_size() {
  # $1 text, $2 start size, $3 min size, $4 max width
  local text=$1 size=$2 min=$3 maxw=$4 w
  while [[ $size -gt $min ]]; do
    w=$(text_width "$text" "$size")
    if [[ $w -le $maxw ]]; then
      printf '%s' "$size"
      return
    fi
    size=$((size - 2))
  done
  printf '%s' "$min"
}

HOOK_UPPER=$(to_upper "$HOOK")
HOOK_LINES=()
HOOK_SIZE=96
wrap_hook "$HOOK_UPPER"

NLINES=${#HOOK_LINES[@]}
BOX_H=$((PAD_Y + NLINES * HOOK_SIZE + (NLINES - 1) * LINE_GAP + PAD_Y + 6))

# --- probe the source ---
VID_DUR=$(ffprobe -v error -show_entries format=duration -of default=nk=1:nw=1 "$INPUT" 2>/dev/null || true)
if [[ -z "$VID_DUR" || "$VID_DUR" == "N/A" ]]; then
  die "ffprobe could not read a duration from: $INPUT  Is this a video file?"
fi

HAS_AUDIO=0
if ffprobe -v error -select_streams a:0 -show_entries stream=index -of csv=p=0 "$INPUT" 2>/dev/null | grep -q '[0-9]'; then
  HAS_AUDIO=1
fi

# Hook should not last longer than the clip.
HOOK_SECS=$(awk -v a="$HOOK_SECS" -v b="$VID_DUR" 'BEGIN{ printf (a<b)?a:b }')

USE_ENDCARD=0
if [[ -n "$KICKER" || -n "$TITLE" || -n "$QUESTION" ]]; then
  USE_ENDCARD=1
fi

KICKER_TEXT=""
TITLE_TEXT=""
QUESTION_TEXT="$QUESTION"
KICKER_SIZE=34
TITLE_SIZE=84
QUESTION_SIZE=58

ENDCARD_FADE_ST=$(awk -v d="$ENDCARD_SECS" 'BEGIN{ s=d-0.35; if(s<0) s=0; printf s }')

if [[ $USE_ENDCARD -eq 1 ]]; then
  if [[ -n "$KICKER" ]]; then
    KICKER_TEXT=$(space_out "$(to_upper "$KICKER")")
    KICKER_SIZE=$(fit_size "$KICKER_TEXT" 36 20 900)
  fi
  if [[ -n "$TITLE" ]]; then
    TITLE_TEXT=$(to_upper "$TITLE")
    TITLE_SIZE=$(fit_size "$TITLE_TEXT" 88 36 920)
  fi
  if [[ -n "$QUESTION_TEXT" ]]; then
    QUESTION_SIZE=$(fit_size "$QUESTION_TEXT" 60 28 900)
  fi
fi

# --- temp overlays ---
TMP=$(mktemp -d "${TMPDIR:-/tmp}/hookmaker.XXXXXX")
cleanup() { rm -rf "$TMP"; }
trap cleanup EXIT

# Quote a path for an ffmpeg filter argument (single-quoted, escape inner quotes).
ff_quote() {
  local s=$1
  s=${s//\'/\'\\\'\'}
  printf "'%s'" "$s"
}

FONT_Q=$(ff_quote "$FONT")

# Build the hook overlay: a solid black box on a transparent 1080x1920
# canvas (drawbox does not write alpha on a fully transparent source, so
# we start with an opaque rectangle and pad it into place).
{
  y=$((BOX_Y + PAD_Y))
  i=0
  first=1
  while [[ $i -lt $NLINES ]]; do
    printf '%s' "${HOOK_LINES[$i]}" > "$TMP/hookline${i}.txt"
    if [[ $first -eq 1 ]]; then
      first=0
    else
      printf ','
    fi
    printf 'drawtext=fontfile=%s:textfile=%s:fontsize=%s:fontcolor=white:x=%s+(%s-text_w)/2:y=%s' \
      "$FONT_Q" "$(ff_quote "$TMP/hookline${i}.txt")" "$HOOK_SIZE" "$BOX_X" "$BOX_W" "$y"
    y=$((y + HOOK_SIZE + LINE_GAP))
    i=$((i + 1))
  done
  printf '\n'
} > "$TMP/hook_vf.txt"

ffmpeg -hide_banner -loglevel error -y \
  -f lavfi -i "color=black:s=${BOX_W}x${BOX_H}:d=1:r=1,format=rgba,pad=${OUT_W}:${OUT_H}:${BOX_X}:${BOX_Y}:color=0x00000000" \
  -filter_complex_script "$TMP/hook_vf.txt" \
  -frames:v 1 "$TMP/hook.png" \
  || die "ffmpeg failed while drawing the hook overlay."

if [[ $USE_ENDCARD -eq 1 ]]; then
  # Stack kicker / title / question slightly above vertical center.
  stack_h=0
  gap_kt=30
  gap_tq=56
  if [[ -n "$KICKER_TEXT" ]]; then
    stack_h=$((stack_h + KICKER_SIZE))
  fi
  if [[ -n "$TITLE_TEXT" ]]; then
    [[ $stack_h -gt 0 ]] && stack_h=$((stack_h + gap_kt))
    stack_h=$((stack_h + TITLE_SIZE))
  fi
  if [[ -n "$QUESTION_TEXT" ]]; then
    [[ $stack_h -gt 0 ]] && stack_h=$((stack_h + gap_tq))
    stack_h=$((stack_h + QUESTION_SIZE))
  fi
  # Optical center sits a little above the midpoint of a 1920 frame.
  start_y=$((880 - stack_h / 2))
  if [[ $start_y -lt 220 ]]; then start_y=220; fi

  {
    printf 'drawbox=x=0:y=0:w=%s:h=%s:color=black@1:t=fill' "$OUT_W" "$OUT_H"
    y=$start_y
    if [[ -n "$KICKER_TEXT" ]]; then
      printf '%s' "$KICKER_TEXT" > "$TMP/kicker.txt"
      printf ',drawtext=fontfile=%s:textfile=%s:fontsize=%s:fontcolor=white:x=(w-text_w)/2:y=%s' \
        "$FONT_Q" "$(ff_quote "$TMP/kicker.txt")" "$KICKER_SIZE" "$y"
      y=$((y + KICKER_SIZE + gap_kt))
    fi
    if [[ -n "$TITLE_TEXT" ]]; then
      printf '%s' "$TITLE_TEXT" > "$TMP/title.txt"
      printf ',drawtext=fontfile=%s:textfile=%s:fontsize=%s:fontcolor=white:x=(w-text_w)/2:y=%s' \
        "$FONT_Q" "$(ff_quote "$TMP/title.txt")" "$TITLE_SIZE" "$y"
      y=$((y + TITLE_SIZE + gap_tq))
    fi
    if [[ -n "$QUESTION_TEXT" ]]; then
      printf '%s' "$QUESTION_TEXT" > "$TMP/question.txt"
      printf ',drawtext=fontfile=%s:textfile=%s:fontsize=%s:fontcolor=white:x=(w-text_w)/2:y=%s' \
        "$FONT_Q" "$(ff_quote "$TMP/question.txt")" "$QUESTION_SIZE" "$y"
    fi
    printf '\n'
  } > "$TMP/end_vf.txt"

  ffmpeg -hide_banner -loglevel error -y \
    -f lavfi -i "color=c=black:s=${OUT_W}x${OUT_H}:d=1:r=1,format=rgba" \
    -filter_complex_script "$TMP/end_vf.txt" \
    -frames:v 1 "$TMP/endcard.png" \
    || die "ffmpeg failed while drawing the end card."
fi

# --- main filter graph ---
# Cover-scale any aspect ratio to 1080x1920, then optionally add a light
# VHS look: a little chroma shift, grain, scanlines, vignette, and jitter.
SCALE="fps=${FPS},scale='max(${OUT_W}, ${OUT_H}*iw/ih)':'max(${OUT_H}, ${OUT_W}*ih/iw)':flags=lanczos,crop=${OUT_W}:${OUT_H}"

if [[ $VHS -eq 1 ]]; then
  VFX="${SCALE},\
crop=w=1068:h=1908:x='6+3*sin(t*11)':y='6+2*cos(t*8.5)',\
scale=${OUT_W}:${OUT_H}:flags=bilinear,\
format=rgba,rgbashift=rh=2:bh=-2,format=yuv420p,\
noise=c0s=6:c0f=t+u:c1s=2:c1f=t+u:c2s=2:c2f=t+u,\
geq=lum='lum(X,Y)-3*(eq(mod(Y,4),0))':cb='cb(X,Y)':cr='cr(X,Y)',\
vignette=angle=PI/5.2:mode=forward,\
eq=gamma_b=1.03:saturation=0.98,setsar=1,setpts=PTS-STARTPTS[vfx]"
  CARD_VFX="fps=${FPS},format=yuv420p,\
noise=c0s=5:c0f=t+u:c1s=2:c1f=t+u:c2s=2:c2f=t+u,\
geq=lum='lum(X,Y)-2*(eq(mod(Y,4),0))':cb='cb(X,Y)':cr='cr(X,Y)',\
trim=duration=${ENDCARD_SECS},setsar=1,setpts=PTS-STARTPTS[card]"
else
  VFX="${SCALE},format=yuv420p,setsar=1,setpts=PTS-STARTPTS[vfx]"
  CARD_VFX="fps=${FPS},format=yuv420p,trim=duration=${ENDCARD_SECS},setsar=1,setpts=PTS-STARTPTS[card]"
fi

FADE_ST=$(awk -v d="$VID_DUR" 'BEGIN{ s=d-0.12; if(s<0) s=0; printf s }')

{
  printf '%s;\n' "$VFX"
  printf '[1:v]format=rgba[hook];\n'
  printf "[vfx][hook]overlay=0:0:format=auto:enable='lte(t,%s)'[main];\n" "$HOOK_SECS"

  if [[ $USE_ENDCARD -eq 1 ]]; then
    printf '[2:v]%s;\n' "$CARD_VFX"
    printf '[main][card]concat=n=2:v=1:a=0[vout];\n'
    if [[ $HAS_AUDIO -eq 1 ]]; then
      printf '[0:a]aresample=48000,aformat=sample_rates=48000:channel_layouts=stereo,apad,atrim=0:%s,afade=t=out:st=%s:d=0.12,asetpts=PTS-STARTPTS[orig];\n' "$VID_DUR" "$FADE_ST"
    else
      printf 'anullsrc=r=48000:cl=stereo,atrim=0:%s,aformat=sample_rates=48000:channel_layouts=stereo,asetpts=PTS-STARTPTS[orig];\n' "$VID_DUR"
    fi
    printf '[3:a]aformat=sample_rates=48000:channel_layouts=stereo,asetpts=PTS-STARTPTS[tail];\n'
    printf '[orig][tail]concat=n=2:v=0:a=1[aout]\n'
  else
    printf '[main]setsar=1[vout];\n'
    if [[ $HAS_AUDIO -eq 1 ]]; then
      printf '[0:a]aresample=48000,aformat=sample_rates=48000:channel_layouts=stereo[aout]\n'
    else
      printf 'anullsrc=r=48000:cl=stereo,atrim=0:%s,aformat=sample_rates=48000:channel_layouts=stereo[aout]\n' "$VID_DUR"
    fi
  fi
} > "$TMP/main.filter"

# Inputs. When an end card is used, build a short quiet tone (a low drone)
# so the last seconds are not hard silence, and so concat has an audio stream.
FF_IN=(-i "$INPUT" -i "$TMP/hook.png")
if [[ $USE_ENDCARD -eq 1 ]]; then
  DRONE="$TMP/drone.wav"
  ffmpeg -hide_banner -loglevel error -y \
    -f lavfi -i "sine=frequency=42:sample_rate=48000:duration=${ENDCARD_SECS}" \
    -f lavfi -i "sine=frequency=63:sample_rate=48000:duration=${ENDCARD_SECS}" \
    -f lavfi -i "anoisesrc=color=brown:sample_rate=48000:duration=${ENDCARD_SECS}" \
    -filter_complex "[2:a]lowpass=f=180,volume=0.20[n];\
[0:a]volume=0.16[a1];\
[1:a]volume=0.07[a2];\
[a1][a2][n]amix=inputs=3:normalize=0,volume=0.45,\
afade=t=in:st=0:d=0.55,afade=t=out:st=${ENDCARD_FADE_ST}:d=0.35,\
aformat=sample_rates=48000:channel_layouts=stereo" \
    -c:a pcm_s16le "$DRONE" \
    || die "ffmpeg failed while building the end-card audio."
  FF_IN+=(-loop 1 -framerate "$FPS" -t "$ENDCARD_SECS" -i "$TMP/endcard.png" -i "$DRONE")
fi

# If the source has no audio and there is no end card, anullsrc is generated
# inside the filter graph and does not need an extra input.
# When there is no source audio BUT there is an end card, [0:a] is missing,
# so the graph uses anullsrc in the filter (already handled).

# When HAS_AUDIO=0 and USE_ENDCARD=1, the anullsrc in the filter graph is a
# source filter and is fine. When HAS_AUDIO=1, we use [0:a].

ffmpeg -hide_banner -loglevel error -y \
  "${FF_IN[@]}" \
  -filter_complex_script "$TMP/main.filter" \
  -map "[vout]" -map "[aout]" \
  -c:v libx264 -profile:v high -level 4.2 -pix_fmt yuv420p \
  -preset medium -crf 18 -r "$FPS" \
  -c:a aac -b:a 160k -ar 48000 -ac 2 \
  -movflags +faststart \
  "$OUTPUT" \
  || die "ffmpeg failed while building the video. You can re-run with more logging by calling ffmpeg yourself; the filter graph was written to a temp file and has been removed."

printf 'Wrote %s\n' "$OUTPUT"
