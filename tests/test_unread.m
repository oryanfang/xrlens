#import "XRLTest.h"
#import "XRLUnreadModel.h"

void test_unread(void) {
    XRLUnreadModel *m = [XRLUnreadModel new];
    XRLExpect(!m.hasUnread);
    XRLExpect([m addNotification:@"n1" bundle:@"A"]);
    XRLExpect(![m addNotification:@"n1" bundle:@"A"], "重复到达不算变化");
    XRLExpect(![m addNotification:@"n2" bundle:@"A"], "同一 App 第二条且已在队尾，顺序不变");
    XRLExpect([m addNotification:@"n1" bundle:@"B"]);
    XRLExpect([m.activeBundles isEqualToArray:(@[@"A", @"B"])]);
    XRLExpect([m addNotification:@"n3" bundle:@"A"], "A 来新通知移到队尾");
    XRLExpect([m.activeBundles isEqualToArray:(@[@"B", @"A"])]);
    XRLExpect([m countForBundle:@"A"] == 3);

    XRLExpect(![m removeNotification:@"n1" bundle:@"A"], "A 还剩两条");
    XRLExpect(![m removeNotification:@"zzz" bundle:@"A"]);
    XRLExpect(![m removeNotification:@"n2" bundle:@"A"]);
    XRLExpect([m removeNotification:@"n3" bundle:@"A"], "A 清空");
    XRLExpect([m.activeBundles isEqualToArray:(@[@"B"])]);

    XRLExpect(![m clearBundle:@"A"]);
    XRLExpect([m clearBundle:@"B"]);
    XRLExpect(!m.hasUnread);
    XRLExpect(![m clearAll]);

    XRLExpect(![m addNotification:nil bundle:@"A"]);
    XRLExpect(![m addNotification:@"x" bundle:@""]);
    [m addNotification:@"x" bundle:@"C"];
    XRLExpect([m clearAll]);
    XRLExpect(m.activeBundles.count == 0);

    // 打开 App 视为已读：现有通知记成已读，重新 post 不再亮；withdraw 后忘掉
    XRLUnreadModel *r = [XRLUnreadModel new];
    [r addNotification:@"x1" bundle:@"R"];
    [r addNotification:@"x2" bundle:@"R"];
    XRLExpect([r markBundleRead:@"R"]);
    XRLExpect(!r.hasUnread);
    XRLExpect(![r markBundleRead:@"R"], "没有未读时不算变化");
    XRLExpect(![r addNotification:@"x1" bundle:@"R"], "注销后重新 post 的已读通知不算");
    XRLExpect([r addNotification:@"x3" bundle:@"R"], "新通知照常亮");
    XRLExpect(([r.readSnapshot[@"R"] isEqualToArray:@[@"x1", @"x2"]]));
    XRLExpect([r removeNotification:@"x3" bundle:@"R"]);
    [r removeNotification:@"x1" bundle:@"R"];
    XRLExpect(([r.readSnapshot[@"R"] isEqualToArray:@[@"x2"]]), "withdraw 后从已读记录里删掉");
    [r removeNotification:@"x2" bundle:@"R"];
    XRLExpect(r.readSnapshot.count == 0);

    // 跨注销恢复
    XRLUnreadModel *s2 = [XRLUnreadModel new];
    [s2 restoreRead:@{@"R": @[@"y1"], @42: @[@"bad"], @"Q": @"bad"}];
    XRLExpect(![s2 addNotification:@"y1" bundle:@"R"]);
    XRLExpect([s2 addNotification:@"y2" bundle:@"R"]);
    XRLExpect(s2.readSnapshot.count == 1);
}
