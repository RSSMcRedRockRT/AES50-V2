import argparse
import os
import subprocess
from pathlib import Path
from shutil import which
from tempfile import TemporaryDirectory

from .clock import ASSM_SYNC_PERIODS, SYNC_PERIOD_TICKS, master_sync_pulse
from .wire import AUDIO_CHANNELS, BLOCK_SAMPLES, WIRE_BYTES, encode_frame

COMMIT = '69e6cedfb2ee42e9acc48cd9a88fe3fa1bad5303'
UPSTREAM_TESTS = ('tb_layout_frames', 'tb_rx_recovery', 'tb_tdm_badfcs')
ROOT = Path(__file__).resolve().parents[1]


def run(command: list[str], cwd: Path, *, env: dict[str, str] | None = None) -> str:
    return subprocess.run(command, cwd=cwd, env=env, check=True, text=True,
                          stdout=subprocess.PIPE).stdout


def pcm_pattern() -> tuple[tuple[int, ...], ...]:
    words = [((index * 40503 + 12345 + 2**23) % 2**24) - 2**23
             for index in range(AUDIO_CHANNELS * BLOCK_SAMPLES)]
    return tuple(tuple(words[offset:offset + AUDIO_CHANNELS])
                 for offset in range(0, len(words), AUDIO_CHANNELS))


def compare_frames(path: Path) -> None:
    frames = [bytes.fromhex(line) for line in path.read_text(encoding='ascii').splitlines()]
    if len(frames) != 2 or any(len(frame) != WIRE_BYTES for frame in frames):
        raise RuntimeError('expected two complete 1442-byte frames')
    for frame, assm in zip(frames, (True, False), strict=True):
        expected = encode_frame(pcm_pattern(), assm=assm)
        for index, (actual, reference) in enumerate(zip(frame, expected, strict=True)):
            if actual != reference:
                raise RuntimeError(f'ASSM={assm}, byte {index}: v2={actual:02x}, Python={reference:02x}')
        print(f'PASS ASSM={assm}, {len(frame)} wire bytes')


def compare_clock(path: Path) -> None:
    measured = ''.join(path.read_text(encoding='ascii').splitlines())
    interval = ASSM_SYNC_PERIODS * SYNC_PERIOD_TICKS
    # Default v2 initialization advances the first short pulse by one sync period.
    start = interval - SYNC_PERIOD_TICKS
    if len(measured) < start + interval + 2 * SYNC_PERIOD_TICKS:
        raise RuntimeError('v2 clock capture truncated')
    regular = '1' * 8 + '0' * 8
    if measured[:start] != regular * (start // SYNC_PERIOD_TICKS):
        raise RuntimeError('unexpected v2 waveform before first ASSM')
    for index in range(ASSM_SYNC_PERIODS + 2):
        pulse = master_sync_pulse(ASSM_SYNC_PERIODS + index)
        high = pulse.fall_tick - pulse.rise_tick
        offset = start + index * SYNC_PERIOD_TICKS
        expected = '1' * high + '0' * (SYNC_PERIOD_TICKS - high)
        if measured[offset:offset + SYNC_PERIOD_TICKS] != expected:
            raise RuntimeError(f'v2 waveform mismatch at sync pulse {index}')
    print(f'PASS {interval} sync ticks between ASSMs plus next short/long pair. '
          f'v2 reset-to-first-short offset: {start} ticks')


def compare(source: Path, ghdl: str) -> None:
    source = source.resolve()
    if source.is_relative_to(ROOT):
        raise ValueError('the upstream checkout must be outside this repository')
    revision = run(['git', 'rev-parse', 'HEAD'], source).strip()
    if revision != COMMIT or run(['git', 'status', '--porcelain', '--untracked-files=no'], source).strip():
        raise RuntimeError(f'expected a clean upstream checkout at {COMMIT}')
    # Keep all builds outside the checkout even when TMPDIR points into it.
    with TemporaryDirectory(prefix='aes50-v2-compare-', dir='/tmp') as temporary:
        work = Path(temporary)
        env = dict(os.environ, TMPDIR=temporary)
        logs = work / 'upstream'
        # The pinned Makefile runs GHDL inside B/<bench> and writes its logs in B.
        run(['make', f'GHDL={ghdl}', f'B={logs}',
             *(str(logs / f'{bench}.log') for bench in UPSTREAM_TESTS)], source / 'tb', env=env)
        for bench in UPSTREAM_TESTS:
            log = (logs / f'{bench}.log').read_text(encoding='utf-8')
            lines = log.splitlines()
            if any(line.startswith('FAIL') for line in lines) or not any(
                    line.startswith(f'PASS {bench}') for line in lines):
                raise RuntimeError(log)
            print(f'PASS upstream {bench}')
        sources = [str(source / 'rtl' / f'{name}.vhd') for name in
                   ('aes50_pkg', 'aes50_tx_framer', 'aes50_clk_audio')]
        options = ['--std=08', '-frelaxed']
        run([ghdl, '-a', *options, *sources, str(ROOT / 'sim/reference/tb_v2_export.vhd')], work, env=env)
        run([ghdl, '-r', *options, 'tb_v2_export', '--assert-level=error',
             '--ieee-asserts=disable', '--stop-time=100ms'], work, env=env)
        compare_frames(work / 'frames.hex')
        compare_clock(work / 'sync.bits')


def main() -> None:
    parser = argparse.ArgumentParser(description='Compare the AES50 reference model to the pinned v2 source.')
    parser.add_argument('source', type=Path, help='clean external checkout of the pinned AES50v2 revision')
    parser.add_argument('--ghdl', default='ghdl')
    args = parser.parse_args()
    executable = which(args.ghdl)
    if not executable:
        parser.error('GHDL was not found')
    try:
        compare(args.source, str(Path(executable).resolve()))
    except (OSError, ValueError, RuntimeError, subprocess.CalledProcessError) as error:
        parser.exit(1, f'{error}{chr(10)}')


if __name__ == '__main__':
    main()
