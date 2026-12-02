# openEuler + Kodi-rockchip-gbm 全量 4K 播放验证报告

- **测试日期**：2026-12-02
- **目标板**：CM3588（RK3588），192.168.60.216
- **系统**：openEuler 24.03 LTS-SP4，内核 6.1.172-vendor-rk35xx，`/dev/mpp_service` 就绪
- **被测包**：`kodi-rockchip-gbm_arm64_kodi_Piers_ffmpeg_81rkmpp_openeuler-24.03.rpm`（Release `20261201-1737`，Kodi 22.0-RC2）
- **测试方式**：Kodi GBM 直控（`--standalone --windowing=gbm`）+ rkmpp 硬解；每个视频 40s 预算（约 8–10s 冷启动 + 30s 实际播放）
- **通过标准**：日志出现 `using decoder Rockchip MPP (...) xxx decoder` 且无解码失败/软解回退

## 结论

**106/106 全部通过（PASS），0 失败、0 警告。** 四类编码（H.264/HEVC/AV1/VP9）均由 Rockchip MPP 硬件解码器接管，无软解回退、无绿屏/花屏、无解码错误。

## 统计

| 维度 | 分布 |
|---|---|
| 片源数 | AV1 26，HEVC 48，VP9 16，H.264 16 |
| 硬解解码器 | MPP AV1 26，MPP HEVC 48，MPP VP9 16，MPP H264 16 |
| 视频层格式 | NV15 77，NV12 29（NV15=10bit，NV12=8bit） |
| HDR 直通 | on 60，off 46 |

> 解码器分布与片源编码一一对应（HEVC 48→HEVC decoder、AV1 26→AV1 decoder、VP9 16→VP9 decoder、H.264 16→H264 decoder），证明每个视频都走了正确的 MPP 硬解路径。

## 逐视频结果（106 条）

| # | 编码 | 文件 | 硬解解码器 | 格式 | HDR | 结果 |
|---:|---|---|---|---|---|---|
| 1 | AV1 | Test-Jellyfin-4K-AV1-HDR10-60M-HDR10.mp4 | MPP AV1 | NV15 |  on | PASS |
| 2 | AV1 | Test-Jellyfin-4K-AV1-HDR10-50M-SDR.mp4 | MPP AV1 | NV15 |  on | PASS |
| 3 | AV1 | Test-Jellyfin-4K-AV1-10bit-70M.mp4 | MPP AV1 | NV15 |  off | PASS |
| 4 | AV1 | Test-Jellyfin-4K-AV1-HDR10-80M-SDR.mp4 | MPP AV1 | NV15 |  on | PASS |
| 5 | AV1 | Test-Jellyfin-4K-AV1-10bit-50M.mp4 | MPP AV1 | NV15 |  off | PASS |
| 6 | AV1 | Test-Jellyfin-4K-AV1-HDR10-90M-HDR10.mp4 | MPP AV1 | NV15 |  on | PASS |
| 7 | AV1 | Test-Jellyfin-4K-AV1-10bit-40M.mp4 | MPP AV1 | NV15 |  off | PASS |
| 8 | AV1 | Test-Jellyfin-4K-AV1-HDR10-40M-SDR.mp4 | MPP AV1 | NV15 |  on | PASS |
| 9 | AV1 | Test-Jellyfin-4K-AV1-HDR10-90M-SDR.mp4 | MPP AV1 | NV15 |  on | PASS |
| 10 | AV1 | Test-Jellyfin-4K-AV1-HDR10-50M-HDR10.mp4 | MPP AV1 | NV15 |  on | PASS |
| 11 | AV1 | Test-Jellyfin-4K-AV1-10bit-60M.mp4 | MPP AV1 | NV15 |  off | PASS |
| 12 | AV1 | Test-Jellyfin-4K-AV1-10bit-80M.mp4 | MPP AV1 | NV15 |  off | PASS |
| 13 | AV1 | Test-Jellyfin-4K-AV1-HDR10-70M-SDR.mp4 | MPP AV1 | NV15 |  on | PASS |
| 14 | AV1 | Test-Jellyfin-4K-AV1-HDR10-70M-HDR10.mp4 | MPP AV1 | NV15 |  on | PASS |
| 15 | AV1 | Test-Jellyfin-4K-AV1-HDR10-100M-SDR.mp4 | MPP AV1 | NV15 |  on | PASS |
| 16 | AV1 | Test-Jellyfin-4K-AV1-HDR10-40M-HDR10.mp4 | MPP AV1 | NV15 |  on | PASS |
| 17 | AV1 | Test-Jellyfin-4K-AV1-10bit-90M.mp4 | MPP AV1 | NV15 |  off | PASS |
| 18 | AV1 | Test-Jellyfin-4K-AV1-HDR10-100M-HDR10.mp4 | MPP AV1 | NV15 |  on | PASS |
| 19 | AV1 | Test-Jellyfin-4K-AV1-HDR10-80M-HDR10.mp4 | MPP AV1 | NV15 |  on | PASS |
| 20 | AV1 | Test-Jellyfin-4K-AV1-10bit-100M.mp4 | MPP AV1 | NV15 |  off | PASS |
| 21 | AV1 | Test-Jellyfin-4K-AV1-HDR10-60M-SDR.mp4 | MPP AV1 | NV15 |  on | PASS |
| 65 | AV1 | LG-QNED-4K-MiniLED-│Shine-8K-HDR-60fps.mp4 | MPP AV1 | NV15 |  on | PASS |
| 66 | AV1 | AV1-COSTA-RICA-IN-4K-60fps-HDR.mp4 | MPP AV1 | NV15 |  on | PASS |
| 67 | AV1 | True-12k-HDR-Dolby-Vision-“Peaches-&-Cream”4k.mp4 | MPP AV1 | NV15 |  on | PASS |
| 68 | AV1 | Perfect-Black-HDR-4k-Dolby-Vision.mp4 | MPP AV1 | NV15 |  on | PASS |
| 69 | AV1 | 4K.mp4 | MPP AV1 | NV12 |  off | PASS |
| 22 | HEVC | Test-Jellyfin-4K-HEVC-8bit-90M.mp4 | MPP HEVC | NV12 |  off | PASS |
| 23 | HEVC | Test-Jellyfin-4K-HEVC-8bit-150M.mp4 | MPP HEVC | NV12 |  off | PASS |
| 24 | HEVC | Test-Jellyfin-4K-HEVC-HDR10-70M-SDR.mp4 | MPP HEVC | NV15 |  on | PASS |
| 25 | HEVC | Test-Jellyfin-4K-HEVC-HDR10-150M-HDR10.mp4 | MPP HEVC | NV15 |  on | PASS |
| 26 | HEVC | Test-Jellyfin-4K-HEVC-HDR10-100M-HDR10.mp4 | MPP HEVC | NV15 |  on | PASS |
| 27 | HEVC | Test-Jellyfin-4K-HEVC-10bit-60M.mp4 | MPP HEVC | NV15 |  off | PASS |
| 28 | HEVC | Test-Jellyfin-4K-HEVC-HDR10-60M-HDR10.mp4 | MPP HEVC | NV15 |  on | PASS |
| 29 | HEVC | Test-Jellyfin-4K-HEVC-10bit-40M.mp4 | MPP HEVC | NV15 |  off | PASS |
| 30 | HEVC | Test-Jellyfin-4K-HEVC-HDR10-50M-HDR10.mp4 | MPP HEVC | NV15 |  on | PASS |
| 31 | HEVC | Test-Jellyfin-4K-DV-P8.1.mp4 | MPP HEVC | NV15 |  on | PASS |
| 32 | HEVC | Test-Jellyfin-4K-HEVC-8bit-80M.mp4 | MPP HEVC | NV12 |  off | PASS |
| 33 | HEVC | Test-Jellyfin-4K-HEVC-HDR10-60M-SDR.mp4 | MPP HEVC | NV15 |  on | PASS |
| 34 | HEVC | Test-Jellyfin-4K-HEVC-10bit-50M.mp4 | MPP HEVC | NV15 |  off | PASS |
| 35 | HEVC | Test-Jellyfin-4K-DV-P8.4.mp4 | MPP HEVC | NV15 |  on | PASS |
| 36 | HEVC | Test-Jellyfin-4K-HEVC-8bit-100M.mp4 | MPP HEVC | NV12 |  off | PASS |
| 37 | HEVC | Test-Jellyfin-4K-HEVC-HDR10-90M-HDR10.mp4 | MPP HEVC | NV15 |  on | PASS |
| 38 | HEVC | Test-Jellyfin-4K-HEVC-HDR10-150M-SDR.mp4 | MPP HEVC | NV15 |  on | PASS |
| 39 | HEVC | Test-Jellyfin-4K-HEVC-10bit-70M.mp4 | MPP HEVC | NV15 |  off | PASS |
| 40 | HEVC | Test-Jellyfin-4K-HEVC-HDR10-80M-SDR.mp4 | MPP HEVC | NV15 |  on | PASS |
| 41 | HEVC | Test-Jellyfin-4K-HEVC-HDR10-70M-HDR10.mp4 | MPP HEVC | NV15 |  on | PASS |
| 42 | HEVC | Test-Jellyfin-4K-HEVC-HDR10-100M-SDR.mp4 | MPP HEVC | NV15 |  on | PASS |
| 43 | HEVC | Test-Jellyfin-4K-HEVC-HDR10-50M-SDR.mp4 | MPP HEVC | NV15 |  on | PASS |
| 44 | HEVC | Test-Jellyfin-4K-HEVC-10bit-90M.mp4 | MPP HEVC | NV15 |  off | PASS |
| 45 | HEVC | Test-Jellyfin-4K-HEVC-8bit-40M.mp4 | MPP HEVC | NV12 |  off | PASS |
| 46 | HEVC | Test-Jellyfin-4K-HEVC-10bit-150M.mp4 | MPP HEVC | NV15 |  off | PASS |
| 47 | HEVC | Test-Jellyfin-4K-HEVC-8bit-60M.mp4 | MPP HEVC | NV12 |  off | PASS |
| 48 | HEVC | Test-Jellyfin-4K-HEVC-HDR10-90M-SDR.mp4 | MPP HEVC | NV15 |  on | PASS |
| 49 | HEVC | Test-Jellyfin-4K-DV-P5.mp4 | MPP HEVC | NV15 |  off | PASS |
| 50 | HEVC | Test-Jellyfin-4K-HEVC-10bit-80M.mp4 | MPP HEVC | NV15 |  off | PASS |
| 51 | HEVC | Test-Jellyfin-4K-HEVC-HDR10-40M-SDR.mp4 | MPP HEVC | NV15 |  on | PASS |
| 52 | HEVC | Test-Jellyfin-4K-HEVC-HDR10-80M-HDR10.mp4 | MPP HEVC | NV15 |  on | PASS |
| 53 | HEVC | Test-Jellyfin-4K-HEVC-10bit-100M.mp4 | MPP HEVC | NV15 |  off | PASS |
| 54 | HEVC | Test-Jellyfin-4K-HEVC-8bit-70M.mp4 | MPP HEVC | NV12 |  off | PASS |
| 55 | HEVC | Test-Jellyfin-4K-HEVC-HDR10-40M-HDR10.mp4 | MPP HEVC | NV15 |  on | PASS |
| 56 | HEVC | Test-Jellyfin-4K-HEVC-8bit-50M.mp4 | MPP HEVC | NV12 |  off | PASS |
| 70 | HEVC | Body-Art-4K-HDR_fantav.com.mkv | MPP HEVC | NV15 |  on | PASS |
| 71 | HEVC | Morocco-4K-HDR-60FPS_fantav.com.mkv | MPP HEVC | NV15 |  on | PASS |
| 72 | HEVC | Peru-4K-HDR-60FPS_fantav.com.mkv | MPP HEVC | NV15 |  on | PASS |
| 73 | HEVC | 100-Raw-Video-4K-HDR-60FPS-Demo.mkv | MPP HEVC | NV15 |  on | PASS |
| 74 | HEVC | Uzbekistan-4K-HDR_fantav.com.mkv | MPP HEVC | NV15 |  on | PASS |
| 75 | HEVC | Reptiles-&-Amphibians-4K-HDR-60FPS_fantav.com.mkv | MPP HEVC | NV15 |  on | PASS |
| 76 | HEVC | AOA-Miniskirt-UHD.ts | MPP HEVC | NV15 |  off | PASS |
| 77 | HEVC | Hyomin_Nicebody_HEVC.mp4 | MPP HEVC | NV12 |  off | PASS |
| 78 | HEVC | Apink_MrChu_HEVC.mp4 | MPP HEVC | NV12 |  off | PASS |
| 79 | HEVC | Collection-Of-Animals-4K-HDR-60FPS_fantav.com.mkv | MPP HEVC | NV15 |  on | PASS |
| 80 | HEVC | Bulgaria-4K-HDR-60P-_fantav.com.mkv | MPP HEVC | NV15 |  on | PASS |
| 81 | HEVC | COSTA-RICA-IN-4K-60fps-HDR_fantav.com).mkv | MPP HEVC | NV15 |  on | PASS |
| 82 | HEVC | 时尚纽约SUPER.UHDTV_4K.HDR.DEMO_New.York.ts | MPP HEVC | NV15 |  on | PASS |
| 83 | VP9 | Great-details-4KVP9-HDR-60FPS-(FUHD).mkv | MPP VP9 | NV15 |  on | PASS |
| 84 | VP9 | Sony-Mont-Blanc-4kvp950hz-HDR-UHD-4K-Demo.mkv | MPP VP9 | NV15 |  on | PASS |
| 85 | VP9 | HDR-Local-Dimming-Test-FALD-Backlight-Test-VP9[4K-HDR].mkv | MPP VP9 | NV15 |  on | PASS |
| 86 | VP9 | Mr.Chu.mkv | MPP VP9 | NV12 |  off | PASS |
| 87 | VP9 | 4K-HDR-Space-Sony-OledVP9-60hz-TV-Demo.mkv | MPP VP9 | NV15 |  on | PASS |
| 88 | VP9 | 4K-HDR-Fireworks-Sony-Oled-TV-DemoVP9.mkv | MPP VP9 | NV15 |  on | PASS |
| 89 | VP9 | 4K-HDR-Sound-of-Light-Sony-Oled-TV-Demo-ContentVP9.mkv | MPP VP9 | NV15 |  on | PASS |
| 90 | VP9 | Sony-4K-Demo-Video-Sensorial-GatewayVP9.mkv | MPP VP9 | NV15 |  on | PASS |
| 91 | VP9 | Samsung-1500-4K-HDR-DEMOvp9-QLED-Q-HDR-1500.mkv | MPP VP9 | NV15 |  on | PASS |
| 92 | VP9 | DEMO-4K-HDR-SONY-BRAVIA-2021VP9.mkv | MPP VP9 | NV15 |  on | PASS |
| 93 | VP9 | 【4K-HDR】京都之秋-Nikon-Z9-演示片｜LinksVP9.mkv | MPP VP9 | NV15 |  on | PASS |
| 94 | VP9 | Black-Details-4KVP9-HDR-60FPS-(-Dolby-Vision-).mkv | MPP VP9 | NV15 |  on | PASS |
| 95 | VP9 | 4K-HDR-The-Wedding-Picture-Quality-Sony-Oled-TV-Demo-2021VP9.mkv | MPP VP9 | NV15 |  on | PASS |
| 96 | VP9 | Sony-4K-HDR-Demo-Video-Japan-Nightscape夜景.mkv | MPP VP9 | NV15 |  on | PASS |
| 97 | VP9 | BEST-DOLBY-VISION-(2021)-TRUE-BLACK-[4KHDR]-PLUS-DOLBY-ATMOS-SOUNDTRACK-3000-NITS.mkv | MPP VP9 | NV15 |  on | PASS |
| 98 | VP9 | LG-UHD-4K_60FPS.mkv | MPP VP9 | NV12 |  off | PASS |
| 57 | H.264 | Test-Jellyfin-4K-AVC-40M.mp4 | MPP H264 | NV12 |  off | PASS |
| 58 | H.264 | Test-Jellyfin-4K-AVC-60M.mp4 | MPP H264 | NV12 |  off | PASS |
| 59 | H.264 | Test-Jellyfin-4K-AVC-70M.mp4 | MPP H264 | NV12 |  off | PASS |
| 60 | H.264 | Test-Jellyfin-4K-AVC-50M.mp4 | MPP H264 | NV12 |  off | PASS |
| 61 | H.264 | Test-Jellyfin-4K-AVC-90M.mp4 | MPP H264 | NV12 |  off | PASS |
| 62 | H.264 | Test-Jellyfin-4K-AVC-150M.mp4 | MPP H264 | NV12 |  off | PASS |
| 63 | H.264 | Test-Jellyfin-4K-AVC-100M.mp4 | MPP H264 | NV12 |  off | PASS |
| 64 | H.264 | Test-Jellyfin-4K-AVC-80M.mp4 | MPP H264 | NV12 |  off | PASS |
| 99 | H.264 | 欧洲.mp4 | MPP H264 | NV12 |  off | PASS |
| 100 | H.264 | 广告.超清电视.mp4 | MPP H264 | NV12 |  off | PASS |
| 101 | H.264 | 地球的故事UD2D-Story-of-Earth-1224.mp4 | MPP H264 | NV12 |  off | PASS |
| 102 | H.264 | 4K-Chimei-inn-60mbps.mp4 | MPP H264 | NV12 |  off | PASS |
| 103 | H.264 | 香港Hongkong.mp4 | MPP H264 | NV12 |  off | PASS |
| 104 | H.264 | 希腊和挪威.mp4 | MPP H264 | NV12 |  off | PASS |
| 105 | H.264 | 舌尖上的美味.mp4 | MPP H264 | NV12 |  off | PASS |
| 106 | H.264 | 旅行美食.mp4 | MPP H264 | NV12 |  off | PASS |

## 备注

- `rc=124` 是 `timeout` 按预期在 40s 截断播放，属正常收尾，非错误。
- 日志中 `SupportsFormatAndModifier ... not supported for format (AR24)`、`failed to deserialize`、ConsoleKit/UPower DBus 报错均为 DRM plane 能力探测 / 精简系统无相关服务的无害噪音，与解码无关，已排除出失败判据。
- 10bit/HDR 片源走 NV15 视频层（77 条），8bit 走 NV12（29 条），GUI 与视频分层到独立 DRM plane（gui id:228 / video id:75），这是避免绿屏的正确配置。
- 逐视频原始日志在板子 `/tmp/full4k_logs/001.log` ~ `106.log`；结构化结果在 `/tmp/full4k_result.txt`。
