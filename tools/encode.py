#!/usr/bin/env python3
"""
Converts a song into the files the Studio stream uses.

    python tools/encode.py "song.mp3" MySong

Creates music/MySong/ (48 kHz stereo IMA ADPCM, about 64 KB per second as text)
and upload/MySong.ogg, ready to upload on the Creator Hub. Songs over 7 minutes
(the Roblox limit) are split at the quietest point: MySong_1.ogg, MySong_2.ogg...
Needs ffmpeg in PATH, or: pip install imageio-ffmpeg
"""
import array
import base64
import json
import re
import shutil
import struct
import subprocess
import sys
import tempfile
from pathlib import Path

RATE, CHANNELS, BLOCK = 48000, 2, 2048
MAX_PART = 415  # seconds; the Roblox limit is 7 minutes
BLOCKS_PER_CHUNK = 70  # about 3 s; keeps each text under the 200,000 character StringValue limit
ROOT = Path(__file__).resolve().parent.parent


def ffmpeg():
    found = shutil.which("ffmpeg")
    if found:
        return found
    import imageio_ffmpeg
    return imageio_ffmpeg.get_ffmpeg_exe()


def split_points(run, seconds):
    """Quietest 50 ms near each equal division, so the change between parts is hard to hear."""
    parts = int(seconds // MAX_PART) + 1
    if parts == 1:
        return []
    raw = subprocess.run(run + ["-ar", "8000", "-ac", "1", "-f", "s16le", "-"], check=True, capture_output=True).stdout
    pcm, step = array.array("h", raw), 400
    level = [sum(abs(v) for v in pcm[i:i + step]) for i in range(0, len(pcm), step)]
    margin = min(60, MAX_PART - seconds / parts)  # how far a cut may move without making a part too long
    points = []
    for i in range(1, parts):
        middle = seconds * i / parts
        low, high = int((middle - margin / 2) * 20), int((middle + margin / 2) * 20)
        points.append((min(range(low, high), key=level.__getitem__) + 0.5) / 20)
    return points


def main():
    if len(sys.argv) != 3 or not re.fullmatch(r"\w+", sys.argv[2]):
        sys.exit(__doc__)
    source, name = sys.argv[1:]
    run = [ffmpeg(), "-v", "error", "-y", "-i", source, "-map", "0:a:0", "-map_metadata", "-1"]

    with tempfile.TemporaryDirectory() as tmp:
        wav = Path(tmp) / "a.wav"
        subprocess.run(run + ["-ar", str(RATE), "-ac", str(CHANNELS), "-c:a", "adpcm_ima_wav",
                              "-block_size", str(BLOCK), "-trellis", "5", str(wav)], check=True)
        raw = wav.read_bytes()

    pos, frames, data = 12, None, b""
    while pos + 8 <= len(raw):
        tag, size = raw[pos:pos + 4], struct.unpack_from("<I", raw, pos + 4)[0]
        if tag == b"fact":
            frames = struct.unpack_from("<I", raw, pos + 8)[0]
        elif tag == b"data":
            data = raw[pos + 8:pos + 8 + size]
        pos += 8 + size + size % 2
    data += bytes(-len(data) % BLOCK)
    blocks = len(data) // BLOCK
    available = blocks * ((BLOCK // CHANNELS - 4) * 2 + 1)
    frames = min(frames or available, available)

    out = ROOT / "music" / name
    shutil.rmtree(out, ignore_errors=True)
    out.mkdir(parents=True)
    size = BLOCK * BLOCKS_PER_CHUNK
    chunks = [data[i:i + size] for i in range(0, len(data), size)]
    for i, chunk in enumerate(chunks):
        (out / f"{i:03d}.txt").write_text(base64.b64encode(chunk).decode())
    (out / "meta.json").write_text(json.dumps({
        "sampleRate": RATE, "channels": CHANNELS, "blockBytes": BLOCK,
        "blocksPerChunk": BLOCKS_PER_CHUNK, "chunks": len(chunks), "frames": frames}, indent=2))

    upload = ROOT / "upload"
    upload.mkdir(exist_ok=True)
    for old in upload.glob(f"{name}*.ogg"):
        if re.fullmatch(rf"{name}(_\d+)?", old.stem):
            old.unlink()
    points = [0, *split_points(run, frames / RATE), None]
    print(f"music/{name}: {len(chunks)} chunks, {frames / RATE:.1f} s")
    for i, (start, end) in enumerate(zip(points, points[1:]), 1):
        target = upload / (f"{name}_{i}.ogg" if len(points) > 2 else f"{name}.ogg")
        cut = ["-ss", str(start)] + (["-to", str(end)] if end else [])
        subprocess.run(run + cut + ["-ac", "2", "-c:a", "libvorbis", "-q:a", "7", str(target)], check=True)
        print(f"upload/{target.name}: upload this one on the Creator Hub (starts at {start:.2f} s)")


if __name__ == "__main__":
    main()
