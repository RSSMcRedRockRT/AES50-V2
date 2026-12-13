import argparse
import csv
import wave
from collections.abc import Sequence
from pathlib import Path

from .clock import ASSM_SAMPLE_PERIOD, SAMPLE_RATE
from .interfaces import Stereo
from .model import DuplexLink, Fault, LATENCY_SAMPLES, SILENCE
from .wire import BLOCK_SAMPLES


def read_wav(path: Path) -> tuple[int, list[Stereo]]:
    with wave.open(str(path), 'rb') as reader:
        width = reader.getsampwidth()
        if reader.getframerate() != SAMPLE_RATE or reader.getnchannels() != 2 or width not in (2, 3):
            raise ValueError('expected a 48 kHz stereo PCM WAV file with 16 or 24 bits per sample')
        raw = reader.readframes(reader.getnframes())
        if len(raw) != reader.getnframes() * 2 * width:
            raise ValueError('truncated WAV payload')
    shift = 8 * (3 - width)
    return width, [(int.from_bytes(raw[i:i + width], 'little', signed=True) << shift,
                    int.from_bytes(raw[i + width:i + 2 * width], 'little', signed=True) << shift)
                   for i in range(0, len(raw), 2 * width)]


def write_wav(path: Path, width: int, samples: Sequence[Stereo]) -> None:
    with wave.open(str(path), 'wb') as writer:
        writer.setparams((2, width, SAMPLE_RATE, 0, 'NONE', 'not compressed'))
        shift = 8 * (3 - width)
        writer.writeframes(b''.join((word >> shift).to_bytes(width, 'little', signed=True)
                                    for pair in samples for word in pair))


def simulate_wav(forward: Sequence[Stereo], reverse: Sequence[Stereo] = (), *,
                 data_delay: int = 0, sync_delay_ticks: int = 0,
                 trace: Path | None = None, bad_fcs_block: int | None = None,
                 late_reverse: tuple[int, int] | None = None,
                 disconnect: tuple[int, int] | None = None) -> tuple[list[Stereo], list[Stereo]]:
    """Feed both boards after qualification and preserve 12 leading PCM samples."""
    link = DuplexLink(master_timed=True, data_delay=data_delay, sync_delay_ticks=sync_delay_ticks)
    source_index = None
    tick = 0
    output_a, output_b = [], []
    trace_file = trace.open('w', newline='', encoding='ascii') if trace else None
    try:
        writer = csv.writer(trace_file) if trace_file else None
        if writer:
            writer.writerow(('tick', 'state', 'a_in_l', 'a_in_r', 'b_in_l', 'b_in_r',
                             'a_out_l', 'a_out_r', 'b_out_l', 'b_out_r', 'a_rx_fault', 'b_rx_fault'))
        # Silence through startup, then feed the first source pair on the following edge.
        while source_index is None or source_index < max(len(forward), len(reverse)) + LATENCY_SAMPLES:
            a_in = forward[source_index] if source_index is not None and source_index < len(forward) else SILENCE
            b_in = reverse[source_index] if source_index is not None and source_index < len(reverse) else SILENCE
            connected = True
            corrupt = False
            extra_delay = 0
            if source_index is not None:
                connected = disconnect is None or not disconnect[0] <= source_index < disconnect[1]
                block, offset = divmod(source_index + 1, BLOCK_SAMPLES)
                if connected and offset == BLOCK_SAMPLES - 1 and (disconnect is None or source_index < disconnect[0]):
                    corrupt = block == bad_fcs_block
                    if late_reverse is not None and block == late_reverse[0]:
                        extra_delay = late_reverse[1]
            a_to_b, b_to_a = link.step(a_in, b_in, sync_ok=connected,
                                       forward_fault=Fault.REJECT if corrupt else None,
                                       reverse_delay=extra_delay)
            if writer:
                writer.writerow((tick, a_to_b.state, *a_in, *b_in, *b_to_a.pcm_out, *a_to_b.pcm_out,
                                 b_to_a.rx_fault, a_to_b.rx_fault))
            tick += 1
            if source_index is None:
                if a_to_b.state != 'unlocked':
                    source_index = 0
                elif tick > 3 * ASSM_SAMPLE_PERIOD:
                    raise RuntimeError('audio link did not start within three ASSM intervals')
                continue
            output_a.append(b_to_a.pcm_out)
            output_b.append(a_to_b.pcm_out)
            source_index += 1
    finally:
        if trace_file:
            trace_file.close()
    return output_a[:len(reverse) + LATENCY_SAMPLES], output_b[:len(forward) + LATENCY_SAMPLES]


def main() -> None:
    parser = argparse.ArgumentParser(description='Send 48 kHz PCM between two simulated AES50 boards.')
    parser.add_argument('input', type=Path)
    parser.add_argument('output', type=Path)
    parser.add_argument('--reverse-input', type=Path)
    parser.add_argument('--reverse-output', type=Path)
    parser.add_argument('--csv', type=Path)
    parser.add_argument('--data-delay', type=int, default=0, help='propagation delay in 1/3 ns units')
    parser.add_argument('--sync-delay-ticks', type=int, default=0, help='propagation delay in 49.152 MHz ticks')
    parser.add_argument('--bad-fcs-block', type=int, help='corrupt this forward block in the initial session (zero-based)')
    parser.add_argument('--late-reverse', type=int, nargs=2, metavar=('BLOCK', 'DELAY'),
                        help='delay an initial-session reverse block by DELAY in 1/3 ns units')
    parser.add_argument('--disconnect', type=int, nargs=2, metavar=('START', 'STOP'),
                        help='disconnect from WAV sample START up to, but excluding, STOP')
    args = parser.parse_args()
    if bool(args.reverse_input) != bool(args.reverse_output):
        parser.error('provide both reverse paths or neither')
    if args.bad_fcs_block is not None and args.bad_fcs_block < 0:
        parser.error('bad FCS block must be nonnegative')
    if args.late_reverse and min(args.late_reverse) < 0:
        parser.error('late block and delay must be nonnegative')
    if args.disconnect and not 0 <= args.disconnect[0] < args.disconnect[1]:
        parser.error('expected 0 <= disconnect START < STOP')
    try:
        width, forward = read_wav(args.input)
        reverse_width, reverse = read_wav(args.reverse_input) if args.reverse_input else (width, [])
        output_a, output_b = simulate_wav(forward, reverse, data_delay=args.data_delay,
                                          sync_delay_ticks=args.sync_delay_ticks, trace=args.csv,
                                          bad_fcs_block=args.bad_fcs_block,
                                          late_reverse=tuple(args.late_reverse) if args.late_reverse else None,
                                          disconnect=tuple(args.disconnect) if args.disconnect else None)
        write_wav(args.output, width, output_b)
        if args.reverse_output:
            write_wav(args.reverse_output, reverse_width, output_a)
    except (wave.Error, OSError, ValueError, RuntimeError) as error:
        parser.exit(2, f'{error}{chr(10)}')


if __name__ == '__main__':
    main()
