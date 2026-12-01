#!/usr/bin/env bash
# Kodi GBM/Rockchip 4K 硬解回归基准：在板子上以 root 运行，逐片冷启动播放并抽取送显取证要素。
# 设计要点是"冷启动"——只有每次重启进程，才能复现解码器创建与 DRM 平面分配，
# 这两处正是跨发行版回归（mesa/libdrm 版本差异）最容易出问题的地方。
#
# 用法（板上执行，需 root）：
#   ./kodi-4k-baseline.sh                                   # 用默认两个 4K 目录全跑
#   VIDEO_DIRS='/mnt/usb-2T/测试视频/4K' MAX=6 ./kodi-4k-baseline.sh
#   OUT=/root/baseline_$(date +%F).log ./kodi-4k-baseline.sh
#
# 判据（FAIL 项任一命中即该支不通过）：
#   1. Creating video codec 为空        -> 解码器没建起来
#   2. using decoder 不含 Rockchip MPP  -> 掉回软解，硬解路径失效
#   3. gui 面与 video 面同属一个 VOP 层 -> 平面分层冲突，表现为满屏纯绿
#   4. kodi.service 不是 active         -> 进程崩了或卡死
#   5. error opening [ 计数 > 0         -> 先查 USB 链路，别急判"不支持"
# 其余（引擎占用、fps、OutputPicture timeout、dmabuf 导入失败）作为 WARN 记录，供横向比对。
#
# 注意：本脚本会临时写一个 systemd drop-in 覆盖 ExecStart，退出时（含异常）恢复原状。
set -uo pipefail

VIDEO_DIRS="${VIDEO_DIRS:-/mnt/usb-2T/测试视频/4K /mnt/usb-2T/jellyfin-test-videos2/4K}"
KODI_BIN="${KODI_BIN:-/usr/local/bin/kodi}"
KODI_ARGS="${KODI_ARGS:---logging=console --windowing=gbm --audio-backend=alsa}"
SERVICE="${SERVICE:-kodi}"
DROPIN="${DROPIN:-/etc/systemd/system/${SERVICE}.service.d/baseline-4k.conf}"
WAIT_SEC="${WAIT_SEC:-18}"        # 冷启动后留出的解码/送显稳定窗口
STOP_GAP="${STOP_GAP:-3}"
MAX="${MAX:-0}"                   # >0 时每目录只跑前 N 支，用于快速抽查
OPT_MAX="${OPT_MAX:-50}"          # 单支 OutputPicture - timeout 上限
OUT="${OUT:-/root/kodi-4k-baseline_$(date +%Y%m%d-%H%M).log}"
KODI_PKG="${KODI_PKG:-kodi-rockchip-gbm}"
KODI_HOME="${KODI_HOME:-$HOME}"   # Kodi 以哪个用户跑，就读谁的 guisettings.xml
STATE=/sys/kernel/debug/dri/0/state

RESULTS="$(mktemp)"
trap 'cleanup' EXIT INT TERM

cleanup() {
  rm -f "$DROPIN"
  systemctl daemon-reload 2>/dev/null
  # 跑之前服务是在启用的，就把 Kodi 恢复到正常片单状态；本来就是停的则保持停止
  [ "${WAS_ACTIVE:-inactive}" = "active" ] && systemctl restart "$SERVICE" 2>/dev/null
  rm -f "$RESULTS"
}

# 平面 id -> 层名（去掉 -winN 后缀）。层名相同意味着两个窗口落在同一个 VOP 层上，
# 同一层的两个全屏重叠窗口不能同时正确送显，这是绿屏的直接机制。
layer_of() {
  local id="$1" name
  [ -r "$STATE" ] || { echo "unknown"; return; }
  name=$(awk -v id="$id" '$1=="plane["id"]:"{print $2; exit}' "$STATE")
  echo "${name%-win*}"
}

env_fingerprint() {
  echo "#### 环境指纹"
  echo "kernel  = $(uname -r) | $(uname -v)"
  echo "os      = $(. /etc/os-release; echo "$PRETTY_NAME")"
  # 版本串直接用 dpkg -l 取，避免 dpkg-query 的 ${Version} 在命令替换里的引号歧义
  echo "kodi    = $(dpkg -l 2>/dev/null | awk -v p="$KODI_PKG" '$2==p{print $3; exit}')"
  echo "mesa    = $(dpkg -l 2>/dev/null | awk '/libegl-mesa0|libgbm1/{printf "%s=%s ", $2, $3}')"
  echo "libdrm  = $(dpkg -l 2>/dev/null | awk '/^ii  libdrm2/{printf "%s=%s ", $2, $3}')"
  echo "dtb     = $(md5sum /boot/dtb/rockchip/*cm3588-nas.dtb 2>/dev/null | head -1)"
  echo "display = $(grep -m1 'Display mode' /sys/kernel/debug/dri/0/summary 2>/dev/null | tr -d ' \t')"
  echo "renderer= $(grep -m1 'useprimerenderer' "$KODI_HOME/.kodi/userdata/guisettings.xml" 2>/dev/null | tr -d ' \t')"
}

: > "$OUT"
env_fingerprint 2>&1 | tee -a "$OUT"
WAS_ACTIVE=$(systemctl is-active "$SERVICE")
[ -w /proc/mpp_service/load_interval ] && echo 1000 > /proc/mpp_service/load_interval
mkdir -p "$(dirname "$DROPIN")"

for D in $VIDEO_DIRS; do
  [ -d "$D" ] || { echo "#### 跳过不存在的目录: $D" | tee -a "$OUT"; continue; }
  echo "#### DIR: $D" | tee -a "$OUT"
  n=0
  while IFS= read -r f; do
    [ "$MAX" -gt 0 ] && [ "$n" -ge "$MAX" ] && break
    n=$((n + 1))
    tag="${f#"$D"/}"
    if ! dd if="$f" of=/dev/null bs=1M count=16 status=none 2>/dev/null; then
      printf '%s | MEDIA-IO-ERR | FAIL=读不到片源，先查 USB 链路\n' "$tag" | tee -a "$OUT"
      echo "FAIL $tag" >> "$RESULTS"
      continue
    fi
    printf '[Service]\nExecStart=\nExecStart=%s %s "%s"\n' "$KODI_BIN" "$KODI_ARGS" "$f" > "$DROPIN"
    systemctl daemon-reload
    since=$(date '+%Y-%m-%d %H:%M:%S')
    systemctl restart "$SERVICE"
    sleep "$WAIT_SEC"
    jl=$(journalctl -u "$SERVICE" -b --no-pager --since "$since" 2>/dev/null)

    vcodec=$(printf '%s' "$jl" | grep -aoE 'Creating video codec: [A-Za-z0-9_]+' | head -1 | cut -d' ' -f4)
    decoder=$(printf '%s' "$jl" | grep -aoE 'using decoder [^"]*' | head -1 | sed 's/using decoder //;s/ *$//')
    plane=$(printf '%s' "$jl" | grep -aoE 'Using gui plane \[[0-9x]+\] id:[0-9]+, video plane \[[0-9x]+\] id:[0-9]+ on crtc id:[0-9]+ for video format:[A-Z0-9]+, video modifier:[A-Z_|0-9x]+' | head -1 \
           | sed -E 's/.*id:([0-9]+), video plane \[[0-9x]+\] id:([0-9]+) on crtc id:([0-9]+) for video format:([A-Z0-9]+), video modifier:([A-Z_|0-9x]+)/gui:\1 video:\2 crtc:\3 \4 \5/')
    gpid=${plane##*gui:}; gpid=${gpid%% *}
    vpid=${plane##*video:}; vpid=${vpid%% *}
    engine=$(awk '/av1d|rkvdec|vdpu|avsd/ && $5 != "0.00%" {printf "%s:%s ", $1, $5}' /proc/mpp_service/load 2>/dev/null)
    fps=$(printf '%s' "$jl" | grep -aoE 'fps: [0-9.]+' | tail -1 | cut -d' ' -f2)
    opt=$(printf '%s' "$jl" | grep -ac 'OutputPicture - timeout')
    eglfail=$(printf '%s' "$jl" | grep -ac 'failed to import buffer')
    ioerr=$(printf '%s' "$jl" | grep -ac 'error opening \[')
    active=$(systemctl is-active "$SERVICE")
    errline=$(printf '%s' "$jl" | grep -aE ' ERROR | error:|Unsupported' | grep -avE 'GetDirectory|xbmcbin|CSetting|JSONRPC|deserialize|iptvsimple|DBus' | head -1 | sed 's/.*: //' | cut -c1-60)

    fail=""
    [ -z "$vcodec" ] && fail="${fail}解码器未创建;"
    case "$decoder" in *Rockchip\ MPP*) ;; *) [ -n "$gpid" ] && fail="${fail}未走MPP硬解;";; esac
    if [ -n "$gpid" ] && [ -n "$vpid" ]; then
      gl=$(layer_of "$gpid"); vl=$(layer_of "$vpid")
      [ "$gl" = "$vl" ] && [ "$gl" != "unknown" ] && fail="${fail}平面同层冲突($gl);"
    fi
    [ "$active" != "active" ] && fail="${fail}服务=$active;"
    [ "$ioerr" -gt 0 ] && fail="${fail}读流错误=$ioerr;"

    warn=""
    [ -z "$engine" ] && warn="${warn}引擎占用0;"
    [ -z "$fps" ] && warn="${warn}无fps;"
    [ "$opt" -gt "$OPT_MAX" ] && warn="${warn}timeout=$opt;"
    [ "$eglfail" -gt 0 ] && warn="${warn}dmabuf导入失败=$eglfail;"

    printf '%s | v=%s | %s | plane=%s | %s | fps=%s opt=%s egl=%s io=%s act=%s | %s%s%s\n' \
      "$tag" "$vcodec" "$engine" "$plane" "$decoder" "$fps" "$opt" "$eglfail" "$ioerr" "$active" \
      "${fail:+FAIL: }${fail}" "${warn:+WARN: }${warn}" "${errline:+ | err=$errline}" | tee -a "$OUT"
    [ -n "$fail" ] && echo "FAIL $tag" >> "$RESULTS" || echo "OK $tag" >> "$RESULTS"

    systemctl stop "$SERVICE"
    sleep "$STOP_GAP"
  done < <(find "$D" -type f ! -name '._*' ! -name '.DS_Store' ! -name '*.jpg' ! -name '*.png' ! -name '*.srt' ! -name '*.ass' ! -name '*.nfo' 2>/dev/null | sort)
done

total=$(wc -l < "$RESULTS" | tr -d ' ')
failed=$(grep -c '^FAIL ' "$RESULTS")
echo "#### 汇总 $(date '+%F %T') 总计=$total 失败=$failed 通过=$((total - failed))" | tee -a "$OUT"
[ "$failed" -gt 0 ] && { echo "#### 失败清单:" | tee -a "$OUT"; grep '^FAIL ' "$RESULTS" | cut -d' ' -f2- | tee -a "$OUT"; exit 1; }
echo "#### BASELINE-PASS" | tee -a "$OUT"
