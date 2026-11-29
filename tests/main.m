#import "XRLTest.h"

int gXRLFailures = 0;

int main(void) {
    @autoreleasepool {
        test_color();
        test_unread();
        test_cycle();
        test_arbiter();
        test_prefs();
        test_icon();
    }
    if (gXRLFailures) fprintf(stderr, "\n%d 项失败\n", gXRLFailures);
    else printf("全部通过\n");
    return gXRLFailures ? 1 : 0;
}
