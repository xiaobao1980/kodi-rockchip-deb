# Armbian / Debian 13（CM3588，4K 屏）Kodi GBM 满屏纯绿定位报告

> 取证日期：2026-12-01
> 板卡：FriendlyElec CM3588 NAS（RK3588，8 核，vendor 内核路线）
> 显示输出：HDMI-A-1 → 3840x2160 电视（`Display mode: 3840x2160p30.00`）
> 被测包：`kodi-rockchip-gbm` rkmpp flavor，两条发行版腿各一份（见第二节）
> 关联报告：`ARMBIAN-DEB13-4K屏播放验证报告.md`（RK3576，同一套平面机制的正常样本）

---

## 一、结论摘要

| 问题 | 结论 |
|---|---|
| 是 Kodi 包的问题吗？ | **不是**。两版包只有 Kodi 源码提交不同（`69fd7fb484` → `cbe6334ad5`，上游 compare 显示 `total_commits=2`，全部是 PVR 客户端清理），ffmpeg-rockchip / dav1d / MPP / RGA 的组件哈希完全相同 |
| 是内核或设备树的问题吗？ | **不是**。两套镜像复用**同一个** `linux-image-vendor-rk35xx` / `linux-dtb-vendor-rk35xx` 构建（均 `26.11.0-trunk`，`uname -v` 逐字符相同），vop2 平面掩码与平面 id 编号也完全一致 |
| 是什么的问题？ | **发行版用户态图形栈**。唯一变量是 mesa 与 libdrm：trixie `25.0.7-2+deb13u1` + `2.4.124`，resolute `26.0.8-1ubuntu0.3` + `2.4.131` |
| 绿屏的直接机制？ | D2P（Direct-To-Plane）下 **GUI 平面与视频平面被分到同一个 VOP 层的两个全屏重叠窗口**，VOP 取不到解码帧，平面挂着全 0 的 NV12/NV15 缓冲即纯绿 |
| 备用路径能用吗？ | **不能**。切到 EGL/GLES 后视频平面不再分配，但刷 `CEGLImage::CreateImage - failed to import buffer`，MPP 导出的 dmabuf 进不了 GL |

一句话：**同一份包、同一颗内核，在 Debian trixie 的 mesa 25.0.7 上退化为绿屏，在 Ubuntu resolute 的 mesa 26.0.8 上 106 支 4K 全通过——故障归属发行版图形栈，不归属本仓库的包。**

---

## 二、被测环境指纹

`tools/kodi-4k-baseline.sh` 每次运行开头自动打印，便于跨轮次对齐。

| 项 | resolute（正常） | trixie（绿屏） |
|---|---|---|
| 发行版 | Armbian-unofficial 26.11.0-trunk / Ubuntu 26.04 resolute | Armbian-unofficial 26.11.0-trunk / Debian 13 trixie |
| 内核 | `6.1.172-vendor-rk35xx` | `6.1.172-vendor-rk35xx` |
| `uname -v` 构建戳 | `#1 SMP Thu Nov 26 10:47:20 UTC 2026` | **同** |
| `linux-image-vendor-rk35xx` | `26.11.0-trunk` | `26.11.0-trunk` |
| `linux-dtb-vendor-rk35xx` | `26.11.0-trunk` | `26.11.0-trunk` |
| CM3588 DTB | 292718 字节，md5 `61c1795331ed49b6b22dd145a84d33ed` | 292718 字节（md5 未留档） |
| **mesa** | **`26.0.8-1ubuntu0.3`** | **`25.0.7-2+deb13u1`** |
| **libdrm** | **`libdrm2 2.4.131-1`** | **`libdrm 2.4.124`（`libdrm-common 2.4.124-2`）** |
| Kodi 包 | `20261128-0813-kodi-Piers-ffmpeg-81rkmpp` | `20261201-0454` 版 trixie 大包 |
| 渲染模式 | `useprimerenderer=0`（D2P，appliance.xml 默认） | 同 |
| 显示模式 | `3840x2160p30.00` | 同 |

**说明**：trixie 侧的 DTB md5 未留档（板子随后已重刷回 resolute），但包版本、内核构建戳、DTB 尺寸、vop2 平面属性四项全部一致，足以判定为同一构建。

vop2 平面属性（两套镜像的 `/sys/firmware/fdt` 与 `/boot/dtb/.../rk3588-friendlyelec-cm3588-nas.dtb` 均一致）：

| `rockchip,plane-mask` | `rockchip,primary-plane` |
|---|---|
| `0x05` | `0x00` |
| `0x0a` | `0x01` |
| `0x140` | `0x06` |
| `0x280` | `0x07` |

平面 id → 层名（该内核固定编号，两轮完全一致）：

```
59  Cluster0-win0    100 Cluster1-win0   140 Cluster2-win0   228 Cluster3-win0   244 Cluster3-win1
75  Esmart0-win0     116 Esmart1-win0    156 Esmart2-win0    260 Esmart0-win1    276 Esmart0-win2
180 Cluster0-win1    196 Cluster1-win1   212 Cluster2-win1   292 Esmart0-win3    308/324/340 Esmart2-win1/2/3
356/372/388 Esmart1-win1/2/3
```

---

## 三、现象

Kodi 启动进入 4K 播放后，电视**整屏纯绿**；Kodi 的 logo 与 CEC 通知气泡仍清晰可见。

- "气泡可见"是关键分界：GUI 平面在正常刷新，坏的只有视频平面。
- 用户确认"整段都绿，从没正常过"，排除"播放中途变绿"这类时序问题。
- 同片源、同包在 resolute 上画面正常。

---

## 四、取证方法与判据

工具：[`tools/kodi-4k-baseline.sh`](tools/kodi-4k-baseline.sh)。要点是**逐片冷启动**——只有每次重启进程才能复现"解码器创建"与"DRM 平面分配"这两处，而它们正是跨发行版回归最容易出问题的地方。

每支片抽六要素，FAIL 判据硬性五条：

1. `Creating video codec: X` 为空 → 解码器未创建
2. `using decoder …` 不含 `Rockchip MPP` → 掉回软解
3. **GUI 平面与视频平面同属一个 VOP 层** → 平面分层冲突（绿屏直接机制）
4. `kodi.service` 非 `active` → 进程崩溃或卡死
5. `error opening [` 计数 > 0 → 先查 USB 链路再判"不支持"

WARN 记录：MPP 引擎占用、`fps`、`OutputPicture - timeout`、dmabuf 导入失败计数。

同层判定不写死平面 id：运行时从 `/sys/kernel/debug/dri/0/state` 反查 `plane[75]: Esmart0-win0`，剥掉 `-winN` 后缀比层名，因此换内核、换板子都仍然成立。

---

## 五、解码侧：完全正常（已排除）

trixie 绿屏期间的 8 支采样：

| 取证项 | 结果 |
|---|---|
| 视频解码器 | 8/8 `Creating video codec` 命中，且全部 `using decoder Rockchip MPP (…) decoder` |
| MPP 引擎占用 | `av1d` 60–88%，`rkvdec-core` 双核 15–27% |
| 读流错误 `error opening [` | 0 |
| `kodi.service` 状态 | 全部 `active` |
| 平面是否翻页 | 在翻（三次采样平面地址不同，非静止） |

**解码链路本身没有任何问题**，绿屏纯属显示路径。这一点很重要——否则很容易误判成"硬解失败回落软解"或"片源读不出"。

---

## 六、显示侧：根因是平面同层冲突

### 6.1 分配结果对照

| | GUI 平面 | 视频平面 | 判定 |
|---|---|---|---|
| resolute | `id:228` = **Cluster3-win0** | `id:75` = **Esmart0-win0** | 异层，正确 |
| trixie | `id:75` = **Esmart0-win0** | `id:260` = **Esmart0-win1** | **同为 Esmart0 层**，冲突 |

VOP2 的一个 plane（layer）在两个全屏重叠窗口同时使能时不能正确合成。trixie 上 GUI 先占掉 Esmart0-win0，D2P 的视频只剩同层的 Esmart0-win1 可用——于是视频平面挂着一个内容始终为 0 的 NV12/NV15 缓冲，屏幕上就是纯绿。

### 6.2 内核侧证据

trixie（坏）：

```
plane[260]: Esmart0-win1
    format=NV15 little-endian (0x3531564e)
    pitch[0]=4864  offset[1]=10506240   obj size=18911232
```

resolute（好，同一片源）：

```
plane[75]: Esmart0-win0
    crtc=video_port0
    fb=606   format=NV15 little-endian (0x3531564e)
Esmart0-win0: ACTIVE   win_id: 8   zpos: 0
```

### 6.3 两个曾被我误判为异常的项（澄清，避免后续重复踩坑）

- **`pitch[0]=4864` 不是行距算错**。vendor 内核把 DRM `NV15` 定义为 packed 10bit（4 像素 5 字节），3840 宽 → `4800` 字节 → `align64(4800)=4864`；`offset[1] = 4864×2160 = 10506240` 自洽。
- **`imported=no` 不是 prime 导入失败**。该 buffer 由 MPP 自身分配（obj size 18911232 = `4864×2160×1.5` 对齐后），本就不是跨设备导入，`imported` 字段自然为 no。

---

## 七、机制：GUI 平面挑选受 mesa 提供的 modifier 集合支配

resolute 的正常日志（决定性的一行）：

```
CDRMUtils::FindGuiPlane(): Using gui plane [3840x2160] id:228, format:AR24,
        modifier:ARM_BLOCK_SIZE=16x16,MODE=YTR|SPARSE, crtc id:91
```

RK3576 那份报告的第四节已经确立了同一套规则：`FindGuiPlane()` 是**按 GUI surface 能产出的 DRM modifier** 去筛平面的（RK3576 上只有 Cluster0/1 声明 AFBC，所以 GUI 被强制安置到 Cluster0）。

据此推得本次的因果链：

1. GUI 平面的候选集合由 **mesa/GBM 能产出哪些 modifier** 决定，而**不是**由内核上报的平面能力决定——内核两侧完全相同。
2. mesa 26.0.8（resolute）下，候选落到 Cluster3-win0，GUI 让出 Esmart 层，视频正常拿到 Esmart0-win0。
3. mesa 25.0.7-2+deb13u1（trixie）下，候选集合变化，GUI 抢先占了 Esmart0-win0，把视频挤到同层的 Esmart0-win1。

**待补取证**：trixie 侧 `FindGuiPlane()` 打印的 modifier 值本轮没有留档（板子已重刷回 resolute）。这是把第七节的因果链从"高置信推断"升级为"直接证据"的唯一缺口——只需在 trixie 上重跑一次基准，抓这一行即可，命令见第十二节。

---

## 八、备用路径（EGL/GLES）同样不通

将 `videoplayer.useprimerenderer` 置为 1 后（trixie）：

- 视频平面不再被分配（D2P 关闭，符合预期），但日志刷 `CEGLImage::CreateImage - failed to import buffer`，节奏约每 17 ms 一次；
- 伴随 `[GBM] missing support for EGL_KHR_fence_sync and EGL_ANDROID_native_fence_sync`；
- GL 本身可用：OpenGL ES 3.2、`GLES: Maximum texture width: 16384`，`mesa 25.0.7-2+deb13u1`。

即 **MPP 导出的 dmabuf 在该 mesa 上导入不了**，D2P 与 EGL 两条路同时断，所以绿屏无法通过切渲染模式绕过。

对照组（resolute）：同一支片、同样取证窗口，`failed to import buffer` **0 次**、`OutputPicture - timeout` **0 次**、`fps 60.000`。

**操作陷阱（务必记录）**：改 `guisettings.xml` 里的该项时必须**删掉 `default="true"` 属性**，否则 Kodi 视为"用户未改动"而回落到 `appliance.xml` 的默认值 0。我第一次做 EGL 对照时只 sed 了数值、保留了该属性，结果两轮平面分配完全相同——静默空跑，极易误判为"切换无效"。

---

## 九、变量排除矩阵

| 变量 | 是否变化 | 排除依据 |
|---|---|---|
| Kodi 源码 | 变（2 个提交） | 上游 compare `total_commits=2`，全为 PVR 客户端清理，不触碰 DRM/GBM 路径 |
| ffmpeg-rockchip / dav1d / MPP / RGA | 不变 | 组件哈希逐项相同 |
| 片源与读取链路 | 不变 | 同一 USB 盘同一目录；`error opening [` 计数 0 |
| 内核构建 | 不变 | `uname -v` 构建戳逐字符相同，包版本同为 `26.11.0-trunk` |
| DTB / vop2 平面掩码 | 不变 | 平面 id→层名表与 `plane-mask`/`primary-plane` 两组完全一致 |
| Kodi 设置（渲染模式） | 不变 | 两侧均为 `useprimerenderer=0`（D2P 默认） |
| **mesa / libdrm** | **变** | **唯一变量，且同时解释第六节与第八节两处独立故障** |

---

## 十、resolute 侧 106 支基准结果（正常样本留档）

`#### 汇总 2026-12-01 19:16:46 总计=106 失败=0 通过=106` → `#### BASELINE-PASS`

| 取证项 | 分布 |
|---|---|
| 平面分配 | **106 支全部 `gui:228 / video:75 crtc:91`**，零次同层冲突 |
| 硬解命中 | `Rockchip MPP` 106/106；MPP 引擎占用非零 106/106 |
| 编码覆盖 | HEVC 48、AV1 26、H.264 16、VP9 16 |
| 送显格式 | NV15（10bit）77、NV12（8bit）29，modifier 均为 LINEAR |
| 帧率 | 与片源标称一致：60.000×71、59.940×19、29.970×7，另有 50 / 25 / 23.976 / 30 / 29.917 各若干 |
| 异常计数 | `OutputPicture - timeout` **0**、dmabuf 导入失败 **0**、读流错误 **0** |
| 耗时 | 18:31:25 → 19:16:46，45′21″，均 25.7 s/支 |

片源：`/mnt/usb-2T/测试视频/4K` 与 `/mnt/usb-2T/jellyfin-test-videos2/4K` 两个目录（共 106 支，AV1/H.264/HEVC/VP9 四档编码）。

**唯一一次偶发**：中途有一支 `H.264/广告.超清电视.mp4` 采到 `act=failed`；单独复现后完全正常（`gui:228 / video:75`、rkvdec 12.6/12.9%、`active`），在 106 支全量中未复现，判为轮播过程中的偶发，不作为片源缺陷。

---

## 十一、遗留与建议

1. **补抓 trixie 侧 `FindGuiPlane()` 的 modifier 行**——第七节因果链的唯一缺口，代价最低（跑一次 `MAX=3`）。
2. **上游 Kodi 平面挑选的健壮性修复**（根治，需重编）：`CDRMUtils::FindGuiPlane()` / `FindVideoAndGuiPlane()` 应在分配视频平面时**排除 GUI 所在层的其他窗口**，或让 GUI 优先选 Cluster 层、把 YUV 层留给视频。当前实现下，任何使 modifier 候选集合变化的用户态版本都可能退化成绿屏，而不限于 trixie。
3. **发行版适配面**：trixie 腿要交付，需要验证 mesa ≥ 26.x 级别（或 backports）是否修复；在拿到第 1 项证据之前，不要把该腿标注为"可用"。
4. **`kodi.service` 停止后显示 `failed`**（与本问题无关的独立项）：Kodi 收 SIGTERM 后自行以 143 退出，而单元未声明 `SuccessExitStatus=143`。因单元是 `Restart=always`，加该字段只修可观测状态、不改变重启语义，属另案权衡。
5. **基准固化**：`tools/kodi-4k-baseline.sh` 已作为回归入口入库；建议后续每个 deb 包发版前在 resolute 上跑一次全量，并把三行汇总（总计/失败/平面分布）写进发布说明。

---

## 十二、复现方法

板侧以 root 运行（脚本不含任何凭据与主机信息，连接方式由使用者自备）：

```sh
# 全量（约 45 分钟）
bash tools/kodi-4k-baseline.sh

# 快速抽查 3 支，用于补抓 FindGuiPlane 的 modifier
VIDEO_DIRS='/mnt/usb-2T/测试视频/4K' MAX=3 OUT=/tmp/probe.log bash tools/kodi-4k-baseline.sh
grep -m3 'FindGuiPlane' /tmp/probe.log        # 关键：确认 GUI 拿到哪个平面与哪个 modifier

# 若需切 EGL 对照，必须删掉 guisettings.xml 中该行的 default="true" 属性，否则不生效
```

安全纪律：板子 IP、账号、口令一律只作为环境变量临时传给 ssh 封装，不写入仓库文件、脚本内容与长期记忆。
