#import "XRLDebug.h"

#if XRL_DEBUG || XRL_PROBE
static dispatch_queue_t XRLLogQueue(void) {
    static dispatch_queue_t q;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ q = dispatch_queue_create("com.xyrith.xrlens.log", DISPATCH_QUEUE_SERIAL); });
    return q;
}

void XRLAppendLine(NSString *path, NSString *line) {
    NSData *data = [[line stringByAppendingString:@"\n"] dataUsingEncoding:NSUTF8StringEncoding];
    dispatch_async(XRLLogQueue(), ^{
        NSFileHandle *h = [NSFileHandle fileHandleForWritingAtPath:path];
        if (!h) {
            [data writeToFile:path atomically:NO];
            return;
        }
        [h seekToEndOfFile];
        [h writeData:data];
        [h closeFile];
    });
}
#endif

#if XRL_DEBUG
// 加载时不清空，只在文件超过 256 KB 时挪成 .1，再写一条分隔线。优先级 101：比 Logos 的 %ctor 先跑，分隔线在各模块启动日志之前
__attribute__((constructor(101))) static void XRLDebugTrimAtLoad(void) {
    if (![NSBundle.mainBundle.bundleIdentifier isEqualToString:@"com.apple.springboard"]) return;
    NSDictionary *attrs = [NSFileManager.defaultManager attributesOfItemAtPath:XRL_DEBUG_FILE error:nil];
    if (attrs.fileSize > 256 * 1024) {
        // 不直接删：挪成 .1 留一份，重启前发生了什么还能查
        NSString *old = [XRL_DEBUG_FILE stringByAppendingString:@".1"];
        [NSFileManager.defaultManager removeItemAtPath:old error:nil];
        [NSFileManager.defaultManager moveItemAtPath:XRL_DEBUG_FILE toPath:old error:nil];
    }
    XRLDebugLog(@"==== SpringBoard load ====");
}

void XRLDebugLog(NSString *format, ...) {
    va_list args;
    va_start(args, format);
    NSString *msg = [[NSString alloc] initWithFormat:format arguments:args];
    va_end(args);
    static NSDateFormatter *fmt;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ fmt = [NSDateFormatter new]; fmt.dateFormat = @"HH:mm:ss.SSS"; });
    NSString *time;
    @synchronized (fmt) { time = [fmt stringFromDate:[NSDate date]]; }
    XRLAppendLine(XRL_DEBUG_FILE, [NSString stringWithFormat:@"%@ %@", time, msg]);
}
#endif
