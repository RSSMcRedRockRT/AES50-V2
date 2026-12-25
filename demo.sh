#!/usr/bin/env bash
set -euo pipefail
root=$(cd "$(dirname "$0")" && pwd)
vivado=${VIVADO:-/opt/Xilinx/2025.2/Vivado/bin/vivado}
bench=bench/v2-stage1-stable-20261221
mode=${1:-help}
temp=''
server=''
cleanup() {
    if [[ -n $temp ]]; then rm -f -- "$temp"; fi
    if [[ -n $server ]]; then
        kill -TERM -- "-$server" 2>/dev/null || true
        wait "$server" 2>/dev/null || true
    fi
}
case "$mode" in
    start|change|prepare)
        if (( $# > 3 )); then echo '请用引号包住歌曲路径'; exit 2; fi
        song=${2:-"$root/music/Feint - My Sunset.mp3"}
        song=$(realpath -e -- "$song")
        if [[ $# == 3 && ! $3 =~ ^[1-9][0-9]*$ ]]; then echo '片段长度请填写正整数秒'; exit 2; fi
        ;;
    decode|list|pick|start-pick|status)
        if (( $# != 1 )); then echo '这个命令无需额外参数'; exit 2; fi
        ;;
    *) echo '用法：bash demo.sh decode|list|pick|start-pick|status 或 bash demo.sh start|change|prepare [歌曲路径] [片段秒数]'; exit 2 ;;
esac
cd "$root"
mkdir -p build/full
exec 9>build/demo.lock
flock -n 9 || { echo '另一个演示命令仍在运行，请稍后再试。'; exit 1; }
trap cleanup EXIT
ensure_hw_server() {
    if ss -H -ltn 'sport = :3121' | grep -q .; then return; fi
    local hw_server
    hw_server=$(dirname "$(realpath -- "$(command -v "$vivado")")")/hw_server
    if [[ ! -x $hw_server ]]; then
        echo "找不到 $hw_server，请先启动本机的 Vivado hw_server。" >&2
        return 1
    fi
    setsid "$hw_server" -s tcp:127.0.0.1:3121 9>&- >build/demo-hw-server.log 2>&1 &
    server=$!
    for ((i=0; i<40; i++)); do
        if ss -H -ltn 'sport = :3121' | grep -q .; then return; fi
        if ! kill -0 "$server" 2>/dev/null; then break; fi
        sleep 0.25
    done
    echo '无法启动 hw_server，请检查 build/demo-hw-server.log。' >&2
    return 1
}
run_vivado() {
    local source=$1
    shift
    local result
    case "$source" in
        */capture.tcl) result='^DONE=1' ;;
        */probe.tcl) result='^RESTORED_DONE=1' ;;
        */status.tcl) result='^t=' ;;
        */load_song.tcl) result='^frames=' ;;
    esac
    local log=build/demo-last.log
    if ! "$vivado" -mode batch -nojournal -nolog -source "$source" -tclargs "$@" 9>&- 2>&1 |
        tee "$log" | grep --line-buffered -E '^(ERROR|CRITICAL WARNING|Verified |frames=|t=|DONE=|RESTORED_DONE=|DIAGNOSTIC_CAPTURED)'; then
        tail -12 "$log" >&2
        return 1
    fi
    grep -qE "$result" "$log" || { echo "请检查 $log"; return 1; }
}
if [[ $mode == status ]]; then
    ensure_hw_server
    run_vivado "$bench/status.tcl"
    exit 0
fi

valid_pcm() {
    local size
    size=$(stat -c %s -- "$1") || return 1
    if (( size == 0 || size % 8 || size > 1073741824 )); then
        echo "音频为空、长度异常或超过 1 GiB：$1" >&2
        return 1
    fi
}

decode_song() {
    local input=$1 seconds=${2:-} name=${1##*/}
    local limit=()
    if [[ -n $seconds ]]; then
        limit=(-t "$seconds")
        name+=".${seconds}s"
    fi
    pcm="build/full/$name.pcm"
    temp=$(mktemp build/full/.decode-XXXXXX) || return 1
    if ! ffmpeg -nostdin -v error -xerror -y -i "$input" -map 0:a:0 "${limit[@]}" \
        -ar 48000 -ac 2 -f s32le -fs 1073741832 "$temp" || ! valid_pcm "$temp"; then
        echo "解码失败：$input" >&2
        rm -f -- "$temp"
        return 1
    fi
    mv -fT -- "$temp" "$pcm" || return 1
    temp=''
    echo "已保存：$pcm"
}

shopt -s nullglob
if [[ $mode == decode ]]; then
    failed=0
    decoded=0
    skipped=0
    for input in music/*; do
        [[ -f $input ]] || continue
        case ${input,,} in
            *.mp3|*.m4a|*.wav|*.flac|*.aac|*.ogg|*.opus) ;;
            *) continue ;;
        esac
        output="build/full/${input##*/}.pcm"
        if [[ -f $output && ! $input -nt $output ]] && valid_pcm "$output" 2>/dev/null; then
            echo "已跳过：${input##*/}"
            skipped=$((skipped + 1))
        elif decode_song "$input"; then
            decoded=$((decoded + 1))
        else
            failed=$((failed + 1))
        fi
    done
    if (( decoded + skipped + failed == 0 )); then echo '请先把歌曲放入 music/'; exit 1; fi
    echo "解码完成：本次解码 $decoded 首，跳过 $skipped 首，失败 $failed 首。"
    exit "$((failed > 0))"
fi

if [[ $mode == list || $mode == pick || $mode == start-pick ]]; then
    tracks=()
    for track in build/full/*.pcm; do
        [[ -f $track ]] || continue
        # Earlier demos stored the default song under this generic name.
        if [[ $track == build/full/song.pcm ]] && cmp -s "$track" 'build/full/Feint - My Sunset.mp3.pcm'; then
            continue
        fi
        tracks+=("$track")
    done
    if (( ${#tracks[@]} == 0 )); then echo '请先执行 bash demo.sh decode'; exit 1; fi
    for i in "${!tracks[@]}"; do
        track=${tracks[i]}
        duration=$(( $(stat -c %s -- "$track") / 384000 ))
        printf '%3d) %02d:%02d  %s\n' "$((i+1))" "$((duration/60))" "$((duration%60))" "${track##*/}"
    done
    if [[ $mode == list ]]; then exit 0; fi
    read -r -p '输入歌曲编号并回车加载，直接回车取消：' choice
    if [[ -z $choice ]]; then exit 0; fi
    if [[ ! $choice =~ ^[1-9][0-9]{0,8}$ ]] || (( choice > ${#tracks[@]} )); then
        echo '编号超出范围'; exit 2
    fi
    pcm=${tracks[choice-1]}
    if [[ $mode == start-pick ]]; then mode=start; fi
elif [[ $song == *.pcm ]]; then
    if (( $# == 3 )); then echo '截取片段时请选择原始音频文件'; exit 2; fi
    pcm=$song
else
    decode_song "$song" "${3:-}"
fi
valid_pcm "$pcm"
if [[ $mode == prepare ]]; then exit 0; fi
echo "已选择：$pcm"
rx_args=(load 0)
case "${AES50_DEMO_PROFILE:-optimized}" in
    optimized)
        optimized=${AES50_DEMO_BUILD_DIR:-build/timing-opt}
        tx="$optimized/artifacts/vcu108-ddr-v2"
        rx="$optimized/rx_guard_rebuild/rx"
        artifacts=("$tx/vcu108_sgmii_aes50_top.bit" "$tx/song.ltx")
        if [[ $mode == start ]]; then artifacts+=("$rx.bit" "$rx.ltx"); fi
        for artifact in "${artifacts[@]}"; do
            if [[ ! -s $artifact ]]; then
                echo "缺少优化版产物：$artifact。请按 docs/board-signoff.md 构建，或用 AES50_DEMO_PROFILE=stable 启动稳定版。" >&2
                exit 1
            fi
        done
        rx_args+=( '' "$rx" )
        echo '镜像：优化版'
        ;;
    stable)
        bash "$bench/restore.sh"
        tx=build/artifacts/vcu108-ddr-v2
        echo '镜像：稳定版'
        ;;
    *) echo 'AES50_DEMO_PROFILE 只能是 optimized 或 stable。' >&2; exit 2 ;;
esac
tx=$(realpath -e -- "$tx")
if [[ $mode == start ]]; then
    if [[ ! -f build/rx_history/probe.tcl || ! -f build/rx_history/phy_diag.ltx || ! -f build/rx_history/tx_probe/diag.runs/impl_1/phy_diag.bit ]]; then
        bash bench/bench-audio-20261219-v1/restore.sh
    fi
fi
ensure_hw_server
if [[ $mode == start ]]; then
    echo '正在配置 UltraZed 接收端'
    run_vivado "$bench/capture.tcl" "${rx_args[@]}"
    echo '正在初始化 VCU108 网口'
    run_vivado build/rx_history/probe.tcl "$tx/vcu108_sgmii_aes50_top.bit"
fi
echo '正在加载歌曲并逐块校验，期间静音'
run_vivado vivado/load_song.tcl "$pcm" "$tx"
echo '发送端已启动，请试听 PCM5102A 输出。'
