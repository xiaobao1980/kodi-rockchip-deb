# RK3588 AV1 硬解崩溃：drain 修复方案

> 生成日期：2026-12-04
> 适用：CM3588 / 192.168.60.216，openEuler 24.03，Kodi 22.0-RC2 (Piers) + ffmpeg-rockchip 8.1 + librockchip_mpp 848b885
> 状态：**补丁已生成并通过应用验证；尚未上板实测**（无实测数据，不宣称已修复）

---

## 1. 问题定性（已上板实抓，非推测）

### 1.1 崩溃现象
展厅循环播放中，AV1 4K 片源停止/换片时 Kodi 进程 abort：

```
mpp_buf_slot: Assertion slot->status.has_frame failed at mpp_buf_slot_get_prop:1302
```

历史日志共 121 条同类断言，全部同一行号；另有 6 个完整 slot dump 块。

### 1.2 根因链（slot 表铁证）

| 证据 | 数值 |
|---|---|
| 触发时机 | `deleting video codec` 之后（停播/换片关解码器时） |
| 触发断言 | `clear_slots_impl:781 (!on_used)` / `slot_ops_with_log (can not clr queue_use)` |
| 卡死 slot | slot 1 或 slot 2，`used 1 status 0010000b` |
| decode / display 计数差 | 约 145~157 帧**已解码但未取走** |

结论：调用方关闭解码器时，MPP slot 池里还有约 150 帧没被 `mpp_frame_deinit()` 归还，`clear_slots_impl()` 检测到 slot 仍 `on_used` → 断言 abort。

### 1.3 为什么是"调用方"问题，不是库或内核
- 断言发生在**用户态** `librockchip_mpp`（`mpp/base/mpp_buf_slot.cpp`），非内核驱动。
- 内核 `6.1.172-vendor-rk35xx`、社区 2026-11 mainline V4L2 补丁均与此路径无关。
- 2019 年 Cameron Gutman（ffmpeg-devel 242945）已描述同类断言，原话：*"we can cause MPP to assert if we submit data, but don't actually output a frame before closing our decoding session"* —— 关闭会话前没把帧读出来。

### 1.4 两侧 drain 现状对照
| 路径 | 代码 | 是否 drain |
|---|---|---|
| Kodi `Reset()` | `Drain()` → `receive_frame` 到 EOF → `avcodec_flush_buffers()` | ✅ 已 drain（2019 PR #16855） |
| ffmpeg 正常 EOS | `rkmpp_send_eos()` + `rkmpp_get_frame()` | ✅ 已 drain |
| **ffmpeg `close()` / `flush()`** | 直接 `mpp_reset()` | ❌ **未 drain ← 修复点** |

崩溃走的是第三条：`deleting video codec` → C++ 析构 → `avcodec_free_context()` → `rkmpp_decode_close()` → 裸 reset。

---

## 2. 修复方案

### 2.1 改动内容
补丁：`patches/ffmpeg/rkmpp/8.1/0001-avcodec-rkmppdec-drain-frames-before-reset.patch`

在 `libavcodec/rkmppdec.c`：
1. 新增 `rkmpp_drain_before_reset()`：以**非阻塞**超时循环 `decode_get_frame()`，把 MPP 已解码但未取走的帧逐个 `mpp_frame_deinit()` 归还 slot；上限 512 次防止卡死。
2. `rkmpp_decode_close()` 和 `rkmpp_decode_flush()` 在 `mpp_reset()` 之前调用该 helper。
3. 加前向声明（close 在 helper 定义之前）。

**设计取舍**：
- **不主动发 EOS**：`rkmpp_send_eos()` 内部 `do { decode_put_packet } while (ret != MPP_OK)` 在输入队列满时会忙等，从 close/flush 调用不安全。板上要归还的是"已解码未取走"的帧，非阻塞 `decode_get_frame` 就能取出，无需新 EOS。
- **仅 rkmpp 线**：v4l2requests 走 mainline V4L2，不涉及 MPP slot，不受影响。

### 2.2 补丁验证状态
- ✅ `git apply --check` 通过（对 ffmpeg-rockchip 8.1 分支 `libavcodec/rkmppdec.c`）
- ✅ 应用后输出与预期文件逐字节一致
- ✅ 静态检查：前向声明顺序、括号配对、依赖符号（`MPP_TIMEOUT_NON_BLOCK` / `MPP_SET_OUTPUT_TIMEOUT` / `mpp_frame_deinit` / `decode_get_frame`）均存在
- ⚠️ **尚未编译**：需在构建机跑完整构建验证
- ⚠️ **尚未上板**：修复效果需实机复现验证

### 2.3 构建脚本改动
`build-kodi-rockchip-openeuler.sh` Step 6 新增 `else` 分支（rkmpp 线）：
- 应用 `patches/ffmpeg/rkmpp/8.1/*.patch`
- 幂等保护：`git apply --reverse --check` 判断是否已应用；`git apply --check` 判断能否应用；两者都不行则 die 并提示清理 `$WORK/ffmpeg`
- 回退开关：`SKIP_FFMPEG_PATCH=1` 跳过补丁，回到上游原样

---

## 3. 编译与部署步骤

### 3.1 前置条件
- 构建机：openEuler 24.03 aarch64 原生构建机（参照现有 SOP，如 192.168.60.158/160）
- 当前包与源码树状态已知（`/opt/kodi-rockchip-build/ffmpeg`）
- 板子 216 当前为软解止血态（AV1 走 dav1d）

### 3.2 编译
```bash
# 在构建机
cd <项目目录>

# 首次：若源码树已打过旧补丁，先清理 ffmpeg 目录保证干净基线
# rm -rf /opt/kodi-rockchip-build/ffmpeg

# 全量重建（rkmpp 风味）
FLAVOR=rkmpp BUILD_RPM=yes BUILD_DEB=yes ./build-kodi-rockchip-openeuler.sh 2>&1 | tee /tmp/build-drain.log

# 若需临时回退补丁（不带 drain 的基线包）：
# SKIP_FFMPEG_PATCH=1 FLAVOR=rkmpp ./build-kodi-rockchip-openeuler.sh
```

### 3.3 确认补丁已应用
构建日志应出现：
```
[BUILD]   应用 ffmpeg rkmpp 补丁 0001-avcodec-rkmppdec-drain-frames-before-reset.patch
```
或（源码树复用时）：
```
[BUILD]   [已应用] 0001-...patch，跳过
```

产物解码器门禁仍需全绿：`av1_rkmpp` / `h264_rkmpp` / `hevc_rkmpp` / `vp9_rkmpp`。

### 3.4 部署（分步，可回滚）
1. 先在 216 板**备份当前工作包**（见第 5 节）。
2. 部署新包，但**先不切回硬解**——保持 `useprimedecoder=false` 软解，确认 Kodi 启动正常、无回归。
3. 再切回硬解做验证（第 4 节）。

---

## 4. 验证方案（上板）

### 4.1 切回硬解
停 Kodi 改配置（去 `default="true"` 确保持久）：
```bash
CFG=/root/.kodi/userdata/guisettings.xml
sed -i 's|<setting id="videoplayer.useprimedecoder"[^>]*>[^<]*</setting>|<setting id="videoplayer.useprimedecoder">true</setting>|' "$CFG"
sed -i 's|<setting id="videoplayer.useprimedecoderforhw"[^>]*>[^<]*</setting>|<setting id="videoplayer.useprimedecoderforhw">true</setting>|' "$CFG"
systemctl restart kodi
```

### 4.2 关键验证：停播/换片不再 abort
复现原崩溃时序（播 AV1 后 stop/换片），确认：
- 日志**不再出现** `Assertion slot->status.has_frame failed at mpp_buf_slot_get_prop:1302`
- 日志**不再出现** `clear_slots_impl:781` / `can not clr queue_use`
- Kodi 进程不 abort，`systemctl is-active kodi` 仍 active

```bash
journalctl -f -u kodi | grep -iE 'mpp_buf_slot|Assertion|abort|deleting video codec'
```

### 4.3 回归验证
- H.264 / HEVC / VP9 硬解正常：`CDVDVideoCodecDRMPRIME::Open - using decoder Rockchip MPP ... decoder`
- CPU 占用应较全软解（537%）大幅下降
- 展厅静默模式 / 欢迎图 / 循环续播正常

### 4.4 判定
- **通过**：AV1 反复 stop/换片 N 次无断言、Kodi 不退出、其他编码硬解正常。
- **不通过**：若仍断言，抓完整 `journalctl` 与 slot dump，对比第 1.2 节计数差是否缩小；可能需增大 drain 超时或补 `info_change` 帧处理。

---

## 5. 回滚方案

### 5.1 快速回退补丁（不重编依赖，仅重编 ffmpeg+kodi）
```bash
SKIP_FFMPEG_PATCH=1 FLAVOR=rkmpp BUILD_RPM=yes BUILD_DEB=yes ./build-kodi-rockchip-openeuler.sh
```
但注意：源码树已打补丁，需先 `rm -rf /opt/kodi-rockchip-build/ffmpeg` 保证干净基线。

### 5.2 板上回退（应急，秒级）
不换包，直接切回软解止血（当前已验证稳定态）：
```bash
CFG=/root/.kodi/userdata/guisettings.xml
sed -i 's|<setting id="videoplayer.useprimedecoder"[^>]*>[^<]*</setting>|<setting id="videoplayer.useprimedecoder">false</setting>|' "$CFG"
sed -i 's|<setting id="videoplayer.useprimedecoderforhw"[^>]*>[^<]*</setting>|<setting id="videoplayer.useprimedecoderforhw">false</setting>|' "$CFG"
systemctl restart kodi
```

### 5.3 包级回退
部署构建前的 RPM/DEB 备份（部署前先 `cp` 保留旧包），`rpm -Uvh --oldpackage` 或 `dpkg -i` 旧包。

---

## 6. 风险与待确认

| 项 | 说明 |
|---|---|
| 未编译验证 | 补丁只做了 apply + 静态检查，ffmpeg 8.1 全量编译要在构建机跑 |
| 未上板验证 | 修复效果需实机复现确认，当前不宣称已修复 |
| 512 次上限 | 若某片源待归还帧 >512，可能残留；按 slot 表 ~150 帧，余量充足 |
| info_change / EOS 帧 | helper 用非阻塞取帧并直接 deinit，不解析帧类型；若 MPP 在 EOS 态仍吐 info_change 帧，循环会一直取到 EAGAIN 为止，逻辑仍成立 |
| 展厅片源构成 | AV1 占比若高，软解 dav1d 4K 有性能压力；drain 修好后可恢复硬解 |

---

## 7. 相关文件
- 补丁：`patches/ffmpeg/rkmpp/8.1/0001-avcodec-rkmppdec-drain-frames-before-reset.patch`
- 构建脚本：`build-kodi-rockchip-openeuler.sh`（Step 6 rkmpp 分支）
- 工作日志：`.workbuddy/memory/2026-12-04.md`
- 上板日志（216）：`/tmp/jdump.log`、`/tmp/mpp_capture_run.log`、`/tmp/mpp_dump_blocks.sh`
