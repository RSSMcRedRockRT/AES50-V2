from dataclasses import dataclass

SAMPLE_RATE = 48_000
AUDIO_TICKS_PER_SAMPLE = 1024
AUDIO_CLOCK_HZ = SAMPLE_RATE * AUDIO_TICKS_PER_SAMPLE
SYNC_PERIOD_TICKS = 16
SYNC_PERIODS_PER_SAMPLE = AUDIO_TICKS_PER_SAMPLE // SYNC_PERIOD_TICKS
ASSM_SAMPLE_PERIOD = 2048
ASSM_SYNC_PERIODS = ASSM_SAMPLE_PERIOD * SYNC_PERIODS_PER_SAMPLE
WATCHDOG_TICKS = (AUDIO_CLOCK_HZ + 1_999_999) // 2_000_000


@dataclass(frozen=True, slots=True)
class SyncPulse:
    rise_tick: int
    fall_tick: int


def master_sync_pulse(index: int) -> SyncPulse:
    """Return a pulse's edges in 49.152 MHz ticks since master audio reset."""
    if index < 0:
        raise ValueError('sync pulse index must be nonnegative')
    rise = index * SYNC_PERIOD_TICKS
    phase = index % ASSM_SYNC_PERIODS
    high = 8
    if index >= ASSM_SYNC_PERIODS:
        if phase == 0:
            high = 6
        elif phase == 1:
            high = 10
    return SyncPulse(rise, rise + high)


def first_master_assm(minimum_sample: int) -> int:
    """Return the next short-pulse anchor at or after an audio sample index."""
    if minimum_sample < 0:
        raise ValueError('sample index must be nonnegative')
    interval = (minimum_sample + ASSM_SAMPLE_PERIOD - 1) // ASSM_SAMPLE_PERIOD
    return max(1, interval) * ASSM_SAMPLE_PERIOD


class SyncReceiver:
    """Ideal recovered phase, qualified by observed input edges."""

    def __init__(self, lock_ticks: int = 0) -> None:
        if lock_ticks < 0:
            raise ValueError('lock delay must be nonnegative')
        self.lock_ticks = lock_ticks
        self.locked = False
        self.anchor: int | None = None
        self._first_edge: int | None = None
        self._last_edge: int | None = None
        self._rise: int | None = None

    def advance(self, tick: int) -> None:
        if self._last_edge is not None and tick - self._last_edge >= WATCHDOG_TICKS:
            self.locked = False
            self.anchor = self._first_edge = self._last_edge = self._rise = None

    def edge(self, tick: int, high: bool) -> None:
        self.advance(tick)
        self._last_edge = tick
        if self._first_edge is None:
            self._first_edge = tick
        self.locked = tick - self._first_edge >= self.lock_ticks
        if high:
            self._rise = tick
        elif self._rise is not None:
            # One tick is consumed by edge recognition in the reference detector.
            if self.locked and tick - self._rise - 1 > 8:
                self.anchor = self._rise - SYNC_PERIOD_TICKS
            self._rise = None


class ClockLink:
    """Deliver master sync edges to the receiver in model audio ticks."""

    def __init__(self, *, lock_ticks: int = 0, delay_ticks: int = 0) -> None:
        if delay_ticks < 0:
            raise ValueError('sync propagation delay must be nonnegative')
        self.receiver = SyncReceiver(lock_ticks)
        self.delay_ticks = delay_ticks
        self._pulse = 0
        self._rising = True
        self._tick = -1

    def advance(self, tick: int, *, connected: bool = True) -> None:
        if tick < self._tick:
            raise ValueError('clock observations must be chronological')
        while True:
            pulse = master_sync_pulse(self._pulse)
            edge = (pulse.rise_tick if self._rising else pulse.fall_tick) + self.delay_ticks
            if edge > tick:
                break
            if connected:
                self.receiver.edge(edge, self._rising)
            if not self._rising:
                self._pulse += 1
            self._rising = not self._rising
        self.receiver.advance(tick)
        self._tick = tick
