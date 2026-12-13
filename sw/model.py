from dataclasses import dataclass
from enum import StrEnum
from heapq import heappop, heappush
from typing import Literal

from .clock import ASSM_SAMPLE_PERIOD, AUDIO_TICKS_PER_SAMPLE, SAMPLE_RATE, ClockLink
from .interfaces import Stereo, check_pcm, rmii_dibits, rmii_frame_bytes
from .wire import AUDIO_CHANNELS, ASSM_FRAME_PERIOD, BLOCK_SAMPLES, WIRE_BYTES, decode_frame, encode_frame

# One unit is 1/3 ns, preserving both nominal clock periods exactly.
SAMPLE_PERIOD = 3_000_000_000 // SAMPLE_RATE
RMII_PERIOD = 60
BLOCK_PERIOD = BLOCK_SAMPLES * SAMPLE_PERIOD
LATENCY_SAMPLES = 2 * BLOCK_SAMPLES
WIRE_PERIOD = WIRE_BYTES * 4 * RMII_PERIOD
CDC_CYCLES = 2
SILENCE = (0, 0)
RX_CAPACITY = 2
PPM = 1_000_000


class Fault(StrEnum):
    DROP = 'drop'
    REJECT = 'reject'


@dataclass(frozen=True, slots=True)
class TransmittedBlock:
    number: int
    launch_time: int
    arrival_time: int | None
    assm: bool
    rx_preamble_time: int | None


@dataclass(frozen=True, slots=True)
class ReceivedSample:
    epoch_tick: int
    time: int
    pcm: Stereo
    block: int | None
    fault: Fault | None


@dataclass(frozen=True, slots=True)
class SampleTrace:
    tick: int
    epoch_tick: int | None
    state: Literal['unlocked', 'priming', 'run']
    pcm_in: Stereo
    pcm_out: Stereo
    tx_block: int | None
    rx_block: int | None
    rx_fault: Fault | None
    missing_blocks: int
    rejected_blocks: int
    sync_losses: int
    arrival_time: int | None
    rx_time: int | None
    late_blocks: int
    overflow_blocks: int
    parity_error_frames: int


class AudioPath:
    """One direction. Tx and Rx have independent ASSM-derived sample origins."""

    def __init__(self, *, rx_link_delay: int = 0, rx_period_ppm: int = 0) -> None:
        if type(rx_link_delay) is not int or rx_link_delay < 0:
            raise ValueError('RX link delay must be a nonnegative integer')
        if type(rx_period_ppm) is not int or rx_period_ppm <= -PPM:
            raise ValueError('RX period offset must be an integer greater than -1000000 ppm')
        self._tick = -1
        self._locked = False
        self._tx_origin = self._rx_assm = 0
        self._rx_link_delay = rx_link_delay
        self._rx_period_numerator = SAMPLE_PERIOD * (PPM + rx_period_ppm)
        self._tx_index = self._rx_index = 0
        self._collect: list[Stereo] = []
        self._events: list[tuple[int, int, bytes]] = []
        self._ready: dict[int, tuple[Stereo, ...] | None] = {}
        self._play: tuple[Stereo, ...] | None = None
        self._next_rx_block = 0
        self.missing_blocks = self.rejected_blocks = self.sync_losses = 0
        self.late_blocks = self.overflow_blocks = 0
        self.parity_error_frames = 0

    def synchronize(self, tx_assm: int, rx_assm: int) -> None:
        """Supply the qualified block-0 ASSM reference for each endpoint."""
        if self._locked:
            raise ValueError('clear synchronization before establishing a new epoch')
        self._tx_origin = tx_assm - BLOCK_PERIOD
        self._rx_assm = rx_assm
        self._tx_index = self._rx_index = self._next_rx_block = 0
        self._locked = True

    def lose_sync(self) -> None:
        if self._locked:
            self.sync_losses += 1
            self._locked = False
            self._collect.clear()
            self._events.clear()
            self._ready.clear()
            self._play = None

    def tx_sample(self, pcm: Stereo, *, fault: Fault | None = None,
                  extra_delay: int = 0) -> TransmittedBlock | None:
        check_pcm(pcm)
        last = self._tx_index % BLOCK_SAMPLES == BLOCK_SAMPLES - 1
        if (extra_delay < 0 or (fault is not None and not isinstance(fault, Fault)) or
                ((fault is not None or extra_delay) and not last)):
            raise ValueError('fault or delay requires a synchronized TX block boundary')
        if not self._locked:
            raise ValueError('TX requires synchronization')
        self._collect.append(pcm)
        index = self._tx_index
        self._tx_index += 1
        if not last:
            return None

        block = index // BLOCK_SAMPLES
        assm = block % ASSM_FRAME_PERIOD == 0
        closed = self._tx_origin + (index + 1) * SAMPLE_PERIOD
        launch = ((closed + RMII_PERIOD - 1) // RMII_PERIOD + CDC_CYCLES) * RMII_PERIOD
        arrival = rx_preamble = None
        if fault != Fault.DROP:
            frame = encode_frame(tuple(sample + (0,) * (AUDIO_CHANNELS - 2)
                                       for sample in self._collect), assm=assm)
            if fault == Fault.REJECT:
                frame = frame[:-1] + bytes((frame[-1] ^ 1,))
            rx_preamble = launch + self._rx_link_delay
            symbols = rmii_dibits(frame)
            arrival = rx_preamble + (len(symbols) + CDC_CYCLES) * RMII_PERIOD + extra_delay
            self.receive_frame(rmii_frame_bytes(symbols), rx_preamble_time=rx_preamble,
                               arrival_time=arrival)
        self._collect.clear()
        return TransmittedBlock(block, launch, arrival, assm, rx_preamble)

    def receive_frame(self, frame: bytes, *, rx_preamble_time: int, arrival_time: int) -> None:
        """Schedule frame bytes with an RX observation and CDC availability time."""
        if not self._locked or arrival_time < rx_preamble_time:
            raise ValueError('frame input requires synchronization and ordered RX timestamps')
        heappush(self._events, (arrival_time, rx_preamble_time, frame))

    def _rx_sample_time(self, index: int) -> int:
        return self._rx_assm + (index - BLOCK_SAMPLES) * self._rx_period_numerator // PPM

    def _receive_until(self, time: int) -> None:
        while self._events and self._events[0][0] <= time:
            arrival, rx_preamble, frame = heappop(self._events)
            period = BLOCK_SAMPLES * self._rx_period_numerator
            block = ((rx_preamble - self._rx_assm) * PPM + period // 2) // period
            if block < 0:
                continue
            deadline = self._rx_sample_time(LATENCY_SAMPLES + BLOCK_SAMPLES * block)
            if arrival > deadline or block < self._next_rx_block:
                self.late_blocks += 1
                continue
            if len(self._ready) == RX_CAPACITY:
                self.overflow_blocks += 1
                continue
            try:
                decoded = decode_frame(frame)
                if decoded.assm != (block % ASSM_FRAME_PERIOD == 0):
                    raise ValueError('ASSM marker does not match the receive slot')
                self.parity_error_frames += int(decoded.parity_error_rows != 0)
                self._ready[block] = tuple((sample[0], sample[1]) for sample in decoded.samples)
            except ValueError:
                self._ready[block] = None

    def rx_sample(self) -> ReceivedSample:
        if not self._locked:
            raise ValueError('RX requires synchronization')
        index = self._rx_index
        self._rx_index += 1
        time = self._rx_sample_time(index)
        self._receive_until(time)
        if index < LATENCY_SAMPLES:
            return ReceivedSample(index, time, SILENCE, None, None)
        block, offset = divmod(index - LATENCY_SAMPLES, BLOCK_SAMPLES)
        fault = None
        if offset == 0:
            if block not in self._ready:
                fault = Fault.DROP
                self.missing_blocks += 1
            self._play = self._ready.pop(block, None)
            if self._play is None and fault is None:
                fault = Fault.REJECT
                self.rejected_blocks += 1
            self._next_rx_block = block + 1
        pcm = self._play[offset] if self._play is not None else SILENCE
        return ReceivedSample(index, time, pcm, block if offset == 0 else None, fault)

    def step(self, pcm: Stereo, *, sync_ok: bool = True, fault: Fault | None = None,
             extra_delay: int = 0) -> SampleTrace:
        """Drive both nominal sample clocks together for the original CSV interface."""
        check_pcm(pcm)
        tx_index = self._tx_index if self._locked else 0
        if (extra_delay < 0 or (fault is not None and not isinstance(fault, Fault)) or
                ((fault is not None or extra_delay) and
                 (not sync_ok or tx_index % BLOCK_SAMPLES != BLOCK_SAMPLES - 1))):
            raise ValueError('fault or delay requires a synchronized TX block boundary')
        self._tick += 1
        if not sync_ok:
            self.lose_sync()
            return SampleTrace(self._tick, None, 'unlocked', pcm, SILENCE, None, None,
                               None, self.missing_blocks, self.rejected_blocks, self.sync_losses,
                               None, None, self.late_blocks, self.overflow_blocks,
                               self.parity_error_frames)
        if not self._locked:
            assm = self._tick * SAMPLE_PERIOD + BLOCK_PERIOD
            self.synchronize(assm, assm)
        rx = self.rx_sample()
        tx = self.tx_sample(pcm, fault=fault, extra_delay=extra_delay)
        return SampleTrace(self._tick, rx.epoch_tick,
                           'run' if rx.epoch_tick >= LATENCY_SAMPLES else 'priming', pcm, rx.pcm,
                           tx.number if tx else None, rx.block, rx.fault, self.missing_blocks,
                           self.rejected_blocks, self.sync_losses, tx.arrival_time if tx else None,
                           rx.time, self.late_blocks, self.overflow_blocks, self.parity_error_frames)


class DuplexLink:
    """Two directional models driven by the same qualified link state."""

    def __init__(self, *, master_timed: bool = False, lock_ticks: int = 0,
                 sync_delay_ticks: int = 0, data_delay: int = 0) -> None:
        self._forward = AudioPath(rx_link_delay=data_delay)
        self._reverse = AudioPath(rx_link_delay=data_delay)
        self._clock = ClockLink(lock_ticks=lock_ticks, delay_ticks=sync_delay_ticks) if master_timed else None
        self._sample_index = 0
        self._start_sample: int | None = None

    def step(self, forward: Stereo, reverse: Stereo, *, sync_ok: bool = True,
             forward_fault: Fault | None = None, reverse_fault: Fault | None = None,
             forward_delay: int = 0, reverse_delay: int = 0
             ) -> tuple[SampleTrace, SampleTrace]:
        check_pcm(forward)
        check_pcm(reverse)
        if self._clock is not None:
            index = self._sample_index
            self._sample_index += 1
            self._clock.advance(index * AUDIO_TICKS_PER_SAMPLE, connected=sync_ok)
            observed = self._clock.receiver.anchor
            if not sync_ok or observed is None:
                self._start_sample = None
                sync_ok = False
            else:
                if self._start_sample is None:
                    # Convert to scheduler time only; the slave uses its local edge.
                    anchor = (observed - self._clock.delay_ticks) // AUDIO_TICKS_PER_SAMPLE
                    while anchor < index + BLOCK_SAMPLES:
                        anchor += ASSM_SAMPLE_PERIOD
                    self._start_sample = anchor - BLOCK_SAMPLES
                if index == self._start_sample:
                    anchor_time = (index + BLOCK_SAMPLES) * SAMPLE_PERIOD
                    sync_delay = self._clock.delay_ticks * SAMPLE_PERIOD // AUDIO_TICKS_PER_SAMPLE
                    self._forward.synchronize(anchor_time, anchor_time + sync_delay)
                    self._reverse.synchronize(anchor_time + sync_delay, anchor_time)
                sync_ok = index >= self._start_sample
        return (self._forward.step(forward, sync_ok=sync_ok, fault=forward_fault, extra_delay=forward_delay),
                self._reverse.step(reverse, sync_ok=sync_ok, fault=reverse_fault, extra_delay=reverse_delay))
