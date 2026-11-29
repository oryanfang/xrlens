// 调试日志：只在调试版（XRL_DEBUG=1）写文件，正式版为空操作。
// 手机上的路径：/var/mobile/Library/Caches/com.xyrith.xrlens.log（roothide 下 SSH 查看要加 /rootfs 前缀）
#pragma once
#import <Foundation/Foundation.h>

#define XRL_DEBUG_FILE @"/var/mobile/Library/Caches/com.xyrith.xrlens.log"

#if XRL_DEBUG
void XRLDebugLog(NSString *format, ...) NS_FORMAT_FUNCTION(1, 2);
// 耗电测试：电量每变 1%、亮 / 熄屏时写一行到 com.xyrith.xrlens.battery.log（不自动清空），带电池芯片的剩余容量 mAh
#define XRL_BATTERY_LOG_FILE @"/var/mobile/Library/Caches/com.xyrith.xrlens.battery.log"
void XRLBatteryLog(NSString *event);
#else
// 参数照样参与编译检查（只在日志里用的变量不会报「没用上」），但永远不执行，编译器会整段删掉
#define XRLDebugLog(...) do { if (0) NSLog(__VA_ARGS__); } while (0)
static inline void XRLBatteryLog(NSString *event) {}
#endif

#if XRL_DEBUG || XRL_PROBE
// 写到任意文件（调试版 / 探针版用，正式版没有）
void XRLAppendLine(NSString *path, NSString *line);
#endif
