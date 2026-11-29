#!/bin/sh
# Mac 上跑 Shared 里纯 Foundation 部分的单元测试：sh tests/run.sh（或 gmake test）
set -e
cd "$(dirname "$0")/.."
mkdir -p tests/build
clang -fobjc-arc -Wall -Wextra -Wno-unused-parameter -Werror -framework Foundation -IShared -Itests \
    Shared/XRLColor.m Shared/XRLUnreadModel.m Shared/XRLCyclePlan.m Shared/XRLArbiter.m Shared/XRLPrefs.m \
    tests/main.m tests/test_color.m tests/test_unread.m tests/test_cycle.m tests/test_arbiter.m tests/test_prefs.m tests/test_icon.m \
    -o tests/build/xrltests
tests/build/xrltests
