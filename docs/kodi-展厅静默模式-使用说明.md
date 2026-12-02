# Kodi 展厅静默模式（kodi-exhibit）使用说明

基于官方 **Estuary** 皮肤衍生的展厅/数字标牌版本，适用于 openEuler + Kodi-rockchip-gbm（RK3588 rkmpp）。

## 效果

- **初始态**：标准 Estuary 界面，与原本完全一样（可本地操作、可配置）
- **展厅静默态**：全屏纯画面播放，屏幕无任何 OSD / 标题 / 进度条 / 通知 / 菜单 / 鼠标指针；无视频时纯黑待机
- **播放**：全部通过远程 JSONRPC 控制（本机或局域网 `curl`/第三方系统）
- **恢复**：一条命令切回初始 Estuary 界面

## 组成

| 文件 | 作用 |
|---|---|
| `deploy/kodi-exhibit/install.sh` | 一键部署（板子上以 root 运行） |
| `deploy/kodi-exhibit/kodi-exhibit` | 控制命令（enter/reset/play/stop/status） |
| `deploy/kodi-exhibit/skin-xml/*.xml` | 极简展厅皮肤的 9 个空窗口文件 |

## 命令

```bash
kodi-exhibit enter                    # 进入展厅静默态（切 skin.exhibit，黑屏待机）
kodi-exhibit play <文件路径|URL>      # 远程推片播放
kodi-exhibit stop                     # 停止播放，回黑屏待机
kodi-exhibit status                   # 查看当前皮肤/播放状态/进程
kodi-exhibit reset                    # 恢复初始态（切回 skin.estuary 正常界面）
```

远程 HTTP 控制（免认证，端口 8080）：

```bash
# 推片
curl -s -X POST -H 'Content-Type: application/json' \
  -d '{"jsonrpc":"2.0","method":"Player.Open","params":{"item":{"file":"/mnt/usb-2T/测试视频/4K/HEVC/xxx.mkv"}},"id":1}' \
  http://<板子IP>:8080/jsonrpc

# 停止
curl -s -X POST -H 'Content-Type: application/json' \
  -d '{"jsonrpc":"2.0","method":"Player.Stop","params":{"playerid":1},"id":1}' \
  http://<板子IP>:8080/jsonrpc
```

## 实现原理

- 展厅皮肤 `skin.exhibit` 由 Estuary 完整复制而来，仅把 9 个关键窗口 XML 清空为 `<window><controls /></window>`：`Home`（黑屏待机）、`VideoFullScreen`（播放纯画面）、`Pointer`（无鼠标）、`DialogNotification`/`DialogBusy`/`DialogSeekBar`/`DialogVolumeBar`/`DialogExtendedProgressBar`/`Custom_1109_TopBarOverlay`（无浮层信息）。
- 皮肤切换通过改 `guisettings.xml` 的 `lookandfeel.skin` + 重启 Kodi 实现（`Settings.SetSettingValue` 对 addon 类型皮肤设置无效）。
- JSONRPC HTTP 由 `services.webserver=true` 开启。**关键坑**：改这个设置必须去掉 `default="true"` 属性，否则 Kodi 启动时会用默认值 false 写回覆盖。
- **关键坑**：新扫描的皮肤 addon 在 `Addons33.db` 的 `installed` 表里 `enabled=0`，必须 `update installed set enabled=1`，否则 `Failed to load skin 'skin.exhibit'`。

## 验证记录（2026-12-02，CM3588 / 192.168.60.216）

- `enter` → `load skin from .../skin.exhibit/`、`skin loaded...` 成功，播放停止后仅剩 GUI plane（纯黑待机）
- `play` H.264/HEVC10bit-HDR/AV1 4K 片源 → 均返回 OK，日志 `using decoder Rockchip MPP (...) decoder`，硬解正常
- `stop` → 播放状态 `[]`，视频 plane 释放，回黑屏
- `reset` → `load skin from .../skin.estuary/`，恢复默认 Estuary 界面
- 全部 OSD 浮层窗口内容已清空，播放时无任何信息控件渲染
