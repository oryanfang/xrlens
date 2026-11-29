include $(THEOS)/makefiles/common.mk

BUNDLE_NAME = xrlensPrefs
# 设置页和 Tweak 共用 Shared 里的颜色判定、轮播计划和灯视图（内联预览）
xrlensPrefs_FILES = $(wildcard *.m) ../Shared/XRLColor.m ../Shared/XRLCyclePlan.m ../Shared/XRLLampView.m ../Shared/XRLPrefs.m ../Shared/XRLIconColor.m
xrlensPrefs_FRAMEWORKS = UIKit QuartzCore
xrlensPrefs_PRIVATE_FRAMEWORKS = Preferences
xrlensPrefs_INSTALL_PATH = /Library/PreferenceBundles
xrlensPrefs_CFLAGS = -fobjc-arc -I../Shared

include $(THEOS_MAKE_PATH)/bundle.mk
