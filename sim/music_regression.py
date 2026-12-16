"""Run the stored-song player and board-core/GMII/I2S regression."""

import argparse
import subprocess
from pathlib import Path

from sw.music import prepare
from sw.system import read_wav, write_wav
from sw.vectors import hex_words, pack_stereo


def run(command: list[str], log: Path) -> None:
    with log.open('w') as handle:
        subprocess.run(command, stdout=handle, stderr=subprocess.STDOUT, check=True)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--song', type=Path, help='prepared song directory, including reference.wav and song.hex')
    args = parser.parse_args()
    root = Path(__file__).resolve().parents[1]
    if Path.cwd() != root:
        raise SystemExit('Run from the repository root with python3 -B -m sim.music_regression')
    simulation = root / 'build/sim'
    output = root / ('build/music-acceptance-test' if args.song else 'build/music-test')
    evidence = root / 'build/artifacts/validation'
    for directory in (simulation, output, evidence):
        directory.mkdir(parents=True, exist_ok=True)
    (simulation / 'song-unit.hex').write_text(
        '8000007fffff\n000001ffffff\n123456fedcba\n000000000000\n7fffff800000\n')
    (simulation / 'song-single.hex').write_text('123456fedcba\n')
    run(['iverilog', '-g2012', '-s', 'tb_song_player', '-o', str(simulation / 'song-unit.vvp'),
         'rtl/pcm_song_player.sv', 'sim/testbench/tb_song_player.sv'], output / 'unit-compile.log')
    run(['vvp', str(simulation / 'song-unit.vvp')], evidence / 'song-player.log')
    samples = [(((index * 179123 + 0x13579b) & 0xffffff) - 0x800000,
                ((index * 347819 + 0x2468ac) & 0xffffff) - 0x800000) for index in range(480)]
    if args.song:
        _, samples = read_wav(args.song / 'reference.wav')
        if not samples:
            raise RuntimeError('song reference is empty')
        memory = hex_words(map(pack_stereo, samples), 48)
        if (args.song / 'song.hex').read_bytes() != memory:
            raise RuntimeError('song memory differs from reference WAV')
        (output / 'song.hex').write_bytes(memory)
        check_samples = min(len(samples), 4096)
        run(['iverilog', '-g2012', '-s', 'tb_song_content',
             f'-Ptb_song_content.SAMPLES={len(samples)}',
             f'-Ptb_song_content.MEM_FILE="{output / "song.hex"}"',
             '-o', str(simulation / 'song-content.vvp'),
             'rtl/pcm_song_player.sv', 'sim/testbench/tb_song_content.sv'], output / 'content-compile.log')
        run(['vvp', str(simulation / 'song-content.vvp')], evidence / 'acceptance-song-content.log')
        prefix = 'acceptance-'
    else:
        write_wav(output / 'stimulus.wav', 3, samples)
        prepare(output / 'stimulus.wav', output, seconds=0.01, fade_ms=0)
        check_samples = 2 * len(samples) + 7
        prefix = ''
    modules = ['aes50_sync', 'aes50_i2s', 'aes50_frame', 'rmii_tx', 'rmii_rx',
               'aes50_cdc', 'aes50_endpoint', 'pcm_test_tone', 'pcm_song_player',
               'lan8720_mdio', 'aes50_bench_core', 'rmii_gmii_bridge']
    run(['verilator', '--binary', '--timing', '-j', '2', '-Wno-fatal',
         '--top-module', 'tb_music_link', '--Mdir', str(simulation / f'{prefix}music-link'),
         f'-GSAMPLES={len(samples)}', f'-GCHECK_SAMPLES={check_samples}',
         f'-GRECOVERY_SAMPLES={check_samples if args.song else len(samples)+7}',
         f'-GMEM_FILE="{output / "song.hex"}"',
         f'-GCAPTURE_FILE="{output / "received.hex"}"',
         *[f'rtl/{module}.sv' for module in modules], 'sim/testbench/tb_music_link.sv'],
        output / 'compile.log')
    run([str(simulation / f'{prefix}music-link/Vtb_music_link')], evidence / f'{prefix}music-link.log')
    received = []
    for word in (output / 'received.hex').read_text().split():
        value = int(word, 16)
        pair = [(value >> shift) & 0xffffff for shift in (24, 0)]
        received.append(tuple(word - (1 << 24) if word & (1 << 23) else word for word in pair))
    expected = [samples[index % len(samples)] for index in range(check_samples)]
    if received != expected:
        raise RuntimeError('captured I2S PCM differs from the independent input WAV')
    write_wav(output / 'received.wav', 3, received)
    if read_wav(output / 'received.wav') != (3, expected):
        raise RuntimeError('reconstructed WAV differs from input samples')
    result = f'PASS {len(received)} stereo PCM pairs, zero differing bits, I2S capture to WAV\n'
    (evidence / f'{prefix}music-pcm-comparison.log').write_text(result)
    if args.song:
        print((evidence / 'acceptance-song-content.log').read_text(), end='')
    print((evidence / 'song-player.log').read_text(), end='')
    print((evidence / f'{prefix}music-link.log').read_text(), end='')
    print(result, end='')


if __name__ == '__main__':
    main()
