#!/bin/bash
# kodi-exhibit 展厅静默模式 —— 一键部署脚本（在目标板 openEuler 上以 root 运行）
#
# 作用：
#   1) 基于 Estuary 复制出极简展厅皮肤 skin.exhibit（纯黑待机 + 全屏纯画面，零 OSD/菜单/通知/鼠标）
#   2) 开启 JSONRPC HTTP 8080（免认证，供远程推片）
#   3) 安装 kodi-exhibit 控制命令（enter/reset/play/stop/status）
#
# 前置条件：Kodi 已安装且当前皮肤为 skin.estuary；本脚本所在目录含 skin-xml/ 与 kodi-exhibit 文件。

set -u
SRC_SKIN=/usr/local/share/kodi/addons/skin.estuary
DST_SKIN=/usr/local/share/kodi/addons/skin.exhibit
CFG=/root/.kodi/userdata/guisettings.xml
DB=/root/.kodi/userdata/Database/Addons33.db
HERE="$(cd "$(dirname "$0")" && pwd)"

echo "==> [1/5] 复制 Estuary -> skin.exhibit"
rm -rf "$DST_SKIN"
cp -a "$SRC_SKIN" "$DST_SKIN"
sed -i 's|addon id="skin.estuary"|addon id="skin.exhibit"|; s|name="Estuary"|name="Exhibit-Kiosk"|' "$DST_SKIN/addon.xml"

echo "==> [2/5] 覆盖极简窗口（隐藏所有 OSD/菜单/通知/鼠标）"
for f in "$HERE"/skin-xml/*.xml; do
  cp -f "$f" "$DST_SKIN/xml/$(basename "$f")"
done

echo "==> [3/5] 停止 Kodi（避免配置被写回覆盖）"
pkill -9 -x kodi-gbm 2>/dev/null
pkill -9 -x kodi 2>/dev/null
sleep 3

echo "==> [4/5] 开启 JSONRPC HTTP 8080（免认证）并设置初始皮肤为 Estuary"
# 注意：去掉 default="true" 属性，否则 Kodi 启动时会用默认值(false)重写
sed -i 's|<setting id="services.webserver"[^>]*>[^<]*</setting>|<setting id="services.webserver">true</setting>|' "$CFG"
sed -i 's|<setting id="services.webserverauthentication"[^>]*>[^<]*</setting>|<setting id="services.webserverauthentication">false</setting>|' "$CFG"
sed -i 's|<setting id="lookandfeel.skin"[^>]*>[^<]*</setting>|<setting id="lookandfeel.skin">skin.estuary</setting>|' "$CFG"
# 新扫描的皮肤 addon 默认 enabled=0，不启用会 "Failed to load skin"
python3 - "$DB" <<'PY'
import sqlite3, sys
c = sqlite3.connect(sys.argv[1])
c.execute("update installed set enabled=1 where addonID=?", ("skin.exhibit",))
c.commit()
PY
# 备份初始配置（供 reset 参考 / 回滚）
[ -f "$CFG.orig-exhibit" ] || cp -a "$CFG" "$CFG.orig-exhibit"

echo "==> [5/5] 安装 kodi-exhibit 控制命令"
install -m 0755 "$HERE/kodi-exhibit" /usr/local/bin/kodi-exhibit

echo "==> 启动 Kodi（默认 Estuary 正常界面）"
setsid env LD_LIBRARY_PATH=/usr/local/lib:/usr/local/lib64 HOME=/root \
  /usr/local/bin/kodi --standalone --windowing=gbm --audio-backend=alsa --logging=console \
  </dev/null >/tmp/kodi_session.log 2>&1 &
sleep 14
echo "==> 部署完成。验证："
echo "    kodi-exhibit status"
echo "    kodi-exhibit enter     # 进入展厅静默态（黑屏待机）"
echo "    kodi-exhibit play <片源路径>   # 远程推片"
echo "    kodi-exhibit reset     # 恢复默认 Estuary 界面"
