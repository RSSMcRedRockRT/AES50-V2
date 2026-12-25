import unittest
from itertools import combinations

from sw.wire import decode_frame, encode_frame


class FecTests(unittest.TestCase):
    samples = tuple(tuple(1000 * i - j for j in range(48)) for i in range(6))
    frame = encode_frame(samples, assm=True)

    def test_all_column_lane_positions(self):
        for bit in range(1024):
            frame = bytearray(self.frame)
            frame[30 + bit // 8] ^= 1 << (bit % 8)
            result = decode_frame(bytes(frame))
            self.assertEqual(result.samples, self.samples, bit)
            self.assertEqual((result.corrected_bits, result.parity_error_rows), (1, 1))

    def test_all_double_errors_in_one_lane(self):
        for a, b in combinations(range(32), 2):
            frame = bytearray(self.frame)
            for c in (a, b):
                frame[30 + 4*c] ^= 1
            with self.assertRaisesRegex(ValueError, 'uncorrectable'):
                decode_frame(bytes(frame))

    def test_triple_error_fails_fcs(self):
        frame = bytearray(self.frame)
        for c in (1, 2, 3):
            frame[30 + 4*c] ^= 1
        with self.assertRaisesRegex(ValueError, 'bad MAC FCS$'):
            decode_frame(bytes(frame))
