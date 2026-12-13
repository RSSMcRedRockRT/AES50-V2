import unittest

from sw.interfaces import (decode_mac_wire, i2s_decode, i2s_encode, mac_wire_bytes,
                           rmii_frame_bytes, rmii_tx_cycles)
from sw.model import AudioPath, BLOCK_PERIOD, CDC_CYCLES, DuplexLink, Fault, RMII_PERIOD, WIRE_PERIOD
from sw.wire import decode_frame, encode_frame


class InterfaceTests(unittest.TestCase):
    def test_i2s_signed_words_and_ws_alignment(self):
        samples = (-8388608, 8388607)
        edges = i2s_encode(samples)
        left = (0, 1) + (0,) * 30
        right = (0, 0) + (1,) * 23 + (0,) * 7
        expected = tuple((0, bit) for bit in left) + tuple((1, bit) for bit in right)
        self.assertEqual(edges, expected)
        self.assertEqual(i2s_decode(expected), samples)

    def test_i2s_bad_ws_and_padding(self):
        edges = list(i2s_encode((-1, 0x55aa)))
        edges[32] = (1, 1)
        self.assertEqual(i2s_decode(edges), (-1, 0x55aa))
        edges[32] = (0, 1)
        with self.assertRaisesRegex(ValueError, 'WS or SD'):
            i2s_decode(edges)
        with self.assertRaisesRegex(ValueError, '64 rising'):
            i2s_decode(edges[:-1])

    def test_mac_known_fcs_and_bad_frames(self):
        body = bytes(range(60))
        expected = bytes.fromhex('55 55 55 55 55 55 55 D5') + body + bytes.fromhex('EE 7F EC B0')
        self.assertEqual(mac_wire_bytes(body), expected)
        self.assertEqual(decode_mac_wire(expected), body)
        altered = bytearray(expected)
        altered[20] ^= 1
        with self.assertRaisesRegex(ValueError, 'FCS'):
            decode_mac_wire(altered)
        with self.assertRaisesRegex(ValueError, 'preamble'):
            decode_mac_wire(bytes(72))
        with self.assertRaisesRegex(ValueError, '60 through 1514'):
            mac_wire_bytes(bytes(59))

    def test_rmii_wire_order_and_gap(self):
        body = bytes(range(60))
        trace = list(rmii_tx_cycles([body, body]))
        self.assertEqual(len(trace), 624)
        self.assertEqual(trace[:32], [(1, 1)] * 31 + [(1, 3)])
        self.assertEqual(trace[32:40], [(1, 0)] * 4 + [(1, 1)] + [(1, 0)] * 3)
        self.assertTrue(all(valid == 1 for valid, _ in trace[:288] + trace[336:]))
        self.assertEqual(trace[288:336], [(0, 0)] * 48)
        wire = rmii_frame_bytes([dibit for _, dibit in trace[:288]])
        self.assertEqual(decode_mac_wire(wire), body)
        with self.assertRaisesRegex(ValueError, 'alignment'):
            rmii_frame_bytes([1, 2, 3])


class AudioPathTests(unittest.TestCase):
    def test_earlier_rx_assm_at_playout_boundary(self):
        tx_assm = BLOCK_PERIOD + 1
        available = BLOCK_PERIOD - WIRE_PERIOD - (2 * CDC_CYCLES + 1) * RMII_PERIOD + 1
        for offset in [*range(-available - 2, -available + 3), 0, RMII_PERIOD]:
            with self.subTest(rx_assm_offset=offset):
                model = AudioPath()
                model.synchronize(tx_assm, tx_assm + offset)
                for _ in range(6):
                    frame = model.tx_sample((111, -111))
                first = [model.rx_sample() for _ in range(13)][-1]
                self.assertEqual(first.time - frame.arrival_time, offset + available)
                self.assertEqual(first.pcm, (111, -111) if offset + available >= 0 else (0, 0))
                self.assertEqual(model.missing_blocks, int(offset + available < 0))

    def test_rx_slot_uses_locally_observed_preamble(self):
        # Make the simulated link delay large enough to distinguish the two slots.
        link_delay = BLOCK_PERIOD // 2 + 5 * RMII_PERIOD
        model = AudioPath(rx_link_delay=link_delay)
        model.synchronize(BLOCK_PERIOD, BLOCK_PERIOD + link_delay)
        for _ in range(6):
            frame = model.tx_sample((73, -73))
        self.assertEqual(frame.rx_preamble_time - frame.launch_time, link_delay)
        first = [model.rx_sample() for _ in range(13)][-1]
        self.assertEqual((first.block, first.pcm), (0, (73, -73)))

    def test_parity_diagnostic_preserves_timed_playback(self):
        model = AudioPath()
        model.synchronize(BLOCK_PERIOD, BLOCK_PERIOD)
        body = bytearray(decode_mac_wire(encode_frame([(17, -17) + (0,) * 46] * 6, assm=True)))
        body[22 + 15 * 4] ^= 1
        model.receive_frame(mac_wire_bytes(body), rx_preamble_time=BLOCK_PERIOD,
                            arrival_time=BLOCK_PERIOD + WIRE_PERIOD)
        first = [model.rx_sample() for _ in range(13)][-1]
        self.assertEqual((first.pcm, first.fault), ((17, -17), None))
        self.assertEqual((model.parity_error_frames, model.rejected_blocks), (1, 0))

    def test_free_running_faster_rx_eventually_misses_blocks(self):
        reference = AudioPath()
        fast_rx = AudioPath(rx_period_ppm=-1000)
        for tick in range(600):
            baseline = reference.step((1, -1))
            drifted = fast_rx.step((1, -1))
            if tick == 12:
                self.assertEqual(drifted.pcm_out, baseline.pcm_out)
        self.assertEqual(baseline.missing_blocks, 0)
        self.assertGreater(drifted.missing_blocks, 0)
        self.assertGreater(drifted.late_blocks, 0)

    def test_deadline_and_late_block_do_not_move_next_slot(self):
        slack = BLOCK_PERIOD - WIRE_PERIOD - 2 * CDC_CYCLES * RMII_PERIOD
        for delay in (slack, slack + 1):
            with self.subTest(delay=delay):
                model = AudioPath()
                trace = [model.step((i + 1, -i - 1), extra_delay=delay if i == 5 else 0)
                         for i in range(20)]
                self.assertEqual(trace[5].arrival_time - trace[12].rx_time, delay - slack)
                expected = [(i, -i) for i in range(1, 7)] if delay == slack else [(0, 0)] * 6
                self.assertEqual([point.pcm_out for point in trace[12:18]], expected)
                self.assertEqual(trace[18].pcm_out, (7, -7))
                self.assertEqual(trace[18].missing_blocks, int(delay > slack))
                self.assertEqual(trace[18].late_blocks, int(delay > slack))

    def test_separate_assm_origins_and_rmii_phase(self):
        model = AudioPath()
        model.synchronize(BLOCK_PERIOD + 1, BLOCK_PERIOD + 10_000)
        for i in range(5):
            self.assertIsNone(model.tx_sample((i + 1, -i - 1)))
        launch = model.tx_sample((6, -6))
        self.assertTrue(launch.assm)
        self.assertEqual(launch.launch_time, BLOCK_PERIOD + 3 * RMII_PERIOD)
        self.assertEqual(launch.arrival_time, launch.launch_time + WIRE_PERIOD +
                         CDC_CYCLES * RMII_PERIOD)
        tick = [model.rx_sample() for _ in range(13)][-1]
        self.assertEqual((tick.epoch_tick, tick.time, tick.block, tick.pcm),
                         (12, 2 * BLOCK_PERIOD + 10_000, 0, (1, -1)))

    def test_duplex_loses_sync_together_and_flushes_pending_audio(self):
        link = DuplexLink()
        for _ in range(19):
            full = link.step((1, -1), (2, -2))
        self.assertEqual([point.pcm_out for point in full], [(1, -1), (2, -2)])
        lost = link.step((1, -1), (2, -2), sync_ok=False)
        self.assertTrue(all(point.sync_losses == 1 and point.pcm_out == (0, 0) for point in lost))
        for _ in range(12):
            self.assertTrue(all(point.pcm_out == (0, 0) for point in link.step((3, -3), (4, -4))))
        self.assertEqual([point.pcm_out for point in link.step((3, -3), (4, -4))],
                         [(3, -3), (4, -4)])

    def test_fixed_latency_and_block_events(self):
        model = AudioPath()
        samples = [(i + 1, -i - 9) for i in range(256)]
        trace = [model.step(sample) for sample in samples]
        self.assertEqual([point.pcm_out for point in trace], [(0, 0)] * 12 + samples[:-12])
        self.assertEqual([point.tick for point in trace if point.tx_block is not None],
                         list(range(5, 256, 6)))
        self.assertEqual([point.tick for point in trace if point.rx_block is not None],
                         list(range(12, 256, 6)))
        self.assertEqual([point.state for point in trace[:13]], ['priming'] * 12 + ['run'])

    def test_dropped_and_rejected_blocks(self):
        model = AudioPath()
        faults = {5: Fault.DROP, 11: Fault.REJECT}
        trace = [model.step((i + 1, -i - 1), fault=faults.get(i)) for i in range(30)]
        self.assertEqual([point.pcm_out for point in trace[:24]], [(0, 0)] * 24)
        self.assertEqual([point.pcm_out for point in trace[24:]], [(i, -i) for i in range(13, 19)])
        self.assertEqual(trace[12].rx_fault, Fault.DROP)
        self.assertEqual(trace[18].rx_fault, Fault.REJECT)
        self.assertEqual((trace[-1].missing_blocks, trace[-1].rejected_blocks), (1, 1))

    def test_lose_sync_at_playout_boundary_and_reprime(self):
        model = AudioPath()
        for i in range(18):
            model.step((1, -1), fault=Fault.DROP if i == 11 else None)
        first = model.step((1, -1), sync_ok=False)
        second = model.step((1, -1), sync_ok=False)
        self.assertEqual((first.state, first.epoch_tick, first.rx_block), ('unlocked', None, None))
        self.assertEqual((first.pcm_out, second.pcm_out), ((0, 0), (0, 0)))
        self.assertEqual((second.sync_losses, second.missing_blocks), (1, 0))
        resumed = [model.step((30 + i, -50 - i)) for i in range(14)]
        self.assertEqual([point.pcm_out for point in resumed], [(0, 0)] * 12 + [(30, -50), (31, -51)])
        self.assertEqual((resumed[5].tx_block, resumed[12].rx_block), (0, 0))
        self.assertEqual((resumed[0].tick, resumed[0].epoch_tick), (20, 0))

    def test_invalid_inputs_do_not_advance_time(self):
        model = AudioPath()
        with self.assertRaisesRegex(ValueError, '24-bit'):
            model.step((1 << 23, 0))
        with self.assertRaisesRegex(ValueError, 'boundary'):
            model.step((0, 0), fault=Fault.DROP)
        self.assertEqual(model.step((0, 0)).tick, 0)


class WireProfileTests(unittest.TestCase):
    def test_candidate_layout_header_and_bit_positions(self):
        samples = [(0,) * 48 for _ in range(6)]
        samples[0] = (-8388608, 1) + (0,) * 46
        frame = encode_frame(samples, assm=True)
        self.assertEqual(len(frame), 1442)
        self.assertEqual(frame[20:30], bytes.fromhex('88 DD 01 00 31 11 46 00 00 AA'))
        self.assertEqual(frame[30:34], bytes.fromhex('01 00 00 00'))
        self.assertEqual(frame[158:162], bytes.fromhex('00 00 02 00'))
        self.assertEqual(frame[90:94], bytes.fromhex('FE FF FF FF'))
        decoded = decode_frame(frame)
        self.assertEqual((decoded.samples, decoded.assm, decoded.parity_error_rows),
                         (tuple(samples), True, 0))

    def test_full_channel_roundtrip_and_parity_diagnostic(self):
        samples = tuple(tuple((-1 if channel % 2 else 1) * (row * 100 + channel)
                              for channel in range(48)) for row in range(6))
        frame = encode_frame(samples)
        decoded = decode_frame(frame)
        self.assertEqual((decoded.samples, decoded.assm, decoded.parity_error_rows), (samples, False, 0))
        with self.assertRaisesRegex(ValueError, 'FCS'):
            decode_frame(frame[:-1] + bytes([frame[-1] ^ 1]))
        body = bytearray(decode_mac_wire(frame))
        body[22 + 15 * 4] ^= 1
        decoded = decode_frame(mac_wire_bytes(body))
        self.assertEqual((decoded.samples, decoded.parity_error_rows), (samples, 1))
        body[18] = 0
        with self.assertRaisesRegex(ValueError, 'header'):
            decode_frame(mac_wire_bytes(body))

    def test_documented_short_variant_remains_out_of_scope(self):
        full_body = decode_mac_wire(encode_frame([(0,) * 48] * 6))
        short = mac_wire_bytes(full_body[:-4])
        self.assertEqual(len(short) - 8, 1430)
        with self.assertRaisesRegex(ValueError, 'length'):
            decode_frame(short)
