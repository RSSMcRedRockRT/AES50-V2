"""Prepare a bounded stereo PCM clip for the VCU108 block-RAM player."""

import argparse
import hashlib
import json
import math
import subprocess
from pathlib import Path

from .system import write_wav
from .vectors import hex_words, pack_stereo

SAMPLE_RATE = 48000
MAX_SAMPLES = 10 * SAMPLE_RATE


def prepare(source: Path, destination: Path, *, start: float = 0,
            seconds: float = 10, fade_ms: float = 10) -> dict:
    if not source.is_file():
        raise ValueError(f'audio file does not exist: {source}')
    if not math.isfinite(start) or start < 0:
        raise ValueError('start must be a finite nonnegative number')
    if not math.isfinite(seconds) or not 0 < seconds <= 10:
        raise ValueError('clip duration must be greater than zero and at most 10 seconds')
    if not math.isfinite(fade_ms) or fade_ms < 0 or fade_ms > seconds * 500:
        raise ValueError('fade must be nonnegative and at most half the clip duration')

    # Decode directly to signed 24-bit little-endian stereo PCM.
    # Argument lists preserve filenames containing spaces and shell characters.
    raw = subprocess.run(
        ['ffmpeg', '-nostdin', '-hide_banner', '-loglevel', 'error',
         '-i', str(source.resolve()), '-ss', str(start), '-t', str(seconds),
         '-map', '0:a:0', '-vn', '-ac', '2', '-ar', str(SAMPLE_RATE),
         '-f', 's24le', '-c:a', 'pcm_s24le', '-'],
        check=True, stdout=subprocess.PIPE).stdout
    if not raw or len(raw) % 6 or len(raw) // 6 > MAX_SAMPLES:
        raise ValueError('decoded clip is empty, incomplete, or exceeds the BRAM budget')
    pcm = [(int.from_bytes(raw[i:i+3], 'little', signed=True),
            int.from_bytes(raw[i+3:i+6], 'little', signed=True))
           for i in range(0, len(raw), 6)]
    fade = min(round(fade_ms * SAMPLE_RATE / 1000), len(pcm) // 2)
    for index in range(fade):
        gain = index / max(1, fade - 1)
        pcm[index] = tuple(round(word * gain) for word in pcm[index])
        pcm[-index-1] = tuple(round(word * gain) for word in pcm[-index-1])
    memory = hex_words(map(pack_stereo, pcm), 48)
    with source.open('rb') as handle:
        source_hash = hashlib.file_digest(handle, 'sha256').hexdigest()
    manifest = {
        'source': str(source.resolve()),
        'source_sha256': source_hash,
        'start_seconds': start, 'requested_seconds': seconds,
        'samples': len(pcm), 'sample_rate': SAMPLE_RATE, 'bits': 24, 'channels': 2,
        'duration_seconds': len(pcm) / SAMPLE_RATE,
        'fade_ms': fade_ms, 'loop': True,
        'memory_sha256': hashlib.sha256(memory).hexdigest(),
        'peak_pcm': max(abs(word) for pair in pcm for word in pair),
    }
    destination.mkdir(parents=True, exist_ok=True)
    (destination / 'song.hex').write_bytes(memory)
    write_wav(destination / 'reference.wav', 3, pcm)
    (destination / 'sample_count.txt').write_text(f'{len(pcm)}\n', encoding='ascii')
    (destination / 'song.json').write_text(json.dumps(manifest, indent=2) + '\n')
    return manifest


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('input', type=Path, help='MP3, WAV, FLAC, or another ffmpeg audio input')
    parser.add_argument('--output', type=Path, default=Path('build/music'))
    parser.add_argument('--start', type=float, default=0)
    parser.add_argument('--seconds', type=float, default=10)
    parser.add_argument('--fade-ms', type=float, default=10,
                        help='fade the two clip edges to suppress a loop-boundary click, 0 disables')
    args = parser.parse_args()
    try:
        manifest = prepare(args.input, args.output, start=args.start,
                           seconds=args.seconds, fade_ms=args.fade_ms)
    except (ValueError, OSError, subprocess.CalledProcessError) as error:
        parser.exit(1, f'music preparation failed: {error}\n')
    print(json.dumps(manifest, indent=2))


if __name__ == '__main__':
    main()
