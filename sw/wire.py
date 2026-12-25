"""Candidate 48 kHz frame profile. See docs/SPEC/wire-profile.md."""

from collections.abc import Sequence
from dataclasses import dataclass
from enum import IntFlag
from functools import reduce
from math import lcm
from operator import xor
from struct import Struct, pack, unpack
from zlib import crc32

from .clock import ASSM_SAMPLE_PERIOD
from .interfaces import PCM_MASK, PREAMBLE, check_pcm, decode_mac_wire, mac_wire_bytes

BLOCK_SAMPLES = 6
AUDIO_CHANNELS = 48
ROWS = 11
WORDS_PER_ROW = 32
WIRE_BYTES = 1442
ASSM_FRAME_PERIOD = lcm(ASSM_SAMPLE_PERIOD, BLOCK_SAMPLES) // BLOCK_SAMPLES
PARITY_COLUMNS = (15, 23, 27, 29, 30)
AUX_COLUMNS = (26, 28)
AUDIO_COLUMNS = tuple(column for column in range(31)
                      if column not in PARITY_COLUMNS + AUX_COLUMNS)

def header_crc8(fields: bytes) -> int:
    """Candidate CRC over header octets 16..20, in wire order."""
    if len(fields) != 5:
        raise ValueError('expected five protected header bytes')
    crc = 0xff
    for octet in fields:
        crc ^= octet
        for _ in range(8):
            crc = (crc >> 1) ^ (0xe0 if crc & 1 else 0)
    # Reflected register (0xe0 mirrors 0x07), unreflected check octet.
    return int(f'{crc:08b}'[::-1], 2)


def _header(flags: int) -> bytes:
    prefix = bytes.fromhex('02 00 00 00 00 00 00 00 00 00 00 00 88 dd 01 00')
    fields = bytes((0x31, flags, 0x46, 0, 0))
    return prefix + fields + bytes([header_crc8(fields)])


HEADER = _header(0x01)
ASSM_HEADER = _header(0x11)
HEADER_LAYOUT = Struct('>6s6sHBBBB3sB')
WORD_MASK = (1 << 32) - 1
PCM_BITS = tuple(bit for bit in range(58) if bit not in (26, 27, 55, 56))[:48]


class HeaderError(IntFlag):
    DESTINATION = 1
    SOURCE = 2
    USER = 4
    ETHERTYPE = 8
    PROTOCOL = 16
    FORMAT = 32
    FLAGS = 64
    CHECK = 128


@dataclass(frozen=True, slots=True)
class FrameHeader:
    destination: bytes
    source: bytes
    ethertype: int
    protocol: int
    user: int
    format_code: int
    flags: int
    parameters: bytes
    check: int

    @property
    def assm(self) -> bool:
        return self.flags == 0x11

    def errors(self, *, destination: bytes | None = None, source: bytes | None = None,
               user: int | None = None) -> HeaderError:
        result = HeaderError(0)
        if destination is not None and self.destination != destination:
            result |= HeaderError.DESTINATION
        if source is not None and self.source != source:
            result |= HeaderError.SOURCE
        if user is not None and self.user != user:
            result |= HeaderError.USER
        if self.ethertype != 0x88DD:
            result |= HeaderError.ETHERTYPE
        if self.protocol != 1:
            result |= HeaderError.PROTOCOL
        if self.format_code != 0x31 or self.parameters != b'\x46\x00\x00':
            result |= HeaderError.FORMAT
        if self.flags not in (0x01, 0x11):
            result |= HeaderError.FLAGS
        if self.check != header_crc8(bytes((self.format_code, self.flags)) + self.parameters):
            result |= HeaderError.CHECK
        return result


def parse_header(data: bytes) -> FrameHeader:
    """Parse exactly 22 octets starting at the destination address, even for bad fields."""
    if len(data) != HEADER_LAYOUT.size:
        raise ValueError('expected a 22-byte header')
    return FrameHeader(*HEADER_LAYOUT.unpack(data))


@dataclass(frozen=True, slots=True)
class DecodedFrame:
    samples: tuple[tuple[int, ...], ...]
    assm: bool
    parity_error_rows: int
    header: FrameHeader
    corrected_bits: int = 0


def _pair_bits(left: int, right: int) -> int:
    pair = 0
    for index, position in enumerate(PCM_BITS):
        word = left if index % 2 == 0 else right
        pair |= ((word >> (23 - index // 2)) & 1) << position
    return pair


def _decode_pair(pair: int) -> tuple[int, int]:
    words = [0, 0]
    for index, position in enumerate(PCM_BITS):
        channel = index % 2
        words[channel] = (words[channel] << 1) | ((pair >> position) & 1)
    return tuple((word ^ (1 << 23)) - (1 << 23) for word in words)


def _parity(row: Sequence[int], column: int) -> int:
    bit = 31 ^ column
    return WORD_MASK ^ reduce(xor, (word for index, word in enumerate(row[:column])
                                    if not index & bit), 0)


def _aux_idle(row: int, lane: int) -> int:
    return sum(int((64 * row + 2 * bit + lane) % 11 not in (0, 10)) << bit
               for bit in range(32))


def encode_frame(samples: Sequence[Sequence[int]], *, assm: bool = False) -> bytes:
    """Encode six sample times, each with 48 PCM channels, including preamble and FCS."""
    if len(samples) != BLOCK_SAMPLES or any(len(row) != AUDIO_CHANNELS for row in samples):
        raise ValueError('expected six sample times with 48 PCM channels each')
    segments = []
    for channel in range(0, AUDIO_CHANNELS, 2):
        segment = 0
        for index, sample in enumerate(samples):
            pair = sample[channel], sample[channel + 1]
            check_pcm(pair)
            segment |= _pair_bits(*(word & PCM_MASK for word in pair)) << (58 * index)
        segments.append(segment)

    payload = bytearray()
    for row_index in range(ROWS):
        row = [0] * WORDS_PER_ROW
        for column, segment in zip(AUDIO_COLUMNS, segments, strict=True):
            row[column] = (segment >> (32 * row_index)) & WORD_MASK
        for lane, column in enumerate(AUX_COLUMNS):
            row[column] = _aux_idle(row_index, lane)
        for column in (*PARITY_COLUMNS, 31):
            row[column] = _parity(row, column)
        payload.extend(pack('<32I', *row))
    return mac_wire_bytes((ASSM_HEADER if assm else HEADER) + payload)


def _repair_row(row: list[int], checks: list[int]) -> int:
    # Each bit lane is a separate extended Hamming word. A failed check
    # identifies a zero in the column index, starting with the MSB.
    odd = checks[5]
    if reduce(int.__or__, checks[:5]) & ~odd:
        raise ValueError('bad MAC FCS: uncorrectable FEC lane')
    while odd:
        bit = odd & -odd
        column = 0
        for check in checks[:5]:
            column = (column << 1) | (not (check & bit))
        row[column] ^= bit
        odd ^= bit
    return checks[5].bit_count()


def decode_frame(frame: bytes, *, destination: bytes | None = None, source: bytes | None = None,
                 user: int | None = None, enable_fec: bool = True) -> DecodedFrame:
    """Prefer intact MAC frames; only deliver repairs verified by the original FCS."""
    if len(frame) != WIRE_BYTES:
        raise ValueError('unexpected 48 kHz frame length')
    if not frame.startswith(PREAMBLE):
        raise ValueError('invalid MAC preamble')
    body = frame[8:-4]
    candidate = None if crc32(body).to_bytes(4, 'little') == frame[-4:] else bytearray(frame)
    header = parse_header(body[:HEADER_LAYOUT.size])
    errors = header.errors(destination=destination, source=source, user=user)
    if errors:
        raise ValueError(f'bad 48 kHz header: {errors.name}')
    if candidate is not None and not enable_fec:
        raise ValueError('bad MAC FCS: FEC disabled')
    segments = [0] * len(AUDIO_COLUMNS)
    parity_error_rows = 0
    corrected = 0
    for index in range(ROWS):
        offset = HEADER_LAYOUT.size + index * 128
        row = list(unpack('<32I', body[offset:offset + 128]))
        if enable_fec:
            checks = [row[c] ^ _parity(row, c) for c in (*PARITY_COLUMNS, 31)]
            if any(checks):
                parity_error_rows += 1
                if candidate is not None:
                    corrected += _repair_row(row, checks)
                    candidate[8 + offset:8 + offset + 128] = pack('<32I', *row)
        for lc, column in enumerate(AUDIO_COLUMNS):
            segments[lc] |= row[column] << (32 * index)
    if candidate is not None:
        decode_mac_wire(bytes(candidate))
    samples = tuple(tuple(word for segment in segments
                          for word in _decode_pair(segment >> (58 * index)))
                    for index in range(BLOCK_SAMPLES))
    return DecodedFrame(samples, header.assm, parity_error_rows, header, corrected)
