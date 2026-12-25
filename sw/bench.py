"""Model the DDR sender and the UltraZed-EV ordered FIFO receiver."""
import argparse
from collections import deque
from mmap import ACCESS_READ, mmap
from pathlib import Path
from struct import Struct
from tempfile import NamedTemporaryFile
import wave

from .wire import AUDIO_CHANNELS, BLOCK_SAMPLES, HEADER_LAYOUT, ROWS, WORDS_PER_ROW, decode_frame, encode_frame
from .interfaces import PREAMBLE

PAIR = Struct('<ii')
SILENCE = (0, 0)
PAYLOAD_OFFSET = len(PREAMBLE) + HEADER_LAYOUT.size
PAYLOAD_BITS = ROWS * WORDS_PER_ROW * 32


class Player:
    def __init__(self, pcm):
        if not 0 < len(pcm) <= 1 << 30 or len(pcm) % PAIR.size:
            raise ValueError('Expected 1 to 134217728 stereo s32le pairs')
        self.pcm = pcm
        self.frames = len(pcm) // PAIR.size
        self.position = self.fetch = 0
        self.queue = deque()
        self.running = self.underrun = False

    @property
    def status(self):
        # Model starts after successful calibration and AXI readback.
        return 0x80000000 | (self.underrun << 29) | (self.running << 28) | self.position

    def refill(self, count=64):
        for _ in range(min(count, 64 - len(self.queue))):
            left, right = PAIR.unpack_from(self.pcm, self.fetch * PAIR.size)
            self.queue.append((left >> 8, right >> 8))
            self.fetch = (self.fetch + 1) % self.frames
        if len(self.queue) >= 32:
            self.running = True

    def tick(self):
        if not self.running:
            return SILENCE
        if not self.queue:
            self.running = False
            self.underrun = True
            return SILENCE
        self.position = (self.position + 1) % self.frames
        return self.queue.popleft()


class Receiver:
    def __init__(self, *, enable_fec=True):
        self.gaps = self.overflow = self.rejected = 0
        self.corrected_bits = self.parity_error_frames = 0
        self.enable_fec = enable_fec
        self.reset()

    def reset(self):
        self.blocks = deque()
        self.pending = deque()
        self.streaming = False

    def receive(self, block, *, accepted=True):
        if not accepted:
            self.rejected += 1
        elif len(block) != BLOCK_SAMPLES:
            raise ValueError('Expected six stereo pairs')
        elif len(self.blocks) == 2:
            self.overflow += 1
        else:
            self.blocks.append(tuple(block))

    def receive_frame(self, frame, *, phy_error=False):
        if phy_error:
            self.rejected += 1
            return
        try:
            decoded = decode_frame(frame, enable_fec=self.enable_fec)
        except ValueError:
            self.rejected += 1
            return
        self.corrected_bits += decoded.corrected_bits
        self.parity_error_frames += bool(decoded.parity_error_rows)
        self.receive(tuple(pair[:2] for pair in decoded.samples))

    def tick(self):
        if not self.pending:
            if not self.blocks:
                if self.streaming:
                    self.gaps += 1
                self.streaming = False
                return SILENCE
            self.pending.extend(self.blocks.popleft())
            self.streaming = True
        left, right = self.pending.popleft()
        return left >> 4, right >> 4


def render(source, output, samples=None, drop=None, reject=None, *, wire=False,
           enable_fec=True, flip_payload_bit=None):
    """Render after link startup, with ideal arrival times and DDR service."""
    if source.resolve() == output.resolve() or output.suffix.lower() != '.wav':
        raise ValueError('Choose a separate .wav output')
    if flip_payload_bit is not None:
        block_number, bit = flip_payload_bit
        if not wire or block_number < 0 or not 0 <= bit < PAYLOAD_BITS:
            raise ValueError('Payload bit injection requires wire mode and a valid block and bit')
    with source.open('rb') as stream, mmap(stream.fileno(), 0, access=ACCESS_READ) as pcm:
        player = Player(pcm)
        receiver = Receiver(enable_fec=enable_fec)
        if samples is None:
            samples = player.frames
        if not 1 <= samples <= (2**32 - 37) // 6:
            raise ValueError('Invalid WAV sample count')
        output.parent.mkdir(parents=True, exist_ok=True)
        with NamedTemporaryFile(dir=output.parent, delete=False) as tmp:
            temp_path = Path(tmp.name)
        try:
            with wave.open(str(temp_path), 'wb') as wav:
                wav.setparams((2, 3, 48000, samples, 'NONE', 'not compressed'))
                buf = bytearray()
                for start in range(0, samples, BLOCK_SAMPLES):
                    player.refill()
                    block = [player.tick() for _ in range(BLOCK_SAMPLES)]
                    number = start // BLOCK_SAMPLES
                    if number == drop:
                        pass
                    elif wire:
                        frame = encode_frame(tuple(pair + (0,) * (AUDIO_CHANNELS - 2) for pair in block))
                        if number == reject:
                            frame = frame[:-1] + bytes((frame[-1] ^ 1,))
                        if flip_payload_bit is not None and number == flip_payload_bit[0]:
                            octet, bit = divmod(flip_payload_bit[1], 8)
                            offset = PAYLOAD_OFFSET + octet
                            frame = frame[:offset] + bytes((frame[offset] ^ (1 << bit),)) + frame[offset + 1:]
                        receiver.receive_frame(frame)
                    else:
                        receiver.receive(block, accepted=number != reject)
                    for _ in range(min(BLOCK_SAMPLES, samples - start)):
                        for word in receiver.tick():
                            buf.extend(word.to_bytes(3, 'little', signed=True))
                    if len(buf) >= 65536:
                        wav.writeframesraw(buf)
                        buf.clear()
                wav.writeframesraw(buf)
            temp_path.replace(output)
        finally:
            temp_path.unlink(missing_ok=True)
    return receiver


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source', type=Path)
    parser.add_argument('output', type=Path)
    parser.add_argument('--samples', type=int)
    parser.add_argument('--wire', action='store_true', help='encode and validate full wire frames')
    parser.add_argument('--no-fec', action='store_true', help='in wire mode, reject bad FCS without repair')
    faults = parser.add_mutually_exclusive_group()
    faults.add_argument('--drop-block', type=int)
    faults.add_argument('--reject-block', type=int)
    faults.add_argument('--flip-payload-bit', type=int, nargs=2, metavar=('BLOCK', 'BIT'))
    args = parser.parse_args()
    if any(n is not None and n < 0 for n in (args.drop_block, args.reject_block)):
        parser.error('Block numbers start at zero')
    if args.no_fec and not args.wire:
        parser.error('--no-fec requires --wire')
    try:
        rx = render(args.source, args.output, args.samples, args.drop_block, args.reject_block,
                    wire=args.wire, enable_fec=not args.no_fec, flip_payload_bit=args.flip_payload_bit)
    except (ValueError, OSError) as exc:
        parser.error(str(exc))
    print(f'gaps={rx.gaps} rejected={rx.rejected} overflow={rx.overflow}')
    if args.wire:
        print(f'corrected_bits={rx.corrected_bits} parity_error_frames={rx.parity_error_frames}')


if __name__ == '__main__':
    main()
