import argparse
from collections.abc import Iterable, Sequence
from pathlib import Path

from .clock import ASSM_SYNC_PERIODS, SYNC_PERIOD_TICKS, WATCHDOG_TICKS, SyncReceiver, master_sync_pulse
from .interfaces import PCM_MASK, RMII_GAP_CYCLES, Stereo, i2s_encode, mac_wire_bytes, rmii_dibits
from .model import AudioPath, BLOCK_PERIOD, CDC_CYCLES, Fault, LATENCY_SAMPLES, RMII_PERIOD, SILENCE
from .top_vectors import top_vectors
from .wire import AUDIO_CHANNELS, BLOCK_SAMPLES, decode_frame, encode_frame

DEFAULT_OUTPUT = Path(__file__).resolve().parents[1] / 'sim/vectors'


def hex_words(values: Iterable[int], bits: int) -> bytes:
    words = [f'{value:0{(bits + 3) // 4}x}' for value in values]
    return ''.join(' '.join(words[i:i + 16]) + chr(10)
                   for i in range(0, len(words), 16)).encode('ascii')


def pack_stereo(pcm: Stereo) -> int:
    left, right = pcm
    return ((left & PCM_MASK) << 24) | (right & PCM_MASK)


def pack_block(pcm: Sequence[Stereo], assm: bool) -> int:
    word = int(assm)
    for pair in pcm:
        word = (word << 48) | pack_stereo(pair)
    return word


def i2s_words(samples: Iterable[Stereo]) -> Iterable[int]:
    return ((ws << 1) | sd for sample in samples for ws, sd in i2s_encode(sample))


def sync_words() -> tuple[list[int], list[int]]:
    waveform = []
    for index in range(ASSM_SYNC_PERIODS - 1, ASSM_SYNC_PERIODS + 3):
        pulse = master_sync_pulse(index)
        high = pulse.fall_tick - pulse.rise_tick
        waveform.extend([1] * high + [0] * (SYNC_PERIOD_TICKS - high))

    return waveform, sync_status(waveform + [0] * WATCHDOG_TICKS)


def sync_status(waveform: list[int]) -> list[int]:
    receiver = SyncReceiver()
    state = []
    previous = 0
    for tick, level in enumerate(waveform):
        anchor = receiver.anchor
        if level != previous:
            receiver.edge(tick, bool(level))
        else:
            receiver.advance(tick)
        detected = receiver.anchor is not None and receiver.anchor != anchor
        state.append((int(receiver.locked) << 1) | int(detected))
        previous = level
    return state


def sync_jitter_words(waveform: list[int]) -> Iterable[int]:
    for delta in (-1, 0, 1):
        pulses = []
        for width in (8, 6, 10, 8):
            high = width + delta
            pulses.extend([1] * high + [0] * (SYNC_PERIOD_TICKS - high))
        # Clip the ordinary pulses between two ASSM windows for the receiver test.
        signal = pulses + waveform
        yield from ((level << 2) | status
                    for level, status in zip(signal, sync_status(signal), strict=True))


def frame_fault_words(frame: bytes) -> tuple[list[int], list[int]]:
    body = frame[8:-4]
    parity = bytearray(body)
    parity[22 + 4 * 15] ^= 1
    faults = (frame[:-1] + bytes([frame[-1] ^ 1]), mac_wire_bytes(parity), mac_wire_bytes(body[:-4]))
    inputs, results = [], []
    for fault in faults:
        try:
            results.append(0x20 | decode_frame(fault).parity_error_rows)
        except ValueError:
            results.append(0x10)
        inputs.extend(4 | dibit for dibit in rmii_dibits(fault))
        inputs.extend([0] * (4 * (len(frame) - len(fault)) + RMII_GAP_CYCLES))
    return inputs, results


def rmii_tail_words(wire: list[int], launch_cycles: list[int]) -> Iterable[int]:
    pins = wire.copy()
    for launch in launch_cycles:
        pins[launch - 3:launch] = [4] * 3
        for index in range(launch + 5752, launch + 5768, 2):
            pins[index] &= 3
    expected = wire.copy()
    error_tick = launch_cycles[-1] + 5764
    pins[error_tick] |= 8
    expected[error_tick] |= 8
    return ((pin << 4) | result for pin, result in zip(pins, expected, strict=True))


def vectors() -> dict[str, bytes]:
    stimulus = [(-8388608, 8388607), (1, -1), SILENCE, (8388607, -8388608),
                (12345, -54321), (-256, 512), (71, -83), (-97, 101),
                (131072, -262144), (0, 17), (-13, 0), (7654321, -1234567)]
    model = AudioPath()
    model.synchronize(BLOCK_PERIOD, BLOCK_PERIOD)
    blocks = [block for sample in stimulus if (block := model.tx_sample(sample)) is not None]
    playback = [model.rx_sample().pcm for _ in range(LATENCY_SAMPLES + len(stimulus))]
    if playback != [SILENCE] * LATENCY_SAMPLES + stimulus:
        raise RuntimeError('reference path failed fixed-latency playback')
    missing_model = AudioPath()
    missing_model.synchronize(BLOCK_PERIOD, BLOCK_PERIOD)
    for index, sample in enumerate(stimulus):
        missing_model.tx_sample(sample, fault=Fault.DROP if index == BLOCK_SAMPLES-1 else None)
    missing_playback = []
    for _ in playback:
        sample = missing_model.rx_sample()
        missing_playback.append((int(sample.fault == Fault.DROP) << 48) | pack_stereo(sample.pcm))
    tx_before_cdc, tx_after_cdc = [], []
    rx_before_cdc, rx_after_cdc, wire = [], [], []
    for block in blocks:
        start = block.number * BLOCK_SAMPLES
        samples = stimulus[start:start + BLOCK_SAMPLES]
        payload = pack_block(samples, block.assm)
        tx_before_cdc.append(((start + BLOCK_SAMPLES) << 289) | payload)
        launch_cycle = block.launch_time // RMII_PERIOD
        tx_after_cdc.append((launch_cycle << 289) | payload)
        if block.arrival_time is None:
            raise RuntimeError('reference frame failed to arrive')
        available_cycle = block.arrival_time // RMII_PERIOD
        rx_before_cdc.append(((available_cycle - CDC_CYCLES) << 289) | payload)
        rx_after_cdc.append((available_cycle << 289) | payload)
        wire.extend([0] * (launch_cycle - len(wire)))
        frame = encode_frame([sample + (0,) * (AUDIO_CHANNELS - 2) for sample in samples],
                             assm=block.assm)
        if block.number == 0:
            frame_fault_inputs, frame_fault_results = frame_fault_words(frame)
        wire.extend(4 | dibit for dibit in rmii_dibits(frame))
    wire.extend([0] * RMII_GAP_CYCLES)
    sync, sync_receive = sync_words()
    return {
        'i2s_input.hex': hex_words(i2s_words(stimulus), 2),
        'i2s_output.hex': hex_words(i2s_words(playback), 2),
        'tx_pcm.hex': hex_words(map(pack_stereo, stimulus), 48),
        'tx_cdc_before.hex': hex_words(tx_before_cdc, 321),
        'tx_cdc_after.hex': hex_words(tx_after_cdc, 321),
        'rmii_tx.hex': hex_words(wire, 3),
        'rmii_rx.hex': hex_words(wire, 4),
        'rmii_tail.hex': hex_words(rmii_tail_words(wire, [event >> 289 for event in tx_after_cdc]), 8),
        'frame_fault_input.hex': hex_words(frame_fault_inputs, 4),
        'frame_fault_result.hex': hex_words(frame_fault_results, 6),
        'sync.hex': hex_words(sync, 1),
        'sync_receive.hex': hex_words(sync_receive, 2),
        'sync_jitter.hex': hex_words(sync_jitter_words(sync), 3),
        'rx_cdc_before.hex': hex_words(rx_before_cdc, 321),
        'rx_cdc_after.hex': hex_words(rx_after_cdc, 321),
        'rx_playback.hex': hex_words(map(pack_stereo, playback), 48),
        'rx_playback_missing.hex': hex_words(missing_playback, 49),
    }


def main() -> None:
    parser = argparse.ArgumentParser(description='Write deterministic readmemh reference vectors.')
    parser.add_argument('--output', type=Path, default=DEFAULT_OUTPUT)
    parser.add_argument('--check', action='store_true', help='compare instead of writing')
    args = parser.parse_args()
    generated = vectors() | top_vectors()
    if args.check:
        mismatches = [name for name, content in generated.items()
                      if not (args.output / name).is_file() or
                      (args.output / name).read_bytes() != content]
        if mismatches:
            parser.exit(1, 'vector mismatch: ' + ', '.join(mismatches) + chr(10))
    else:
        args.output.mkdir(parents=True, exist_ok=True)
        for name, content in generated.items():
            (args.output / name).write_bytes(content)
    operation = 'verified' if args.check else 'generated'
    print(f'{len(generated)} reference vectors {operation}')


if __name__ == '__main__':
    main()
