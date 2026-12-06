[README.md](https://github.com/user-attachments/files/35940165/README.md)
# booktok-hook-maker

I write horror and thriller fiction, and I needed a simple way to turn a short clip into a vertical teaser with a hook on the first frame. I built this script with help from Grok Bot.

It takes a video, crops it to 1080x1920, burns in a bold hook line, and can add a light VHS look and a short end card. The original audio is kept. The output is an H.264 30fps MP4 that is ready to upload to TikTok or Reels.

## Why the hook sits on frame 1

TikTok and Reels often use the first frame as the cover image. Viewers also decide whether to keep watching in the first second or two. Putting the line on frame 1 means it shows up in the still and stays on screen long enough to read. The box is placed in the TikTok safe zone so the top bar and the side buttons don't cover it.

## Install

You need [ffmpeg](https://ffmpeg.org/), which includes ffprobe.

- macOS: `brew install ffmpeg`
- Ubuntu or Debian: `sudo apt install ffmpeg`
- Windows: install ffmpeg and add it to your PATH

Then make the script executable:

```
chmod +x hookmaker.sh
```

The script looks for a bold font already on your system. DejaVu Sans Bold is the fallback if nothing else is found. You can pass a specific font with `--font`.

## Usage

Basic hook:

```
./hookmaker.sh -i clip.mp4 -o teaser.mp4 \
  --hook "SOMETHING IS WRONG WITH THIS HOUSE"
```

Hook, VHS look, and an end card:

```
./hookmaker.sh -i clip.mp4 -o teaser.mp4 \
  --hook "SOMETHING IS WRONG WITH THIS HOUSE" \
  --vhs \
  --kicker "SHORT FICTION" \
  --title "YOUR TITLE HERE" \
  --question "Would you go in?"
```

`caption-template.txt` is a short post caption you can fill in. If any footage is AI-generated, turn on the platform's AI-generated content label before you post.

## Flags

| Flag | What it does |
| --- | --- |
| `-i`, `--input` | Source video |
| `-o`, `--output` | Output MP4 |
| `--hook` | Hook line on frame 1 (required). Wrapped to two lines if needed. |
| `--vhs` | Subtle grain, chroma shift, vignette, and scanlines |
| `--kicker` | Small spaced line above the title on the end card |
| `--title` | Large title on the end card |
| `--question` | Closing question on the end card |
| `--endcard-seconds` | End card length (default 2.5). Added only if you set kicker, title, or question. |
| `--hook-seconds` | How long the hook stays up (default 2.5) |
| `--font` | Path to a bold .ttf or .otf |
| `-h`, `--help` | Show usage |

## Before and after

These frames were made from a short synthetic clip, not from a real production.

![The clip before the hook is added](example-before.png)

![Frame 1 with the hook in a black box](example-after.png)

![End card with a kicker, title, and closing question](example-endcard.png)

## License

MIT. Copyright (c) 2026 Bernie Schrembs.
