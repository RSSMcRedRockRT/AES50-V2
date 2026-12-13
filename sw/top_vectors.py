import csv
import random
import subprocess
import sys
from pathlib import Path
from tempfile import TemporaryDirectory

from .system import read_wav, write_wav

DATA_DELAY = 240
SYNC_DELAY = 3
DISCONNECT = (30, 42)
LATE_DELAY = 28_560
CASES = {'normal': 36, 'fault': 4136}


def top_vectors() -> dict[str, bytes]:
    from .vectors import hex_words, pack_stereo

    rng = random.Random(20261213)
    output = {}
    with TemporaryDirectory(prefix='aes50-top-') as temporary:
        work = Path(temporary)
        a, b, a_out, b_out, trace = (work / name for name in ('a.wav', 'b.wav', 'a-out.wav', 'b-out.wav', 'trace.csv'))
        for case, length in CASES.items():
            for path in (a, b):
                write_wav(path, 3, [(rng.randrange(-2**23, 2**23), rng.randrange(-2**23, 2**23))
                                    for _ in range(length)])
            fault_options = ['--bad-fcs-block', '0', '--late-reverse', '1', str(LATE_DELAY),
                             '--disconnect', *map(str, DISCONNECT)] if case == 'fault' else []
            subprocess.run([sys.executable, '-B', '-m', 'sw.system', str(a), str(b_out),
                            '--reverse-input', str(b), '--reverse-output', str(a_out),
                            '--csv', str(trace), '--data-delay', str(DATA_DELAY),
                            '--sync-delay-ticks', str(SYNC_DELAY), *fault_options], check=True)
            with trace.open(newline='', encoding='ascii') as stream:
                rows = list(csv.DictReader(stream))
            start = next(index for index, row in enumerate(rows) if row['state'] != 'unlocked') + 1
            for port, path in (('a', a_out), ('b', b_out)):
                from_trace = [(int(row[f'{port}_out_l']), int(row[f'{port}_out_r'])) for row in rows[start:]]
                if read_wav(path)[1] != from_trace:
                    raise RuntimeError(f'{case}: WAV and trace differ at port {port}')
            words = []
            for index, row in enumerate(rows):
                connected = case == 'normal' or not start + DISCONNECT[0] <= index < start + DISCONNECT[1]
                word = int(connected)
                for field in ('a_in', 'b_in', 'a_out', 'b_out'):
                    word = (word << 48) | pack_stereo((int(row[field+'_l']), int(row[field+'_r'])))
                words.append(word)
            output[f'top_{case}.hex'] = hex_words(words, 193)
    return output
