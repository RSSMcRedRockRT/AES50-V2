"""Candidate 48 kHz frame profile. See docs/SPEC/wire-profile.md."""

from collections.abc import Sequence
from dataclasses import dataclass
from functools import reduce
from math import lcm
from operator import xor
from struct import pack, unpack

from .clock import ASSM_SAMPLE_PERIOD
from .interfaces import PCM_MASK, check_pcm, decode_mac_wire, mac_wire_bytes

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
HEADER = bytes.fromhex('02 00 00 00 00 00 00 00 00 00 00 00 88 dd 01 00 31 01 46 00 00 1a')
ASSM_HEADER = HEADER[:17] + bytes.fromhex('11 46 00 00 aa')
WORD_MASK = (1 << 32) - 1
PCM_BITS = tuple(bit for bit in range(58) if bit not in (26, 27, 55, 56))[:48]


@dataclass(frozen=True, slots=True)
class DecodedFrame:
    samples: tuple[tuple[int, ...], ...]
    assm: bool
    parity_error_rows: int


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


def decode_frame(frame: bytes) -> DecodedFrame:
    """Decode a valid header and FCS, and report row parity for diagnostics."""
    if len(frame) != WIRE_BYTES:
        raise ValueError('unexpected 48 kHz frame length')
    body = decode_mac_wire(frame)
    # Address, source and user octets are not used to identify this profile.
    header = bytes(body[:22])
    header_key = header[12:15], header[16:22]
    if header_key not in ((HEADER[12:15], HEADER[16:]),
                          (ASSM_HEADER[12:15], ASSM_HEADER[16:])):
        raise ValueError('unsupported 48 kHz format or bad header check')
    segments = [0] * len(AUDIO_COLUMNS)
    parity_error_rows = 0
    for index in range(ROWS):
        offset = 22 + index * 128
        row = unpack('<32I', body[offset:offset + 128])
        parity_error_rows += int(any(row[column] != _parity(row, column)
                                     for column in (*PARITY_COLUMNS, 31)))
        for lc, column in enumerate(AUDIO_COLUMNS):
            segments[lc] |= row[column] << (32 * index)
    samples = tuple(tuple(word for segment in segments
                          for word in _decode_pair(segment >> (58 * index)))
                    for index in range(BLOCK_SAMPLES))
    return DecodedFrame(samples, header[17] == ASSM_HEADER[17], parity_error_rows)
