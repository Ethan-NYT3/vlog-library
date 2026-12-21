#!/bin/zsh
set -eu
umask 077
folder="$1"
if [[ -e "$folder" || -L "$folder" ]]; then
    print -u2 'Choose a new output directory for the generated test files.'
    exit 2
fi
mkdir -p "$folder/DCIM/DJI_001" "$folder/more"
base="$folder/DCIM/DJI_001"
ffmpeg -v error -n -f lavfi -i testsrc2=s=640x360:r=30 -f lavfi -i sine=f=500 -t 3.9 -c:v libx264 -c:a aac "$base/DJI_20250301081200_0001_D.MP4"
ffmpeg -v error -n -f lavfi -i testsrc2=s=360x640:r=25 -t 4.2 -vf 'format=yuv420p10le,setparams=colorspace=bt2020nc:color_trc=arib-std-b67:color_primaries=bt2020' -c:v libx265 -x265-params log-level=error -tag:v hvc1 -metadata creation_time=2026-08-21T12:00:00Z "$folder/more/IMG_0218.MOV"
ffmpeg -v error -n -f lavfi -i color=c=0x134965:s=540x720 -frames:v 1 "$base/DJI_20260821190000_0002_D.JPG"
ffmpeg -v error -n -f lavfi -i sine=f=270 -t 2 -c:a aac "$folder/music.m4a"
cp -n "$base/DJI_20250301081200_0001_D.MP4" "$folder/more/identical.MP4"
printf 'low resolution preview' > "$base/DJI_20250301081200_0001_D.LRF"
