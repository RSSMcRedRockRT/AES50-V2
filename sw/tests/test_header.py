import unittest

from sw.interfaces import mac_wire_bytes
from sw.wire import ASSM_HEADER, HEADER, HeaderError, decode_frame, header_crc8, parse_header


class HeaderTests(unittest.TestCase):
    def test_crc8(self):
        for fields, check in [('3101060000', 0xcc), ('3111060000', 0x7c),
                              ('3101460000', 0x1a), ('3111460000', 0xaa),
                              ('3101560000', 0x4b), ('3111560000', 0xfb),
                              ('0000000000', 0x39), ('ffffffffff', 0xde), ('0001020304', 0x83)]:
            self.assertEqual(header_crc8(bytes.fromhex(fields)), check)
        for size in (0, 4, 6):
            with self.assertRaises(ValueError):
                header_crc8(bytes(size))

    def test_known_headers(self):
        for raw, marked in [(HEADER, False), (ASSM_HEADER, True)]:
            header = parse_header(raw)
            self.assertEqual(header.assm, marked)
            self.assertEqual(header.errors(), 0)
            self.assertEqual(header.ethertype, 0x88DD)
            self.assertEqual(header.protocol, 1)
            self.assertEqual(header.check, 0xAA if marked else 0x1A)
        for malformed in (HEADER[:-1], HEADER + b'\0'):
            with self.assertRaises(ValueError):
                parse_header(malformed)

    def test_optional_filters_and_byte_order(self):
        dst = bytes.fromhex('123456789abc')
        src = bytes.fromhex('fedcba987654')
        raw = dst + src + HEADER[12:15] + b'\x98' + HEADER[16:]
        frame = mac_wire_bytes(raw + bytes(1408))
        header = decode_frame(frame).header
        self.assertEqual((header.destination, header.source, header.user), (dst, src, 0x98))
        self.assertEqual(decode_frame(frame, destination=dst, source=src, user=0x98).header, header)
        self.assertEqual(header.errors(destination=src, source=dst, user=0), 7)
        with self.assertRaisesRegex(ValueError, 'SOURCE'):
            decode_frame(frame, source=dst)

    def test_errors_with_valid_fcs(self):
        for offset, reason in [(12, HeaderError.ETHERTYPE), (13, HeaderError.ETHERTYPE),
                               (14, HeaderError.PROTOCOL), (16, HeaderError.FORMAT),
                               (17, HeaderError.FLAGS), (18, HeaderError.FORMAT),
                               (19, HeaderError.FORMAT), (20, HeaderError.FORMAT),
                               (21, HeaderError.CHECK)]:
            with self.subTest(offset=offset):
                raw = bytearray(HEADER)
                raw[offset] ^= 1
                protected = 16 <= offset <= 20
                self.assertEqual(parse_header(raw).errors(), reason | HeaderError.CHECK if protected else reason)
                with self.assertRaisesRegex(ValueError, reason.name):
                    decode_frame(mac_wire_bytes(bytes(raw) + bytes(1408)))
                if protected:
                    raw[21] = header_crc8(raw[16:21])
                    self.assertEqual(parse_header(raw).errors(), reason)
        self.assertEqual(parse_header(ASSM_HEADER[:-1] + HEADER[-1:]).errors(), HeaderError.CHECK)
