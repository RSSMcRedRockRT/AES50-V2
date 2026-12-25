"""Generate frame stimuli and Python expectations for tb_header."""

from pathlib import Path

from sw.interfaces import mac_wire_bytes
from sw.wire import ASSM_HEADER, HEADER, decode_frame, encode_frame, header_crc8, parse_header


STRICT = dict(destination=bytes.fromhex('123456789abc'),
              source=bytes.fromhex('fedcba987654'), user=0x98)


def cases():
    samples = [(i + 1, -i - 1) + (0,) * 46 for i in range(6)]
    normal = encode_frame(samples)
    payload = normal[30:-4]
    match = STRICT['destination'] + STRICT['source'] + HEADER[12:15] + b'\x98' + HEADER[16:]
    yield 'normal', normal
    yield 'assm', encode_frame(samples, assm=True)
    yield 'strict', mac_wire_bytes(match + payload)
    # Fixed upstream FFI octets, never generated from the CRC under test.
    for rate, plain, marked in [('44100', '3101060000cc', '31110600007c'),
                                ('48000', '31014600001a', '3111460000aa'),
                                ('96000', '31015600004b', '3111560000fb')]:
        for mode, ffi in [('normal', plain), ('assm', marked)]:
            yield f'crc_{rate}_{mode}', mac_wire_bytes(match[:16] + bytes.fromhex(ffi) + payload)
    for bit in range(40):
        raw = bytearray(match)
        raw[16 + bit // 8] ^= 1 << (bit % 8)
        raw[21] = header_crc8(raw[16:21])
        yield f'repaired_{bit}', mac_wire_bytes(bytes(raw) + payload)
    # Recompute FCS after every edit so a broken header cannot hide behind a bad FCS.
    for bit in range(176):
        raw = bytearray(match)
        raw[bit // 8] ^= 1 << (bit % 8)
        yield f'flip_{bit}', mac_wire_bytes(bytes(raw) + payload)
    yield 'multiple', mac_wire_bytes(bytes(22) + payload)
    yield 'bad_fcs', normal[:-1] + bytes([normal[-1] ^ 1])
    yield 'bad_sfd', normal[:7] + b'\x55' + normal[8:]
    yield 'short_payload', mac_wire_bytes(match + payload[:-1])
    yield 'short_header', normal[:29]
    yield 'short_preamble', normal[:3]
    yield 'recover', mac_wire_bytes(match[:16] + ASSM_HEADER[16:] + payload)


def expected(frame, **filters):
    errors = parse_header(frame[8:30]).errors(**filters) if len(frame) >= 30 else 0
    try:
        decoded = decode_frame(frame, **filters)
    except ValueError:
        return f'{errors:02x} 0 0'
    block = int(decoded.assm)
    for sample in decoded.samples:
        for word in sample[:2]:
            block = (block << 24) | (word & 0xffffff)
    return f'{errors:02x} 1 {block:073x}'


if __name__ == '__main__':
    # Obtain every possible register state after four bytes by varying byte 3.
    # A final zero byte would advance the state, so compute the prefix by
    # polynomial division instead of calling the five-byte API on a short input.
    prefixes = {}
    for value in range(256):
        prefix = bytes((0, 0, 0, value))
        dividend = (0xff << 32) ^ (int(f'{value:08b}'[::-1], 2) << 8)
        for bit in range(39, 7, -1):
            if dividend & (1 << bit):
                dividend ^= 0x107 << (bit - 8)
        prefixes[dividend] = prefix
    with Path('build/sim/crc8.hex').open('w') as out:
        for state in range(256):
            for data in range(256):
                print(f'{header_crc8(prefixes[state] + bytes([data])):02x}', file=out)
    with (Path('build/sim/header.txt').open('w') as out,
          Path('build/sim/header_fifo.hex').open('w') as fifo):
        for name, frame in cases():
            print(name, len(frame), frame[::-1].hex(), expected(frame),
                  expected(frame, **STRICT), file=out)
            if name in ('flip_96', 'flip_168', 'recover'):
                print(frame[::-1].hex(), file=fifo)
