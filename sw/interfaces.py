from collections.abc import Iterable, Iterator, Sequence
from zlib import crc32

PCM_MASK = (1 << 24) - 1
PCM_MIN = -(1 << 23)
PCM_MAX = (1 << 23) - 1
PREAMBLE = bytes.fromhex('55 55 55 55 55 55 55 D5')
RMII_GAP_CYCLES = 48

type Stereo = tuple[int, int]
type PinPair = tuple[int, int]


def check_pcm(sample: Stereo) -> None:
    if (not isinstance(sample, tuple) or len(sample) != 2 or
            any(type(word) is not int or not PCM_MIN <= word <= PCM_MAX for word in sample)):
        raise ValueError('expected two signed 24-bit PCM samples')


def i2s_encode(sample: Stereo) -> tuple[PinPair, ...]:
    """Return (WS, SD) at each rising BCLK edge, starting on WS falling."""
    check_pcm(sample)
    edges = []
    for ws, word in enumerate(sample):
        bits = word & PCM_MASK
        edges.append((ws, 0))
        edges.extend((ws, (bits >> bit) & 1) for bit in range(23, -1, -1))
        edges.extend([(ws, 0)] * 7)
    return tuple(edges)


def i2s_decode(edges: Sequence[PinPair]) -> Stereo:
    if len(edges) != 64:
        raise ValueError('expected 64 rising BCLK edges')
    words = []
    for channel in range(2):
        word = 0
        for offset, (ws, sd) in enumerate(edges[channel * 32:(channel + 1) * 32]):
            if ws != channel or sd not in (0, 1):
                raise ValueError('invalid I2S WS or SD')
            if 1 <= offset <= 24:
                word = (word << 1) | sd
        words.append(word if word < 1 << 23 else word - (1 << 24))
    return words[0], words[1]


def mac_wire_bytes(body: bytes) -> bytes:
    """Serialize a padded, untagged MAC body (DA through payload)."""
    if not 60 <= len(body) <= 1514:
        raise ValueError('expected a MAC body of 60 through 1514 bytes')
    return PREAMBLE + body + crc32(body).to_bytes(4, 'little')


def decode_mac_wire(frame: bytes) -> bytes:
    if not frame.startswith(PREAMBLE) or not 72 <= len(frame) <= 1526:
        raise ValueError('invalid MAC preamble or frame length')
    body = frame[8:-4]
    if frame[-4:] != crc32(body).to_bytes(4, 'little'):
        raise ValueError('bad MAC FCS')
    return body


def rmii_tx_cycles(bodies: Iterable[bytes]) -> Iterator[PinPair]:
    """Yield (TX_EN, TXD) at 50 MHz, with the minimum interframe gap."""
    for index, body in enumerate(bodies):
        frame = mac_wire_bytes(body)
        if index:
            yield from ((0, 0) for _ in range(RMII_GAP_CYCLES))
        yield from ((1, dibit) for dibit in rmii_dibits(frame))


def rmii_dibits(frame: bytes) -> tuple[int, ...]:
    return tuple((byte >> bit) & 3 for byte in frame for bit in range(0, 8, 2))


def rmii_frame_bytes(dibits: Sequence[int]) -> bytes:
    """Convert one contiguous burst of valid dibits to bytes."""
    if len(dibits) % 4 or any(not 0 <= dibit <= 3 for dibit in dibits):
        raise ValueError('invalid RMII dibit or byte alignment')
    return bytes(sum(dibits[offset + phase] << (2 * phase) for phase in range(4))
                 for offset in range(0, len(dibits), 4))
