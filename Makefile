# ---- 构建环境（roothide, iOS 17）----
# 环境变量里的 ~/theos 没有 roothide 支持（没有 vendor/include/roothide.h），这里强制指向 ~/theos-roothide
export THEOS := $(HOME)/theos-roothide
export THEOS_PACKAGE_SCHEME = roothide
export TARGET := iphone:clang:16.5:16.0
export ARCHS = arm64 arm64e
# 装机用的手机地址写在 local.mk（不进仓库），例如：THEOS_DEVICE_IP = iphone.local
-include local.mk
INSTALL_TARGET_PROCESSES = SpringBoard Preferences

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = xrlens
xrlens_FILES = $(filter-out Tweak/Probe.x,$(wildcard Tweak/*.x Tweak/*.m)) $(wildcard Shared/*.m)
xrlens_CFLAGS = -fobjc-arc -IShared -ITweak
xrlens_FRAMEWORKS = UIKit QuartzCore
ifneq ($(FINALPACKAGE),1)
xrlens_CFLAGS += -DXRL_DEBUG=1
endif
# 调研探针（Tweak/Probe.x 只在作者本地，不进仓库）：gmake package install XRL_PROBE=1
ifeq ($(XRL_PROBE),1)
xrlens_FILES += Tweak/Probe.x
xrlens_CFLAGS += -DXRL_PROBE=1
endif

include $(THEOS_MAKE_PATH)/tweak.mk

SUBPROJECTS += Prefs
include $(THEOS_MAKE_PATH)/aggregate.mk

# Mac 上跑 Shared 的单元测试
test:
	@sh tests/run.sh
