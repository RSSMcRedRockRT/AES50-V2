import unittest

from sw.clock import AUDIO_CLOCK_HZ, WATCHDOG_TICKS, SyncReceiver, first_master_assm, master_sync_pulse
from sw.model import SAMPLE_PERIOD, DuplexLink
from sw.wire import ASSM_FRAME_PERIOD, BLOCK_SAMPLES


class MasterClockTests(unittest.TestCase):
    def test_sampled_width_margin_and_recovery(self):
        for width in (5, 6, 7, 8, 9, 10, 11):
            with self.subTest(width=width):
                receiver = SyncReceiver()
                receiver.edge(16, True)
                receiver.edge(16 + width, False)
                self.assertEqual(receiver.anchor, 0 if width >= 10 else None)
        receiver = SyncReceiver()
        interval = 2048 * 1024
        for tick in range(0, interval + 32, 16):
            width = {0: 6, 16: 9, interval: 6, interval + 16: 10}.get(tick, 8)
            receiver.edge(tick, True)
            receiver.edge(tick + width, False)
            if tick <= interval:
                self.assertIsNone(receiver.anchor)
        self.assertTrue(receiver.locked)
        self.assertEqual(receiver.anchor, interval)

    def test_clock_edges_repeat_and_align_to_sample_boundaries(self):
        self.assertEqual(AUDIO_CLOCK_HZ, 49_152_000)
        for sample in (2048, 4096, 6144, 8192):
            pulse = sample * 64
            pulses = [master_sync_pulse(index) for index in range(pulse - 1, pulse + 3)]
            self.assertEqual([edge.fall_tick - edge.rise_tick for edge in pulses], [8, 6, 10, 8])
            self.assertEqual(pulses[1].rise_tick, sample * 1024)
            self.assertEqual([b.rise_tick - a.rise_tick for a, b in zip(pulses, pulses[1:])],
                             [16, 16, 16])
        start = master_sync_pulse(0)
        self.assertEqual((start.rise_tick, start.fall_tick), (0, 8))
        self.assertEqual(ASSM_FRAME_PERIOD * BLOCK_SAMPLES, 6144)

    def test_first_usable_master_assm(self):
        self.assertEqual(first_master_assm(0), 2048)
        self.assertEqual(first_master_assm(2048), 2048)
        self.assertEqual(first_master_assm(2049), 4096)

    def test_receiver_qualifies_edges_detects_only_long_and_times_out(self):
        rx = SyncReceiver(lock_ticks=16)
        for rise, width in ((0, 8), (16, 6), (32, 8)):
            rx.edge(rise, True)
            rx.edge(rise + width, False)
            self.assertIsNone(rx.anchor)
        self.assertTrue(rx.locked)
        rx.edge(48, True)
        rx.edge(58, False)
        self.assertEqual(rx.anchor, 32)
        rx.advance(58 + WATCHDOG_TICKS - 1)
        self.assertTrue(rx.locked)
        rx.advance(58 + WATCHDOG_TICKS)
        self.assertFalse(rx.locked)
        self.assertIsNone(rx.anchor)
        rx.edge(100, True)
        rx.edge(108, False)
        self.assertFalse(rx.locked)
        rx.edge(116, True)
        self.assertTrue(rx.locked)
        self.assertIsNone(rx.anchor)

    def test_duplex_starts_at_master_anchor_and_reacquires_without_resetting_clock(self):
        link = DuplexLink(master_timed=True)
        for index in range(8199):
            connected = not 4104 <= index < 4106
            pcm = ((11, -11), (21, -21)) if index < 4104 else ((31, -31), (41, -41))
            forward, reverse = link.step(*pcm, sync_ok=connected)
            if index in (2048, 2049, 4089, 4104, 4106, 8185):
                self.assertEqual((forward.state, reverse.state), ('unlocked', 'unlocked'))
                self.assertEqual((forward.pcm_out, reverse.pcm_out), ((0, 0), (0, 0)))
            if index in (4090, 8186):
                self.assertEqual((forward.epoch_tick, reverse.epoch_tick), (0, 0))
            if index in (4095, 8191):
                self.assertEqual((forward.tx_block, reverse.tx_block), (0, 0))
            if index in (4102, 8198):
                self.assertEqual((forward.rx_block, reverse.rx_block), (0, 0))
                self.assertEqual((forward.pcm_out, reverse.pcm_out), pcm)
                self.assertEqual((forward.rx_time, reverse.rx_time), (index * SAMPLE_PERIOD,) * 2)
        self.assertEqual((forward.sync_losses, reverse.sync_losses), (1, 1))
        self.assertEqual((forward.missing_blocks, reverse.missing_blocks), (0, 0))
