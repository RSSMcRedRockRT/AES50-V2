"""Exercise full wire frames without regenerating the FCS after link errors."""

from pathlib import Path

from sw.interfaces import mac_wire_bytes
from sw.wire import decode_frame, encode_frame


def cases(frame):
    def flip(*positions):
        result = bytearray(frame)
        for bit in positions:
            result[30 + bit // 8] ^= 1 << (bit % 8)
        return bytes(result)

    yield 'clean', frame, 0, 0
    for c in range(32):
        yield f'column_{c}', flip(32*c + c), 1, 1
    for r in range(11):
        yield f'audio_row_{r}', flip(*range(1024*r, 1024*r + 32)), 32, 1
    yield 'diagonal', flip(*(33*i for i in range(32))), 32, 1
    yield 'boundary', flip(*range(1007, 1039)), 32, 2
    yield 'last_bit', flip(11263), 1, 1
    yield 'all_lanes', flip(*(1024*r + 33*i for r in range(11) for i in range(32))), 352, 11
    yield 'double', flip(0, 32), None, 0
    yield 'burst33', flip(*range(33)), None, 0
    yield 'triple', flip(0, 32, 64), None, 0
    yield 'undetected_by_hamming', flip(0, 32, 64, 96), None, 0
    yield 'mixed', flip(0, 1024, 1056), None, 0
    yield 'bad_fcs_and_payload', flip(0, 11264), None, 0
    yield 'bad_header_and_payload', flip(-48, 0), None, 0
    yield 'valid_fcs_parity', mac_wire_bytes(flip(15*32)[8:-4]), 0, 1
    yield 'recovery', flip(0), 1, 1


def generate(out):
    for marked in (False, True):
        samples = tuple(tuple((1 if (i+j) % 2 else -1) * (100000*i + j + 1)
                              for j in range(48)) for i in range(6))
        frame = encode_frame(samples, assm=marked)
        for name, data, count, rows in cases(frame):
            try:
                result = decode_frame(data)
            except ValueError:
                if count is not None:
                    raise
                pcm = 0
            else:
                if (result.samples, result.assm, result.corrected_bits, result.parity_error_rows) != (
                        samples, marked, count, rows):
                    raise AssertionError(name)
                pcm = int(result.assm)
                for sample in result.samples:
                    for word in sample[:2]:
                        pcm = (pcm << 24) | (word & 0xffffff)
            print(f'{int(marked)}_{name}', data[::-1].hex(), int(count is not None),
                  count or 0, rows, f'{pcm:073x}', file=out)


if __name__ == '__main__':
    with Path('build/sim/fec.txt').open('w') as out:
        generate(out)
