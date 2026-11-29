#import "XRLUnreadModel.h"

@implementation XRLUnreadModel {
    NSMutableDictionary<NSString *, NSMutableOrderedSet<NSString *> *> *_byBundle;
    NSMutableArray<NSString *> *_order;
    NSMutableDictionary<NSString *, NSMutableSet<NSString *> *> *_read;
}

- (instancetype)init {
    if ((self = [super init])) {
        _byBundle = [NSMutableDictionary dictionary];
        _order = [NSMutableArray array];
        _read = [NSMutableDictionary dictionary];
    }
    return self;
}

- (NSArray<NSString *> *)activeBundles {
    return [_order copy];
}

- (BOOL)hasUnread {
    return _order.count > 0;
}

- (NSUInteger)countForBundle:(NSString *)bundleID {
    return bundleID ? _byBundle[bundleID].count : 0;
}

// 新通知到达：该 App 移到队尾（最近）。同一条通知重复到达（系统更新通知内容）不改顺序
- (BOOL)addNotification:(NSString *)notificationID bundle:(NSString *)bundleID {
    if (!bundleID.length || !notificationID.length) return NO;
    if ([_read[bundleID] containsObject:notificationID]) return NO;
    NSArray *before = [_order copy];
    NSMutableOrderedSet *set = _byBundle[bundleID];
    if (!set) {
        set = [NSMutableOrderedSet orderedSet];
        _byBundle[bundleID] = set;
    }
    if ([set containsObject:notificationID]) return NO;
    [set addObject:notificationID];
    [_order removeObject:bundleID];
    [_order addObject:bundleID];
    return ![before isEqualToArray:_order];
}

- (BOOL)removeNotification:(NSString *)notificationID bundle:(NSString *)bundleID {
    if (!bundleID.length || !notificationID.length) return NO;
    NSMutableSet *read = _read[bundleID];
    [read removeObject:notificationID];
    if (read && !read.count) [_read removeObjectForKey:bundleID];
    NSMutableOrderedSet *set = _byBundle[bundleID];
    if (![set containsObject:notificationID]) return NO;
    [set removeObject:notificationID];
    if (set.count) return NO;
    [_byBundle removeObjectForKey:bundleID];
    [_order removeObject:bundleID];
    return YES;
}

- (BOOL)clearBundle:(NSString *)bundleID {
    if (!bundleID.length || !_byBundle[bundleID]) return NO;
    [_byBundle removeObjectForKey:bundleID];
    [_order removeObject:bundleID];
    return YES;
}

- (BOOL)markBundleRead:(NSString *)bundleID {
    NSMutableOrderedSet *set = bundleID.length ? _byBundle[bundleID] : nil;
    if (!set) return NO;
    NSMutableSet *read = _read[bundleID];
    if (!read) {
        read = [NSMutableSet set];
        _read[bundleID] = read;
    }
    [read addObjectsFromArray:set.array];
    return [self clearBundle:bundleID];
}

- (NSDictionary<NSString *, NSArray<NSString *> *> *)readSnapshot {
    NSMutableDictionary *d = [NSMutableDictionary dictionary];
    [_read enumerateKeysAndObjectsUsingBlock:^(NSString *b, NSMutableSet *ids, BOOL *stop) {
        d[b] = [ids.allObjects sortedArrayUsingSelector:@selector(compare:)];
    }];
    return d;
}

- (void)restoreRead:(NSDictionary *)snapshot {
    if (![snapshot isKindOfClass:[NSDictionary class]]) return;
    [snapshot enumerateKeysAndObjectsUsingBlock:^(id b, id ids, BOOL *stop) {
        if (![b isKindOfClass:[NSString class]] || ![ids isKindOfClass:[NSArray class]]) return;
        NSMutableSet *read = self->_read[b] ?: [NSMutableSet set];
        for (id n in ids) if ([n isKindOfClass:[NSString class]]) [read addObject:n];
        if (read.count) self->_read[b] = read;
    }];
}

- (BOOL)clearAll {
    if (!_order.count) return NO;
    [_byBundle removeAllObjects];
    [_order removeAllObjects];
    return YES;
}

@end
