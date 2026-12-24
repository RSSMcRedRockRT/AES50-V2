#!/usr/bin/env bash
set -euo pipefail
root=$(cd "$(dirname "$0")" && pwd)
vivado=${VIVADO:-/opt/Xilinx/2025.2/Vivado/bin/vivado}
bench=bench/v2-stage1-stable-20261221
mode=${1:-help}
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

temp=''
trap 'if [[ -n $temp ]]; then rm -f -- "$temp"; fi' EXIT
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
bash "$bench/restore.sh"
if [[ $mode == start ]]; then
    if [[ ! -f build/rx_history/probe.tcl || ! -f build/rx_history/phy_diag.ltx || ! -f build/rx_history/tx_probe/diag.runs/impl_1/phy_diag.bit ]]; then
        bash bench/bench-audio-20261219-v1/restore.sh
    fi
    echo '正在配置 UltraZed 接收端'
    run_vivado "$bench/capture.tcl" load 0
    echo '正在初始化 VCU108 网口'
    run_vivado build/rx_history/probe.tcl "$root/build/artifacts/vcu108-ddr-v2/vcu108_sgmii_aes50_top.bit"
fi
echo '正在加载歌曲并逐块校验，期间静音'
run_vivado vivado/load_song.tcl "$pcm"
echo '发送端已启动，请试听 PCM5102A 输出。'
