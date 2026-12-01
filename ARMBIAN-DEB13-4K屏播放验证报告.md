# Armbian / Debian 13（RK3576，4K 屏）Kodi GBM 播放验证报告

被测设备：H96 Max M9（RK3576）
被测系统：Armbian-unofficial 26.11.0-trunk（Debian 13 trixie），内核 6.1.172-vendor-rk35xx
被测软件：`kodi-rockchip-gbm 20261124-1130-kodi-Piers-ffmpeg-81rkmpp arm64`
显示器：4K 电视，HDMI1，实测工作于 **3840x2160 @ 60Hz**
验证时间：2026-11-25 00:16 ～ 00:45（+08:00）

---

## 一、结论摘要

| 项目 | 结果 |
|---|---|
| 1080p 内容（H264 / HEVC 10bit / AV1 10bit） | **正常**，直连视频平面 + 硬件缩放至 4K 输出 |
| 4K 8bit 内容（H264 / HEVC） | **正常** |
| 4K 10bit 内容（HEVC / AV1 / VP9 / Dolby Vision） | **正常** |
| 4K 60fps 内容 | **正常，稳态 60.0 帧/秒，无掉帧** |
| 解码方式 | 全部命中 Rockchip MPP 硬件解码，整机 CPU 空闲率 96% 以上 |
| 8K 内容 | **无画面**——硬件平面能力上限所致，非软件缺陷（见第五节） |
| HDR10 / Dolby Vision 亮度直通 | 未启用，当前按 SDR 链路输出（见第五节） |
| 主观画质 | 用户手机实拍 6 张（00:40～00:43），确认无花屏、无撕裂、无残影，屏内角标显示 `HDMI1 3840x2160/60Hz` |

一句话：**这台 Armbian / Debian 13 在 1080p 与 4K 两档输出下全部播放正常，唯一失败项是 8K，且 8K 属于硬件平面输入上限的硬约束。**

---

## 二、被测环境版本明细

| 组件 | 实测值 | 取证方式 |
|---|---|---|
| Kodi | `22.0-RC2 (21.90.902) Git:20261124-76dbed1-rkmpp-ffmpeg-8.1-trixie-build-20261124-1130` | kodi.log 启动首行 |
| Kodi 二进制 | `/usr/local/lib/kodi/kodi-gbm` | `/proc/<pid>/exe` |
| 编译器基线 | GCC 14.2.0，目标 glibc 7.3.4 | kodi.log |
| FFmpeg | `rkmpp-ffmpeg-8.1`，source `3214b34` | kodi.log |
| mesa | `25.0.7-2+deb13u1`（`mesa-libgallium`、`libgbm1` 同版本） | dpkg + `/proc/<pid>/maps` |
| GL | `GL_VENDOR = Mesa`；`GL_RENDERER = Mali-G52 r1 (Panfrost)`；`GL_VERSION = OpenGL ES 3.1 Mesa 25.0.7-2+deb13u1` | kodi.log |
| GBM 后端 | `/usr/lib/aarch64-linux-gnu/gbm/dri_gbm.so` + `libgallium-25.0.7-2+deb13u1.so` | `/proc/<pid>/maps` |
| 内核 | `6.1.172-vendor-rk35xx`，`BOARD=h96-m9`，`BOARDFAMILY=rk35xx` | uname + /etc/armbian-release |
| 内存 | 3918 MiB | top |
| 解码器中断号 | `92: 27b00100.rkvdec` | /proc/interrupts |

注意：本机 Kodi 与 openEuler 那台的 Kodi **代码逻辑完全相同**——两者都是 `Piers` 分支 2026-11-24 的快照，中间仅相隔 2 个提交，且那 2 个提交只改了 macOS 媒体键文件（`xbmc/platform/darwin/osx/MediaKeys.mm`）。这个事实对第五节的根因判定很关键。

---

## 三、平台硬件能力基线（VOP2 平面）

用自写探针 `props.c`（`drmModeObjectGetProperties` 按 plane id 直读驱动私有属性 range）实测，**两台板子（openEuler 与 Armbian）的平面能力表逐行一致**：

| plane id | 名称 | type | INPUT 上限 | **OUTPUT 上限** | FEATURE | 备注 |
|---|---|---|---|---|---|---|
| **59** | Esmart0 | **1 = primary** | 4096×4096 | **4096×4096** | 0x1 | 唯一可全屏输出的 Esmart |
| 87 | Esmart1 | 0 = overlay | 4096×4096 | 4096×4096 | 0x1 | `possible_crtcs = 0`，实际不可用 |
| **104** | Esmart2 | 0 | 4096×4096 | **2048×4096** | 0x1 | 输出宽度上限只有 2048 |
| 121 | Esmart3 | 0 | 4096×4096 | 2048×4096 | 0x1 | `possible_crtcs = 0`，不可用 |
| **138** | Cluster0 | 0 | 4096×4096 | 4096×4096 | **0x11** | 支持 AFBC |
| 155 | Cluster1 | 0 | 4096×4096 | 4096×4096 | **0x11** | 支持 AFBC |

两条硬约束，直接决定播放能力边界：

1. **所有平面的 INPUT 上限 = 4096×4096**（`vop2_plane_atomic_check` 强制）。任何 8K 源（7680×4320）都无法直接送进显示平面。
2. **Esmart2/Esmart3 的 OUTPUT 上限 = 2048×4096**。视频若被分配到这两块平面，就只能在 1080p 级输出下工作，接 4K 屏必然非法。

用 `test8k.c` 在 102 上逐尺寸实测提交，与上表完全吻合：

| 提交尺寸 | 结果 |
|---|---|
| 3840×2160 | 成功 |
| 5120×2880 | EINVAL |
| 7680×4096 | EINVAL |
| 7680×4320 | EINVAL |
| 8192×4320 | EINVAL |

对应内核报错：

```
rockchip-vop2 27d00000.vop: Invalid source: 7680x4320. max input: 4096x4096 at Esmart2-win0
```

---

## 四、平面分配机制与本机实际分配结果

Kodi GBM 的视频/界面平面分配由 `CDRMUtils::FindGuiPlane()` 与 `CDRMUtils::FindVideoAndGuiPlane()` 完成，其挑选依据是**界面缓冲区（GUI surface）的 DRM modifier**，再按平面枚举顺序取第一个能承载它的平面。

本机实测日志（同一格式在整晚多次播放中稳定复现）：

```
CDRMUtils::FindGuiPlane(): Using existing gui plane [3840x2160] id:138, format:AR24,
        modifier:ARM_BLOCK_SIZE=32x8,MODE=SPLIT|SPARSE, crtc id:76

CDRMUtils::FindVideoAndGuiPlane(): Using gui plane [3840x2160] id:138,
        video plane [3840x2160] id:59 on crtc id:76 for video format:NV15, video modifier:LINEAR
```

解读：

- GUI 缓冲区带 **AFBC** 压缩修饰符（`ARM_BLOCK_SIZE=32x8,MODE=SPLIT|SPARSE`）。RK3576 上只有 Cluster0/1 声明了 AFBC 能力（`FEATURE=0x11`），所以 GUI 被强制安置在 **Cluster0（id 138）**。
- GUI 让出 Esmart 之后，视频拿到 **Esmart0（id 59）**，其 OUTPUT 上限 4096×4096，接 4K 屏完全够用。
- 视频帧本身是 `modifier:LINEAR`（Kodi 只调用 `gbm_bo_create`，不使用 `gbm_bo_create_with_modifiers`），Esmart0 支持 linear NV12/NV15，直连成立。

**这就是本机 4K 播放正常的直接原因**：视频落在唯一能全屏输出的 Esmart0 上。

> 反面对照：同一套挑选规则在 CM3588（RK3588）+ Debian trixie（mesa `25.0.7-2+deb13u1`）上会失效——GUI 抢先占走 Esmart0-win0，视频被挤到同层的 Esmart0-win1，满屏纯绿；同包同内核在 resolute（mesa `26.0.8-1ubuntu0.3`）上 106 支 4K 全通过。详见 `ARMBIAN-CM3588-trixie-绿屏定位报告.md`。可见"modifier 驱动挑选"本身没问题，风险在于给定 mesa 在给定 SoC 平面上产出的 modifier 集合，以及分配后缺少"视频与 GUI 不得同层"的兜底校验。

---

## 五、播放验证矩阵

### 5.1 1080p 与 4K 内容（第一轮，6 项）

片源位于 USB 盘 `/mnt/usb-Ventoy/测试视频/jellyfin-test-videos/`。

| # | 片源 | 编码 / 位深 | 视频平面格式 | 平面 src | 新增日志 | 结果 |
|---|---|---|---|---|---|---|
| 1 | `HDR10/Test Jellyfin 1080p HEVC HDR10 30M.mp4` | HEVC Main10 | NV15 | 1920×1080 | 23 行，无 error | ✅ |
| 2 | `HDR10/Test Jellyfin 1080p AV1 HDR10 30M.mp4` | AV1 Main 10bit | NV15 | 1920×1080 | 22 行，无 error | ✅ |
| 3 | `HDR10/Test Jellyfin 4K HEVC HDR10 100M.mp4` | HEVC Main10 | NV15 | 3840×2160 | 23 行，无 error | ✅ |
| 4 | `HDR10/Test Jellyfin 4K AV1 HDR10 100M.mp4` | AV1 Main 10bit | NV15 | 3840×2160 | 22 行，无 error | ✅ |
| 5 | `Dolby/Test Jellyfin 4K DV P8.1.mp4` | HEVC Main10 + DV | NV15 | 3840×2160 | 22 行，无 error | ✅ |
| 6 | `8K/Sony 4K Demo Video  Sensorial GatewayVP9.mkv` | VP9 Profile 2 | NV15 | 3840×2160 | 32 行，无 error | ✅ |

### 5.2 解码链与平面参数细核（第二轮，3 项）

| 片源 | 解码器 | pitch | src → dst | 平面分配 |
|---|---|---|---|---|
| 1080p H264 SDR | `CDVDVideoCodecDRMPRIME::Open - using decoder Rockchip MPP (Media Process Platform) H264 decoder` | 1984 | 1920×1080 → **3840×2160**（硬件放大） | gui 138 / video 59 |
| 4K HEVC 10bit 100Mbps | MPP HEVC decoder | 4800 | 3840×2160 → 3840×2160（1:1） | gui 138 / video 59 |
| 4K AV1 10bit 100Mbps | MPP AV1 decoder | 5056 | 3840×2160 → 3840×2160（1:1） | gui 138 / video 59 |

平面完整状态（以 4K HEVC 10bit 为例）：

```
Esmart0-win0: ACTIVE
    format: NV15 little-endian (0x3531564e) pixel_blend_mode[0] glb_alpha[0xff]
    color: hdr_type[SDR] eotf[0] color-encoding[BT.2020] color-range[Limited]
    src: pos[0, 0] rect[3840 x 2160]
    dst: pos[0, 0] rect[3840 x 2160]
    buf[0]: addr: 0x14d2e000 pitch: 4800 offset: 0
    buf[1]: addr: 0x14d2e000 pitch: 4800 offset: 10368000
```

### 5.3 4K 60fps 内容（第三轮）

| 片源 | 编码 | 14 秒窗口解码速率 | 结果 |
|---|---|---|---|
| `8K/8k/Collection Of Animals 4K HDR 60FPS_fantav.com.mkv` | HEVC Main10 60/1 | 52.5 /s | ✅ |
| `8K/8k/Body Art 4K HDR_fantav.com .mkv` | HEVC Main10 60/1 | 52.2 /s | ✅ |
| `8K/Great details 4KVP9  HDR 60FPS (FUHD).mkv` | VP9 Profile 2 60/1 | 58.1 /s | ✅ |
| `8K/Black Details 4KVP9 HDR 60FPS ( Dolby Vision ).mkv` | VP9 Profile 2 60/1 | 59.7 /s | ✅ |
| 另 1 项 4K60 HEVC（终端输出被截断，未记录名称） | HEVC Main10 | — | ✅ 平面挂载正常 |

> 52/s 是采样口径问题，不是掉帧：14 秒窗口里含 2～3 秒解码器初始化，摊薄了平均值。稳态复测见下一节。

### 5.4 60fps 稳态精采（第四轮，20 秒窗口 × 3）

片源：`Collection Of Animals 4K HDR 60FPS`（片长 20:22）。

| 窗口 | 解码中断速率 | VOP 模式 | kodi-gbm CPU |
|---|---|---|---|
| 1 | **60.0 /s** | 3840x2160p60.00 | 16.7% |
| 2 | **60.0 /s** | 3840x2160p60.00 | 16.7% |
| 3 | **59.8 /s** | 3840x2160p60.00 | 采样瞬时值 |

三条独立佐证：

1. **播放时钟与墙钟 1:1**：连续播放约 66 秒后，`Player.GetProperties` 返回 `speed: 1`、`time: 1:05.741`、`totaltime: 20:22`。若存在掉帧，视频时间会落后墙钟。
2. **dmesg 增量仅 8 行，全部是正常模式切换**，无任何拒绝或欠载：
   ```
   vop2_crtc_atomic_enable: Update mode to 3840x2160p60, type: 0(if:HDMI0, flag:0x0) for vp0 dclk: 594000000
   vop2_crtc_atomic_enable: set dclk_vp0 to 594000000, get 594000000
   vp0 post enable for intf:800
   ```
   特别地：**没有 `Invalid source`、没有 `Invalid output size`、没有 `POST_BUF_EMPTY_INTR`**（VOP 后级欠载才是花屏/撕裂的直接指纹）。
3. **丢帧关键字零命中**：`drop` / `duplicate` / `resync` / `stall` 在日志中无匹配（唯一命中的 `duplicate` 是 `Skipped 1 duplicate messages..` 这条无关的日志去重提示）。

整机 CPU 空闲率 96.6%，`kodi-gbm` 单进程 9%～33%（单核口径）—— 4K 100Mbps 只吃这点负载，确认是硬解而非软解兜底。

---

## 六、未通过项与已知边界

### 6.1 8K 内容无画面（硬件限制，非缺陷）

以 `jellyfin-test-videos/SDR/Test Jellyfin 8K HEVC 8bit 150M.mp4` 为例：

```
ffprobe: codec_name=hevc profile=Main width=7680 height=4320 pix_fmt=yuv420p
         level=186 avg_frame_rate=60/1 duration=29.95 bit_rate=147664722
```

失败原因有两层，任一层都足以致命：

1. **VOP2 平面 INPUT 上限 4096×4096**，7680×4320 被内核直接拒绝（EINVAL + `Invalid source` 报错）。Kodi 预检后报 `Cannot find a Video Plane [7680x4320]` 并放弃分配，视频平面 `fb=0`，表现为**无画面**。
2. 该片实际是 **8K@60**（level 186），而 RK3576 的 rkvdec 标称 8K@30，属双重超纲。

同型失败也出现在 8K HDR10（格式 NV15）与 8K AV1/VP9 片源上。**openEuler 的 rpm 包同理受限，这不是打包缺陷。** 建议在片单中把这些文件标注为"预期无画面"。

### 6.2 HDR10 / Dolby Vision 未按 HDR 链路输出

平面状态显示：

```
color: hdr_type[SDR] eotf[0] color-encoding[BT.2020] color-range[Limited]
```

即 Kodi 已识别 BT.2020 色域，但 `hdr_type` 仍是 SDR、`eotf` 未设置——当前走 SDR 链路，画面正常但没有 HDR 亮度直通或色调映射。要启用需另行配置 Kodi 的 HDR 输出（`videohdrmode` 相关设置）与显示器能力协商，属于独立议题，不影响本报告"播放是否正常"的结论。

---

## 七、与 openEuler 那台（101）的对照

虽然本报告主题是 102，但两台的对照正是 102 结论成立的关键支撑。

| | 102（Armbian / Debian 13） | 101（openEuler 24.03 rpm） |
|---|---|---|
| Kodi 代码 | `Git:20261124-76dbed1` | `Git:20261124-386d85f`（仅差 2 个 macOS 提交，逻辑相同） |
| mesa | 发行版自带 **25.0.7-2+deb13u1** | 自编 glfallback **24.3.4** |
| GUI 缓冲区 modifier | **AFBC**（`ARM_BLOCK_SIZE=32x8,MODE=SPLIT\|SPARSE`） | **LINEAR** |
| `FindGuiPlane` 结果 | **id 138 = Cluster0** | **id 59 = Esmart0** |
| 视频平面 | **id 59 = Esmart0（OUTPUT ≤ 4096）** | **id 104 = Esmart2（OUTPUT ≤ 2048）** |
| 接 1080p 屏 | — | 8bit 正常；10bit 出现 `OutputPicture - timeout waiting for buffer` |
| 接 4K 屏 | **全部正常（本报告）** | **花屏** |

根因链（101 侧）：

```
mesa 24.3.4 的 GBM 分配路径给 gbm_bo_create 返回 LINEAR
  → GUI 可落在任意平面，按枚举顺序抢走 Esmart0（id 59）
  → 视频被挤到 Esmart2（id 104），OUTPUT 上限仅 2048×4096
  → 接 1080p 屏时 dst 1920×1080 勉强合法；接 4K 屏时 dst 需 3840 > 2048
  → vop2_plane_atomic_check 拒绝视频平面，primary 平面仍在刷新
  → 表现为花屏 / 残影，而非纯黑
```

值得注意：101 的 panfrost 驱动**本身是带 AFBC 的**（驱动里存在 `Disable AFBC support` / `noafbc` 关闭项，说明默认启用），只是 24.3.4 的 GBM 路径没把 AFBC modifier 导出给 Kodi。因此修复方向是把 glfallback 的 mesa 提到 25.0.x，或直接给 Kodi 的 `FindGuiPlane` 打补丁让 GUI 优先占不可缩放的 Cluster 平面——两种路线均待决策，不在本报告范围内。

---

## 八、复现方法

前置：Kodi 需开启 WebServer（本机已开启，见第九节遗留事项）。

```bash
# 关键：必须带 Content-Type: application/json，否则 Kodi 返回 HTTP 415 Unsupported Media Type
printf '{"jsonrpc":"2.0","id":1,"method":"Player.Open","params":{"item":{"file":"%s"}}}' "$FILE" > /tmp/r.json
curl -s -X POST -H 'Content-Type: application/json' --data-binary @/tmp/r.json http://127.0.0.1:8080/jsonrpc
```

取证要点：

| 目的 | 命令 |
|---|---|
| 平面分配 | `grep -e FindGuiPlane -e FindVideoAndGuiPlane /root/.kodi/temp/kodi.log` |
| 平面实际状态 | `grep -A24 Esmart0-win0 /sys/kernel/debug/dri/0/summary` |
| 解码帧率 | `awk -F: '/rkvdec\|vdpu/ {s=0; for(i=2;i<=NF;i++) s+=$i+0; g+=s} END{print g+0}' /proc/interrupts` 两次采样求差 |
| 内核拒绝/欠载指纹 | `dmesg \| grep -E 'Invalid source\|Invalid output\|POST_BUF_EMPTY'` |
| 播放时钟对齐 | `Player.GetProperties` 取 `speed` 与 `time`，与墙钟比较 |

踩过的坑（供后续复现者参考）：

- Kodi 22 的 `Player.GetProperty` 已改名 **`Player.GetProperties`**，旧名返回 `Method not found`。
- UDP 9777 只是 Event Server，**不接受** JSON-RPC 请求，远程控制必须走 HTTP 8080。
- 修改 `guisettings.xml` 前必须先 `systemctl stop kodi`（`pkill` 会被 `Restart=always` 两秒内拉起），且要删掉设置项上的 `default="true"` 属性，否则运行中的进程会覆写回去。
- `drmModeGetPlaneResources` 不返回 primary plane（本机只列 5 块，缺 id 59），必须用 `drmModeObjectGetProperties(fd, 59, DRM_MODE_OBJECT_PLANE)` 直读。
- 停掉 Kodi 后 CRTC 变为 inactive，vop2 会跳过 win 尺寸校验，此时 `SetPlane` 提交 8K 会**假成功**——验证平面尺寸上限必须在 Kodi 运行、CRTC 激活状态下做。

---

## 九、遗留事项

1. **本机 Kodi 的 WebServer 目前处于开启且关闭认证状态**（`services.webserver=true`、`services.webserverauthentication=false`，8080 端口局域网内可无密码控制 Kodi）。这是排查期间为触发播放而打开的，是否需要恢复默认（关闭 WebServer）请确认。
2. 排查期间在 102 上留下的临时文件：`/tmp/{props,planecap,test8k}.c` 及编译产物、`/tmp/{matrix102,matrix2,fps60,fps60b,gbmcmp,vercmp,rep102}.sh|.txt`、`/tmp/list102.sh`；另有此前为给 101 供片而启动的 `python3 -m http.server 8000`、`/tmp/srv` 软链与 `/root/test` 目录。
3. 本报告只覆盖 102（Armbian / Debian 13）。101（openEuler rpm）的 4K 花屏修复尚未实施，其结论与路线见第七节，需另行决策。

---

*报告生成时间：2026-11-25。所有数据均为上述时间窗内在真机上实测采集，未使用推测值替代实测值；凡属推断处已在正文标明。*
