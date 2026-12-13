import argparse
import csv
import sys
from math import sin, tau

from .model import AudioPath, BLOCK_SAMPLES, Fault


def main() -> None:
    parser = argparse.ArgumentParser(description='Emit a sample-by-sample PCM reference trace.')
    parser.add_argument('--samples', type=int, default=36)
    parser.add_argument('--rx-period-ppm', type=int, default=0)
    faults = parser.add_mutually_exclusive_group()
    faults.add_argument('--drop-block', type=int, metavar='N')
    faults.add_argument('--reject-block', type=int, metavar='N')
    args = parser.parse_args()
    fault_block = args.drop_block if args.drop_block is not None else args.reject_block
    if args.samples < 1 or (fault_block is not None and fault_block < 0):
        parser.error('require a positive sample count and a nonnegative block number')
    if args.rx_period_ppm <= -1_000_000:
        parser.error('RX period offset must be greater than -1000000 ppm')

    writer = csv.writer(sys.stdout, lineterminator=chr(10))
    writer.writerow(('tick', 'epoch_tick', 'state', 'in_l', 'in_r', 'out_l', 'out_r',
                     'tx_block', 'rx_block', 'rx_fault', 'missing_blocks',
                     'rejected_blocks', 'sync_losses', 'arrival_time', 'rx_time',
                     'late_blocks', 'overflow_blocks', 'parity_error_frames'))
    model = AudioPath(rx_period_ppm=args.rx_period_ppm)
    for tick in range(args.samples):
        pcm = (round((1 << 22) * sin(tau * (tick % 48) / 48)),
               round((1 << 21) * sin(tau * (tick % 32) / 32)))
        fault = None
        if fault_block is not None and tick == (fault_block + 1) * BLOCK_SAMPLES - 1:
            fault = Fault.DROP if args.drop_block is not None else Fault.REJECT
        record = model.step(pcm, fault=fault)
        writer.writerow((record.tick, record.epoch_tick, record.state, *record.pcm_in,
                         *record.pcm_out, record.tx_block, record.rx_block, record.rx_fault,
                         record.missing_blocks, record.rejected_blocks, record.sync_losses,
                         record.arrival_time, record.rx_time, record.late_blocks, record.overflow_blocks,
                         record.parity_error_frames))


if __name__ == '__main__':
    main()
