import math
import random
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory

from sw.model import DuplexLink, Fault, LATENCY_SAMPLES, SILENCE
from sw.system import read_wav, simulate_wav, write_wav


class SystemTests(unittest.TestCase):
    def test_stereo_sine_and_random_pcm_at_fixed_delay(self):
        sine = [(round(2**21 * math.sin(math.tau * tick / 48)),
                 round(2**21 * math.sin(math.tau * tick / 32))) for tick in range(79)]
        rng = random.Random(20261213)
        noise = [(rng.randrange(-2**23, 2**23), rng.randrange(-2**23, 2**23)) for _ in range(97)]
        a_out, b_out = simulate_wav(sine, noise, data_delay=210, sync_delay_ticks=3)
        self.assertEqual(a_out, [SILENCE] * LATENCY_SAMPLES + noise)
        self.assertEqual(b_out, [SILENCE] * LATENCY_SAMPLES + sine)

    def test_faults_on_the_two_board_link(self):
        link = DuplexLink(master_timed=True)
        source_a, source_b = (77, -88), (-44, 55)
        for tick in range(4124):
            forward, reverse = link.step(source_a, source_b,
                                         sync_ok=tick < 4120,
                                         forward_fault=Fault.REJECT if tick == 4095 else None,
                                         reverse_delay=30_000 if tick == 4101 else 0)
            if 4102 <= tick < 4108:
                self.assertEqual((forward.pcm_out, reverse.pcm_out), (SILENCE, source_b))
            if 4108 <= tick < 4114:
                self.assertEqual((forward.pcm_out, reverse.pcm_out), (source_a, SILENCE))
            if 4114 <= tick < 4120:
                self.assertEqual((forward.pcm_out, reverse.pcm_out), (source_a, source_b))
            if tick >= 4120:
                self.assertEqual((forward.pcm_out, reverse.pcm_out), (SILENCE, SILENCE))
        self.assertEqual((forward.rejected_blocks, reverse.missing_blocks, reverse.late_blocks), (1, 1, 1))
        self.assertEqual((forward.sync_losses, reverse.sync_losses), (1, 1))

    def test_wav_signed_pcm_roundtrip(self):
        with TemporaryDirectory() as directory:
            path = Path(directory)
            pcm16 = [(-8388608, 8388352), (256, -256)] * 9
            pcm24 = [(-8388608, 8388607), (1, -1)] * 11
            write_wav(path / 'a.wav', 2, pcm16)
            write_wav(path / 'b.wav', 3, pcm24)
            width_a, a = read_wav(path / 'a.wav')
            width_b, b = read_wav(path / 'b.wav')
            a_out, b_out = simulate_wav(a, b, trace=path / 'trace.csv')
            write_wav(path / 'a-out.wav', width_b, a_out)
            write_wav(path / 'b-out.wav', width_a, b_out)
            self.assertEqual(read_wav(path / 'a-out.wav'), (3, [SILENCE] * 12 + pcm24))
            self.assertEqual(read_wav(path / 'b-out.wav'), (2, [SILENCE] * 12 + pcm16))
            self.assertIn('a_rx_fault,b_rx_fault', (path / 'trace.csv').read_text())
