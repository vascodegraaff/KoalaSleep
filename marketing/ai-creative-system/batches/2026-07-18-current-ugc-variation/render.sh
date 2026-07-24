#!/bin/zsh
set -euo pipefail

ROOT="/Users/vascodegraaff/Projects/KoalaSleep"
BATCH="$ROOT/marketing/ai-creative-system/batches/2026-07-18-current-ugc-variation"
SOURCE="/Users/vascodegraaff/Downloads/_Organized/Videos/car-ugc-app-home-screen-video-9-16.mp4"
SCREEN="$ROOT/screenshots/current-state.png"
MASCOT="$ROOT/marketing/ai-creative-system/batches/2026-07-13-viral-loop/remotion/public/koala-proud.gif"
OUTPUT="$BATCH/exports/koala-current-ugc-variation.mp4"
FONT="/System/Library/Fonts/Supplemental/Arial Rounded Bold.ttf"
WORKING="$BATCH/working"

mkdir -p "$WORKING" "$BATCH/exports"

encode=(
  -an -c:v libx264 -preset veryfast -crf 18 -pix_fmt yuv420p
  -r 30 -threads 2 -movflags +faststart
)

ffmpeg -y -hide_banner -loglevel warning -ss 0 -t 2.5 -i "$SOURCE" \
  -vf "fps=30,scale=720:1280,drawbox=x=0:y=700:w=iw:h=580:color=0x0d1027@0.88:t=fill,drawtext=fontfile='$FONT':text='I downloaded a sleep app…':fontcolor=white:fontsize=48:borderw=3:bordercolor=0x101226:x=(w-text_w)/2:y=880" \
  "${encode[@]}" "$WORKING/01-hook.mp4"

ffmpeg -y -hide_banner -loglevel warning -ss 3.6 -t 2.5 -i "$SOURCE" \
  -vf "fps=30,scale=720:1280,drawbox=x=0:y=680:w=iw:h=600:color=0x0d1027@0.88:t=fill,drawtext=fontfile='$FONT':text='and got emotionally':fontcolor=white:fontsize=45:borderw=3:bordercolor=0x101226:x=(w-text_w)/2:y=810,drawtext=fontfile='$FONT':text='attached to a koala':fontcolor=white:fontsize=45:borderw=3:bordercolor=0x101226:x=(w-text_w)/2:y=870" \
  "${encode[@]}" "$WORKING/02-koala.mp4"

ffmpeg -y -hide_banner -loglevel warning -loop 1 -t 3 -i "$SCREEN" \
  -filter_complex "[0:v]split=2[bg][fg];[bg]scale=720:1280:force_original_aspect_ratio=increase,crop=720:1280,boxblur=18:2,eq=brightness=-0.35[b];[fg]scale=430:-1[f];[b][f]overlay=x=(W-w)/2:y=285:shortest=1,drawtext=fontfile='$FONT':text='now I don’t want to':fontcolor=white:fontsize=45:borderw=3:bordercolor=0x101226:x=(w-text_w)/2:y=90,drawtext=fontfile='$FONT':text='disappoint him':fontcolor=white:fontsize=45:borderw=3:bordercolor=0x101226:x=(w-text_w)/2:y=150,fps=30[v]" \
  -map "[v]" "${encode[@]}" "$WORKING/03-current-screen.mp4"

ffmpeg -y -hide_banner -loglevel warning -ss 13.4 -t 2 -i "$SOURCE" \
  -vf "fps=30,scale=720:1280,drawbox=x=0:y=700:w=iw:h=580:color=0x0d1027@0.88:t=fill,drawtext=fontfile='$FONT':text='one tiny bedtime win':fontcolor=white:fontsize=48:borderw=3:bordercolor=0x101226:x=(w-text_w)/2:y=880" \
  "${encode[@]}" "$WORKING/04-win.mp4"

ffmpeg -y -hide_banner -loglevel warning \
  -f lavfi -i "color=c=0x12152f:s=720x1280:r=30:d=2" \
  -stream_loop -1 -i "$MASCOT" \
  -filter_complex "[1:v]fps=30,scale=450:450:force_original_aspect_ratio=decrease,trim=duration=2,setpts=PTS-STARTPTS[k];[0:v][k]overlay=x=(W-w)/2:y=375:shortest=1,drawtext=fontfile='$FONT':text='meet Kobi':fontcolor=white:fontsize=61:borderw=2:bordercolor=0x101226:x=(w-text_w)/2:y=180,drawtext=fontfile='$FONT':text='one tiny bedtime win tonight':fontcolor=0xd9d5ff:fontsize=29:x=(w-text_w)/2:y=925,drawtext=fontfile='$FONT':text='Koala Sleep':fontcolor=white:fontsize=35:x=(w-text_w)/2:y=1020[v]" \
  -map "[v]" "${encode[@]}" "$WORKING/05-end-card.mp4"

ffmpeg -y -hide_banner -loglevel warning -f concat -safe 0 -i "$BATCH/concat.txt" \
  -c copy -movflags +faststart "$OUTPUT"
