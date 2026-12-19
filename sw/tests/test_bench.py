import struct
import tempfile
import unittest
import wave
from pathlib import Path

from sw.bench import Player, Receiver, render


class BenchTests(unittest.TestCase):
    def test_prefill_starvation_and_restart(self):
        player = Player(struct.pack('<ii', -257, 511) * 5)
        player.refill(31)
        self.assertEqual(player.tick(), (0, 0))
        player.refill(1)
        for _ in range(32):
            self.assertEqual(player.tick(), (-2, 1))
        self.assertEqual(player.status, 0x90000002)
        self.assertEqual(player.tick(), (0, 0))
        self.assertEqual(player.status, 0xa0000002)
        player.refill()
        self.assertEqual(player.status, 0xb0000002)

    def test_fifo_gaps_overflow_and_relock(self):
        rx = Receiver()
        block = [(32, -17)] * 6
        rx.receive(block, accepted=False)
        self.assertEqual(rx.tick(), (0, 0))
        for _ in range(3):
            rx.receive(block)
        self.assertEqual([rx.tick() for _ in range(15)], [(2, -2)] * 12 + [(0, 0)] * 3)
        self.assertEqual((rx.gaps, rx.overflow, rx.rejected), (1, 1, 1))
        rx.receive(block)
        self.assertEqual(rx.tick(), (2, -2))
        rx.reset()
        self.assertEqual(rx.tick(), (0, 0))
        self.assertEqual(rx.gaps, 1)

    def test_wrap_inside_block_and_drop(self):
        with tempfile.TemporaryDirectory() as directory:
            pcm = Path(directory) / 'song.pcm'
            wav = pcm.with_suffix('.wav')
            pcm.write_bytes(b''.join(struct.pack('<ii', n << 12, -1) for n in range(1, 6)))
            rx = render(pcm, wav, 14, drop=1)
            with wave.open(str(wav)) as audio:
                self.assertEqual(audio.getparams()[:4], (2, 3, 48000, 14))
                data = audio.readframes(14)
            self.assertEqual(list(data[::6]), [1, 2, 3, 4, 5, 1] + [0] * 6 + [3, 4])
            self.assertEqual(data[3:6], bytes([255] * 3))
            self.assertEqual(rx.gaps, 1)
