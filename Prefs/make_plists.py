#!/usr/bin/env python3
# 生成 Prefs/Resources 下的设置页 plist（Root / Style / Apps / Rules / About）和 en / zh-Hans 的 Localizable.strings。
# 改设置页就改这里，然后运行：python3 Prefs/make_plists.py
#
# 约定：
# - 偏好键与 Shared/XRLKeys.h 一致（改名要一起改）
# - 滑块用单行 XRLSliderCell；同一组 name_chars 写成一样，滑块左端才对齐
# - 颜色用 XRLColorCell：点开系统取色器，禁色（和系统隐私指示灯相近的绿 / 橙 / 黄）不让保存
# - xrlRequires = 某个开关的 key → 只有那个开关打开时才显示
# - 全部即时生效，不需要注销
import plistlib, os

DOMAIN = "com.xyrith.xrlens"
NOTIFY = "com.xyrith.xrlens/prefschanged"
HERE = os.path.dirname(os.path.abspath(__file__))
VERSION = next(l.split(":", 1)[1].strip() for l in open(os.path.join(HERE, "..", "control")) if l.startswith("Version:"))
OUT = os.path.join(HERE, "Resources")

# 默认颜色（与 Shared/XRLColor.h 一致）
COLOR_MESSAGES, COLOR_SOCIAL, COLOR_MAIL, COLOR_OTHER = "#0A84FF", "#BF5AF2", "#FFFFFF", "#64D2FF"
COLOR_CHARGING, COLOR_FULL, COLOR_LOWBAT = "#FF375F", "#FFFFFF", "#FF3B30"


def group(label=None, footer=None, requires=None):
    d = {"cell": "PSGroupCell"}
    if requires: d["xrlRequires"] = requires
    if label: d["label"] = label
    if footer: d["footerText"] = footer
    return d


def _pref(d, key, default, requires=None):
    d.update({"key": key, "default": default, "defaults": DOMAIN, "PostNotification": NOTIFY})
    if requires: d["xrlRequires"] = requires
    return d


def switch(label, key, default=False, requires=None):
    return _pref({"cell": "PSSwitchCell", "label": label}, key, default, requires)


def choice(label, key, values, titles, default, short=None, message=None, requires=None):
    d = {"cell": "PSLinkListCell", "detail": "PSListItemsController", "label": label,
         "validValues": values, "validTitles": titles}
    if short: d["shortTitles"] = short
    if message: d["staticTextMessage"] = message
    return _pref(d, key, default, requires)


def segment(label, key, values, titles, default, requires=None):
    # 整行宽的分段选择（像系统设置里「开关 + 下面一行分段」）；名称行另外放一个 value() 在它上面
    d = {"cell": "PSStaticTextCell", "cellClass": "XRLSegmentCell", "label": label,
         "validValues": values, "validTitles": titles, "height": 40}
    return _pref(d, key, default, requires)
def slider(label, key, default, lo, hi, fmt, name_chars, requires=None):
    d = {"cell": "PSStaticTextCell", "cellClass": "XRLSliderCell", "label": label,
         "min": lo, "max": hi, "xrlFormat": fmt, "xrlNameChars": name_chars}
    return _pref(d, key, default, requires)


def color(label, key, default, requires=None):
    d = {"cell": "PSStaticTextCell", "cellClass": "XRLColorCell", "label": label, "xrlColor": True}
    return _pref(d, key, default, requires)




def value(label, text, **extra):
    d = {"cell": "PSTitleValueCell", "label": label, "get": "xrlStaticValue:", "xrlValue": text}
    d.update(extra)
    return d


def button(label, action):
    return {"cell": "PSButtonCell", "label": label, "action": action}


def link(label, plist=None, detail="XRLSubListController", icon=None):
    d = {"cell": "PSLinkCell", "label": label, "detail": detail}
    if plist: d["plistName"] = plist
    if icon: d["xrlIcon"] = icon
    return d


def status():
    return {"cell": "PSStaticTextCell", "cellClass": "XRLStatusCell", "height": 150}


def time_cell(label, key, default, requires=None):
    d = {"cell": "PSStaticTextCell", "cellClass": "XRLTimeCell", "label": label}
    return _pref(d, key, default, requires)


PAGES = {}

PAGES["Root"] = ("xrlens", [
    group(),
    status(),
    group("样式"),
    value("模式", "", get="xrlModeText:", xrlModeLabel=True),
    segment("模式", "lampMode", [0, 1, 2], ["呼吸", "闪烁", "常亮"], 0),
    slider("速度", "lampPeriod", 3.0, 1.0, 8.0, "seconds", 2),
    slider("亮度", "lampBrightness", 0.8, 0.25, 1.0, "percent", 2),
    slider("大小", "lampSize", 1.0, 0.5, 1.5, "percent", 2),
    group(),
    link("颜色", "Colors", icon="circle.lefthalf.filled"),
    link("亮灯时机", "When", icon="sparkles"),
    link("夜间与熄屏", "Night", icon="moon.haze.fill"),
    group(),
    link("关于", "About", icon="info.circle.fill"),
])
PAGES["Colors"] = ("颜色", [
    group(None, "开启「允许所有颜色」后可以选择绿色、橙色和黄色。这些颜色和系统的摄像头、麦克风指示灯相近，可能会混淆。"),
    choice("颜色来源", "colorSource", [0, 1], ["按分类", "按应用"], 0),
    switch("允许所有颜色", "allowAllColors"),
    {"cell": "PSGroupCell", "xrlCategories": True, "xrlRequires": "colorSource=0"},
    color("其他", "colorOther", COLOR_OTHER, requires="colorSource=0"),
    {"cell": "PSButtonCell", "label": "添加分类", "action": "xrlAddCategory", "xrlAddCategory": True, "xrlRequires": "colorSource=0"},
    {"cell": "PSGroupCell", "xrlAppColors": True, "xrlRequires": "colorSource=1"},
])
PAGES["When"] = ("亮灯时机", [
    group("应用范围"),
    switch("仅限所选应用", "onlyListedApps"),
    link("选择应用", detail="XRLAppListController"),
    group("通知"),
    switch("打开应用即视为已读", "clearOnOpen", default=True),
    switch("专注模式下暂停", "focusRule"),
    group("充电", "仅在没有未读通知时显示。"),
    switch("充电提示", "chargeLamp"),
    color("充电中", "chargeColor", COLOR_CHARGING, requires="chargeLamp"),
    color("充满", "fullColor", COLOR_FULL, requires="chargeLamp"),
    group("低电量"),
    switch("低电量提示", "lowBatteryLamp"),
    color("提示颜色", "lowBatteryColor", COLOR_LOWBAT, requires="lowBatteryLamp"),
    slider("电量低于", "lowBatteryLevel", 0.2, 0.05, 0.5, "percent", 2, requires="lowBatteryLamp"),
    group(None, "摄像头或麦克风使用中、灵动岛显示计时器或音乐时，提示灯会暂时隐藏。通知超过 30 分钟未查看，亮度减半。"),
])
PAGES["Night"] = ("夜间与熄屏", [
    group("夜间"),
    switch("定时关闭", "quietEnabled"),
    time_cell("开始", "quietStart", 1380),
    time_cell("结束", "quietEnd", 420),
    group("熄屏 · 测试版", "未开启「全天候显示」时，屏幕关闭后仅显示灵动岛内的提示灯。"),
    switch("熄屏显示", "betaDarkLamp"),
    group(None, "低电量模式下系统会关闭熄屏显示。打开后照常显示，耗电量会增加。"),
    switch("低电量模式下也显示", "betaAODLowPower"),
    group(None, "屏幕关闭后，提示灯会先呼吸一段时间。选择「一直」时，耗电量明显增加。"),
    value("熄屏呼吸", "", get="xrlBreatheText:", xrlModeLabel=True),
    segment("熄屏呼吸", "betaAODBreathe", [0, 60, 300, -1], ["8 秒", "1 分", "5 分", "一直"], 0),
    group(None, "打开后，呼吸结束时提示灯保持常亮；关闭时提示灯熄灭，更省电。"),
    switch("呼吸结束后常亮", "betaAODRestLamp"),
])
PAGES["About"] = ("关于", [
    group(None, "只在 iOS 17.3.1 上测试过。打开本页会到 GitHub 查一次新版本。"),
    value("版本", VERSION, get="xrlVersionValue:", xrlVersion=True),
    value("作者", "xyrith"),
    value("适用系统", "iOS 17"),
    value("越狱环境", "roothide"),
    group(),
    choice("语言", "prefsLanguage", [0, 1, 2], ["跟随系统", "中文", "English"], 0),
    group("反馈"),
    button("反馈问题", "xrlOpenIssues"),
    button("Discord", "xrlOpenDiscord"),
    button("复制问题信息", "xrlCopyInfo"),
    group(),
    button("重置所有设置", "xrlResetAll"),
])

# ---- 英文：中文原文 → 英文 ----
EN = {
    "未开启「全天候显示」时，屏幕关闭后显示屏将完全熄灭。开启此项后，如有未读通知，屏幕关闭时仅显示灵动岛内的提示灯，并隐藏时间与墙纸；查看通知后恢复正常。开启后耗电量可能略有增加。":
        "When Always On Display is off, the display turns off completely with the screen. With this setting on, if you have unread notifications, only the light in the Dynamic Island is shown while the screen is off, and the time and wallpaper are hidden. The display returns to normal after you view your notifications. Battery usage may increase slightly.",
    "屏幕关闭后，系统会暂停动画，提示灯将在呼吸指定时长后保持常亮。有未读通知且屏幕关闭时，选择「8 秒」每小时耗电约 2%，选择「一直」约 3%，选择 1 分钟或 5 分钟介于两者之间；不亮灯时约 1%。实际耗电因机型和电池状况而异。此设置仅在开启「全天候显示」或「熄屏显示」时生效。":
        "When the screen is off, the system pauses animations, and the light stays steady after breathing for the selected duration. With unread notifications and the screen off, 8 Seconds uses about 2% battery per hour and Always about 3%, with 1 or 5 minutes in between; with the light off, about 1%. Actual usage varies by model and battery condition. This setting only applies when Always On Display or Stay Lit When Screen Is Off is on.",
    "收到过通知的应用会显示在这里。": "Apps that have sent notifications will appear here.", "电量低于": "Below",
    "开启「允许所有颜色」后可以选择绿色、橙色和黄色。这些颜色和系统的摄像头、麦克风指示灯相近，可能会混淆。":
        "With Allow All Colors on, you can pick greens, oranges and yellows. They're close to the system camera and microphone indicators and may be mistaken for them.",
    "信息": "Messages", "社交": "Social", "邮件": "Mail", "工作": "Work", "购物": "Shopping", "娱乐": "Entertainment", "应用": "Apps",
    "添加应用": "Add Apps", "移出": "Remove", "收到过通知的应用": "Apps With Notifications", "其他应用": "Other Apps",
    "分类": "Categories",    "%lu 个": "%lu", "分类名称": "Category Name", "添加": "Add", "添加分类": "Add Category", "新分类": "New Category", "删除": "Delete",
    "未命名": "Untitled", "名称": "Name",    "启用": "On", "推荐": "Recommended",
    "仅限所选应用": "Only Selected Apps", "选择应用": "Choose Apps",
    "打开应用即视为已读": "Turn Off When App Opens", "专注模式下暂停": "Stay Off During Focus",
    "仅在没有未读通知时显示。": "Only when nothing is unread.", "充电提示": "Light While Charging", "充满": "Fully Charged",
"低电量提示": "Light When Battery Is Low", "提示颜色": "Light Color",
    "摄像头或麦克风使用中、灵动岛显示计时器或音乐时，提示灯会暂时隐藏。通知超过 30 分钟未查看，亮度减半。":
        "The light steps aside while the camera or microphone is on, or while the Dynamic Island shows a timer or music. After 30 minutes unviewed, it dims by half.",
    "定时关闭": "Scheduled Off", "开始": "From", "结束": "To",
    "熄屏显示": "Stay Lit When Screen Is Off", "熄屏呼吸时长": "Breathe After Screen Off", "8 秒": "8 Sec",
    "自定义": "Custom", "自动": "Auto", "收到过通知的应用": "Apps With Notifications", "其他应用": "Other Apps",
    "恢复图标颜色": "Use Icon Color",
    "按应用": "By App",    "只在 iOS 17.3.1 上测试过。打开本页会到 GitHub 查一次新版本。": "Only tested on iOS 17.3.1. Opening this page checks GitHub once for a new version.",
    "夜间": "Night", "未开启「全天候显示」时，屏幕关闭后仅显示灵动岛内的提示灯。": "When Always On Display is off, only the light in the Dynamic Island stays visible after the screen turns off.", "低电量模式下系统会关闭熄屏显示。打开后照常显示，耗电量会增加。": "Low Power Mode turns off the screen-off display. When on, it shows anyway and uses more battery.", "低电量模式下也显示": "Show in Low Power Mode", "屏幕关闭后，提示灯会先呼吸一段时间。选择「一直」时，耗电量明显增加。": "When the screen is off, the light breathes for a while. Always uses noticeably more battery.", "打开后，呼吸结束时提示灯保持常亮；关闭时提示灯熄灭，更省电。": "When on, the light stays steady after breathing ends. When off, it turns off to save more battery.", "呼吸结束后常亮": "Stay On After Breathing", "熄屏呼吸": "Breathing When Off", "熄屏 · 测试版": "Screen Off · Beta",
    "通知": "Notifications", "应用范围": "Scope",    "亮灯时机": "When to Light","夜间与熄屏": "Night & Screen Off",    "测试": "Test", "全部标为已读": "Turn Off Light", "测试": "Try It", "xrlens 已关闭": "xrlens is off",
    "没有未读通知": "No unread notifications", "定时关闭中，%@ 恢复": "Scheduled off until %@",
    "专注模式已开启，结束后恢复": "A Focus is on; the light comes back when it ends",
    "摄像头或麦克风正在使用，系统指示灯优先": "The camera or microphone is in use, so the system indicator comes first",
    "灵动岛正在显示其他内容": "The Dynamic Island is showing something else; the light comes back after",
    "屏幕已关闭": "The screen is off", "暂时不显示": "Not shown right now", "正在读取状态…": "Checking status…",
    "正在亮灯": "Light is on", "暂时隐藏": "Stepping aside", "未亮灯": "Light is off", "预览中": "Previewing",
    "%lu 个应用有未读通知，轮流显示": "%lu apps unread, shown in turn", "1 个应用有未读通知": "1 app unread", "%@ · %@ 条": "%@ · %@",
    "%@ · %.0f 秒": "%@ · %.0f s",    
    '样式': 'Style',
    '关于': 'About',
    '模式': 'Mode',
    '呼吸': 'Breathe',
    '闪烁': 'Blink',
    '常亮': 'Steady',
    '速度': 'Speed',
    '亮度': 'Brightness',
    '大小': 'Size',
    '其他': 'Other',
    '1 分钟': '1 Minute', '1 分': '1 Min', '5 分': '5 Min',
    '5 分钟': '5 Minutes',
    '一直': 'Always',
    '颜色': 'Colors',
    '允许所有颜色': 'Allow All Colors',
    '颜色来源': 'Color Source',
    '按分类': 'By Category',
    '充电': 'Charging',
    '充电中': 'Charging',
    '已充满': 'Full',
    '低电量': 'Low Battery',
    '版本': 'Version',
    '作者': 'Author',
    '适用系统': 'Supported iOS',
    '越狱环境': 'Jailbreak',
    '语言': 'Language',
    '跟随系统': 'System',
    '中文': '中文',
    '反馈': 'Feedback',
    '反馈问题': 'Report an Issue',
    '复制问题信息': 'Copy Debug Info',
    '重置所有设置': 'Reset All Settings',
    '%.1f 秒': '%.1f s',
    '有新版 %@': 'Update: %@',
    '已复制': 'Copied',
    '好': 'OK',
    '取消': 'Cancel',
    '重置': 'Reset',
    'xrlens 的所有设置都会恢复默认。确定吗？': 'All xrlens settings will go back to their defaults. Continue?',
    '这个颜色不能用': 'Color Not Allowed',
    '它和系统摄像头 / 麦克风指示灯的颜色太像，容易混淆。换一个颜色吧。': "It's too close to the system camera / microphone indicator colors and could be mistaken for them. Please pick another color.",
    '选择颜色': 'Choose Color',
}
CODE_STRINGS = ["信息", "社交", "邮件", "工作", "购物", "娱乐", "应用", "添加应用", "移出", "收到过通知的应用", "其他应用", "分类", "%lu 个", "分类名称", "添加", "新分类", "删除", "未命名", "名称", "启用", "推荐", "熄屏显示", "选择应用", "按应用", "自定义", "自动", "收到过通知的应用", "其他应用", "恢复图标颜色", "按分类", "允许所有颜色", "测试", "全部标为已读", "测试", "xrlens 已关闭", "没有未读通知", "定时关闭中，%@ 恢复", "专注模式已开启，结束后恢复",
                "摄像头或麦克风正在使用，系统指示灯优先", "灵动岛正在显示其他内容", "屏幕已关闭", "暂时不显示",
                "正在读取状态…", "正在亮灯", "暂时隐藏", "未亮灯", "充电中", "已充满", "低电量", "预览中",
                "%lu 个应用有未读通知，轮流显示", "1 个应用有未读通知", "%@ · %@ 条", "呼吸", "闪烁", "常亮", "%@ · %.0f 秒",
"%.1f 秒", "有新版 %@", "已复制", "好", "取消", "重置", "xrlens 的所有设置都会恢复默认。确定吗？",
                "这个颜色不能用", "它和系统摄像头 / 麦克风指示灯的颜色太像，容易混淆。换一个颜色吧。",
                "选择颜色", "收到过通知的应用会显示在这里。", "重置所有设置",
                ]


def page_strings(title, items):
    out = [title]
    for it in items:
        for k in ("label", "footerText", "staticTextMessage"):
            if it.get(k): out.append(it[k])
        for k in ("validTitles", "shortTitles"):
            out += it.get(k, [])
    return out


needed = set(CODE_STRINGS)
for title, items in PAGES.values():
    needed.update(t for t in page_strings(title, items) if any(ord(c) > 127 for c in t))
missing = sorted(t for t in needed if t not in EN)
assert not missing, "这些文字还没有英文：\n" + "\n".join(missing)
unused = sorted(t for t in EN if t not in needed)
if unused: print("提示：EN 里有没用到的条目：\n  " + "\n  ".join(unused))

for lang, table in (("en", EN), ("zh-Hans", {})):
    d = os.path.join(OUT, lang + ".lproj")
    os.makedirs(d, exist_ok=True)
    with open(os.path.join(d, "Localizable.strings"), "wb") as f:
        plistlib.dump({k: table[k] for k in sorted(needed)} if table else {}, f, sort_keys=True)

for name, (title, items) in PAGES.items():
    with open(os.path.join(OUT, name + ".plist"), "wb") as f:
        plistlib.dump({"title": title, "items": items}, f, sort_keys=True)
    print(f"{name}.plist  {len(items)} 项")
