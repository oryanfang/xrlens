# 构建

需要 `~/theos-roothide`（Makefile 里强制指定，不用环境变量里的 `$THEOS`）和 `gmake`。

```bash
gmake package                    # 调试版 deb（写调试日志）
gmake package FINALPACKAGE=1     # 正式版
gmake package install            # 装到手机：先在 local.mk 写 THEOS_DEVICE_IP = <手机地址>
gmake test                       # Mac 上跑 Shared 的单元测试（同 sh tests/run.sh）
python3 Prefs/make_plists.py     # 改设置页后重新生成 plist 和中英文字符串
```

日志（调试版）：`/var/mobile/Library/Caches/com.xyrith.xrlens.log`，roothide 下 SSH 查看加 `/rootfs` 前缀。

目录：

- `Tweak/`：SpringBoard 里的部分（各 `.x` 是 hook，`XRLLampController` 统一裁决和驱动灯）
- `Prefs/`：设置页（plist 由 `make_plists.py` 生成，别手改）
- `Shared/`：两边共用的纯逻辑（颜色、偏好、未读模型、裁决、动画计划），`tests/` 在 Mac 上测它们
- `docs/`：截图、图标和预览图的生成脚本
