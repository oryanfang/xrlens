// 电池（公开 API，事件驱动）：UIDevice 电池状态 / 电量变化通知。只在 SpringBoard 里开监听
#import "XRLCommon.h"
#import "XRLLampController.h"
#include <fcntl.h>

#if XRL_DEBUG
// 调试版：假电量。文件内容是 0–1 的小数，存在时代替真实电量；删掉恢复
//   ssh root@iphone.local 'echo 0.15 > /rootfs/var/mobile/Library/Caches/com.xyrith.xrlens.fake-battery'
#define XRL_FAKE_BATTERY @"/var/mobile/Library/Caches/com.xyrith.xrlens.fake-battery"
#include <dlfcn.h>
// 电池芯片的剩余容量（mAh），比 1% 精确。IOKit 在 iOS 上是私有框架，用 dlsym 取函数，取不到返回 -1
static long XRLRawCapacity(long *maxOut) {
    static void *iokit;
    if (!iokit) iokit = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_LAZY);
    CFMutableDictionaryRef (*match)(const char *) = dlsym(iokit, "IOServiceMatching");
    unsigned int (*get)(unsigned int, CFDictionaryRef) = dlsym(iokit, "IOServiceGetMatchingService");
    CFTypeRef (*prop)(unsigned int, CFStringRef, CFAllocatorRef, unsigned int) = dlsym(iokit, "IORegistryEntryCreateCFProperty");
    int (*release)(unsigned int) = dlsym(iokit, "IOObjectRelease");
    if (!match || !get || !prop || !release) return -1;
    unsigned int svc = get(0, match("AppleSmartBattery"));
    if (!svc) return -1;
    long cur = -1;
    CFTypeRef v = prop(svc, CFSTR("AppleRawCurrentCapacity"), kCFAllocatorDefault, 0);
    if (v) { cur = [(__bridge NSNumber *)v longValue]; CFRelease(v); }
    CFTypeRef m = prop(svc, CFSTR("AppleRawMaxCapacity"), kCFAllocatorDefault, 0);
    if (m) { if (maxOut) *maxOut = [(__bridge NSNumber *)m longValue]; CFRelease(m); }
    release(svc);
    return cur;
}

void XRLBatteryLog(NSString *event) {
    static NSDateFormatter *fmt;
    if (!fmt) { fmt = [NSDateFormatter new]; fmt.dateFormat = @"yyyy-MM-dd HH:mm:ss"; }
    UIDevice *d = UIDevice.currentDevice;
    long max = -1, raw = XRLRawCapacity(&max);
    BOOL plugged = d.batteryState == UIDeviceBatteryStateCharging || d.batteryState == UIDeviceBatteryStateFull;
    NSString *line = [NSString stringWithFormat:@"%@ %@ level=%.0f%% raw=%ld/%ld plugged=%d %@", [fmt stringFromDate:[NSDate date]], event,
                      d.batteryLevel * 100, raw, max, plugged, [[XRLLampController shared] batteryLogState]];
    XRLAppendLine(XRL_BATTERY_LOG_FILE, line);
}
#endif

static void XRLBatteryChanged(void) {
    UIDevice *d = UIDevice.currentDevice;
    UIDeviceBatteryState st = d.batteryState;
    BOOL plugged = st == UIDeviceBatteryStateCharging || st == UIDeviceBatteryStateFull;
    float level = d.batteryLevel;
#if XRL_DEBUG
    NSString *fake = [NSString stringWithContentsOfFile:XRL_FAKE_BATTERY encoding:NSUTF8StringEncoding error:nil];
    if (fake.length) level = fake.floatValue;
#endif
    [[XRLLampController shared] setBatteryPlugged:plugged full:st == UIDeviceBatteryStateFull level:level];
#if XRL_DEBUG
    static float lastLogged = -2;
    static int lastPlugged = -1;
    if (fabsf(d.batteryLevel - lastLogged) >= 0.005f || plugged != lastPlugged) {
        lastLogged = d.batteryLevel;
        lastPlugged = plugged;
        XRLBatteryLog(@"level");
    }
#endif
}

#if XRL_DEBUG
static void XRLWatchFakeBattery(void) {
    static dispatch_source_t source;
    int fd = open("/var/mobile/Library/Caches", O_EVTONLY);
    if (fd < 0) return;
    source = dispatch_source_create(DISPATCH_SOURCE_TYPE_VNODE, fd, DISPATCH_VNODE_WRITE, dispatch_get_main_queue());
    dispatch_source_set_event_handler(source, ^{ XRLBatteryChanged(); });
    dispatch_source_set_cancel_handler(source, ^{ close(fd); });
    dispatch_resume(source);
}
#endif

__attribute__((constructor)) static void XRLBatteryInit(void) {
    if (![NSBundle.mainBundle.bundleIdentifier isEqualToString:@"com.apple.springboard"]) return;
    [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidFinishLaunchingNotification object:nil
                                                     queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *n) {
        UIDevice.currentDevice.batteryMonitoringEnabled = YES;
        for (NSNotificationName name in @[UIDeviceBatteryStateDidChangeNotification, UIDeviceBatteryLevelDidChangeNotification]) {
            [NSNotificationCenter.defaultCenter addObserverForName:name object:nil queue:NSOperationQueue.mainQueue
                                                        usingBlock:^(NSNotification *note) { XRLBatteryChanged(); }];
        }
        XRLBatteryChanged();
#if XRL_DEBUG
        XRLWatchFakeBattery();
#endif
    }];
}
