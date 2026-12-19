#!/usr/bin/env bash
set -eu
cd "$(dirname "$0")/../.."
source_dir=bench/bench-audio-20261219-v1
out=build/rx_history
mkdir -p "$out/elastic" "$out/tx_probe/diag.runs/impl_1" "$out/stable"
for file in rx.bit rx.ltx; do
    gzip -dc "$source_dir/$file.gz" > "$out/elastic/$file"
done
gzip -dc "$source_dir/phy_diag.bit.gz" > "$out/tx_probe/diag.runs/impl_1/phy_diag.bit"
gzip -dc "$source_dir/phy_diag.ltx.gz" > "$out/phy_diag.ltx"
cp "$source_dir"/{probe.tcl,diag.sv,build.tcl,phy_diag.sv,phy_diag.xdc} "$out/"
cp "$source_dir/stable.sv" "$out/stable/"
cp "$source_dir"/{metrics.xdc,endpoint.sv,core.sv,make.tcl,run.py,capture.tcl} "$out/elastic/"
head -n 4 "$source_dir/SHA256SUMS" | sha256sum -c -
