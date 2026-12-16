import json
import subprocess
import unittest
import wave
from pathlib import Path
from tempfile import TemporaryDirectory

from sw.music import prepare
from sw.system import read_wav, write_wav
from sw.vectors import pack_stereo


class MusicTests(unittest.TestCase):
    def test_exact_signed_stereo_words_and_paths(self):
        with TemporaryDirectory() as directory:
            root = Path(directory)
            source = root / 'song $with `spaces`.wav'
            samples = [(-8388608, 8388607), (1, -1), (0x123456, -256)] * 33
            write_wav(source, 3, samples)
            manifest = prepare(source, root / 'out', fade_ms=0)
            words = (root / 'out/song.hex').read_text().split()
            self.assertEqual([int(word, 16) for word in words], list(map(pack_stereo, samples)))
            self.assertEqual(read_wav(root / 'out/reference.wav'), (3, samples))
            self.assertEqual(manifest['samples'], 99)
            self.assertEqual(json.loads((root / 'out/song.json').read_text()), manifest)

    def test_crop_fade_and_repeated_conversion(self):
        with TemporaryDirectory() as directory:
            root = Path(directory)
            source = root / 'source.wav'
            write_wav(source, 3, [(123456, -654321)] * 480)
            prepare(source, root / 'out', start=0.002, seconds=0.005, fade_ms=1)
            _, samples = read_wav(root / 'out/reference.wav')
            self.assertEqual(len(samples), 240)
            self.assertEqual(samples[0], (0, 0))
            self.assertEqual(samples[-1], (0, 0))
            self.assertEqual(samples[100], (123456, -654321))
            prepare(source, root / 'out', seconds=0.001, fade_ms=0)
            self.assertEqual(len((root / 'out/song.hex').read_text().split()), 48)

    def test_reject_invalid_duration_empty_clip_and_bad_input(self):
        with TemporaryDirectory() as directory:
            root = Path(directory)
            source = root / 'source.wav'
            write_wav(source, 3, [(1, -1)] * 12)
            for kwargs in ({'seconds': 11}, {'seconds': 0}, {'start': -1},
                           {'seconds': float('nan')}, {'fade_ms': -1},
                           {'start': 100}, {'fade_ms': 6000}):
                with self.subTest(kwargs=kwargs), self.assertRaises(ValueError):
                    prepare(source, root / 'out', **kwargs)
            with self.assertRaises(ValueError):
                prepare(root / 'missing.wav', root / 'out')

    def test_mono_44100_and_mp3_decode(self):
        with TemporaryDirectory() as directory:
            root = Path(directory)
            source = root / 'mono.wav'
            with wave.open(str(source), 'wb') as writer:
                writer.setparams((1, 2, 44100, 0, 'NONE', 'not compressed'))
                writer.writeframes((1234).to_bytes(2, 'little', signed=True) * 4410)
            prepare(source, root / 'wav', seconds=0.1, fade_ms=0)
            _, pcm = read_wav(root / 'wav/reference.wav')
            self.assertEqual(len(pcm), 4800)
            self.assertTrue(all(left == right for left, right in pcm))
            self.assertTrue(any(left != 0 for left, _ in pcm))
            mp3 = root / 'input.mp3'
            subprocess.run(['ffmpeg', '-nostdin', '-hide_banner', '-loglevel', 'error',
                            '-i', str(source), '-c:a', 'libmp3lame', str(mp3)], check=True)
            prepare(mp3, root / 'mp3', seconds=0.1, fade_ms=0)
            _, decoded = read_wav(root / 'mp3/reference.wav')
            self.assertEqual(len(decoded), 4800)
            self.assertTrue(all(left == right for left, right in decoded))
