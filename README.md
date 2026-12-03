# xrlens

**A notification light inside the Dynamic Island for jailbroken iOS 17** · [简体中文](README.zh-CN.md)

Phones used to have a little LED that blinked when something was waiting for you. iPhone never did. xrlens puts one back: a small light inside the Dynamic Island, right where the camera and microphone dots appear, that slowly breathes in the app's color while you have unread notifications and goes out once you've seen them. Written from scratch.

<p align="center">
  <img src="docs/screenshots/home.png" width="30%" alt="Home: status, style and shortcuts">
  <img src="docs/screenshots/colors.png" width="30%" alt="Colors by category">
  <img src="docs/screenshots/night.png" width="30%" alt="Night and screen off">
</p>

Objective‑C / Logos, built with Theos, for **roothide** jailbreaks. Made for iOS 17 and **only tested on iOS 17.3.1 (iPhone 15 Pro Max)**; other versions and models may not work. The settings UI is in English and Chinese: it follows the system language, or pick one under About › Language.

## Features

**The light**
- Sits inside the Dynamic Island at the spot of the system privacy dot, drawn the same way the system draws that dot.
- Breathe, blink or steady, with adjustable speed, brightness and size.
- Several apps with unread notifications take turns, one color each.
- The home page shows what the light is doing right now and why, with buttons to mark everything as read and to try it out.

**Colors**
- By category: Messages, Social, Mail, Work, Shopping and Entertainment out of the box. Apps are sorted by their App Store category, so apps that aren't on any list still get one. Add, rename, recolor or delete categories, and pick which apps go where.
- By app: every app with the color taken from its icon, and you can change any of them.
- Greens and oranges close to the camera / microphone indicators are blocked so the light is never mistaken for them. You can allow them under Colors.

**When to light**
- Only for the apps you choose, or for all of them.
- Opening an app counts as reading its notifications.
- Pause during Focus.
- Charging light (separate colors for charging and full) and a low battery light, shown only when nothing is unread.
- Steps aside while the camera or microphone is in use, or while the Dynamic Island shows a timer, music or anything else. After 30 minutes unseen, the light dims to half brightness.

**Night and screen off**
- Scheduled off hours.
- Screen-off light (beta): with Always On Display turned off, keeps only the light visible after the screen turns off while something is unread, with the time and wallpaper hidden. The light breathes for a while (8 seconds, 1 minute, 5 minutes or always); "Always" uses noticeably more battery. Optionally keep the light steady after breathing ends (off by default, which saves more battery), and show it in Low Power Mode too (off by default, following the system).

**About page**
- Language, check GitHub for a new version, report an issue, copy debug info (versions, device model and changed settings, without app names), reset all settings.

Settings live in Settings › xrlens.

## Privacy

xrlens only notes which app a notification came from and whether it is still there. It never reads notification content. Everything stays on the phone; nothing is collected or sent. The only network request is the About page checking GitHub for a new version when you open it.

## Install

Add the source `https://oryanfang.github.io/repo/` in Sileo or Zebra and install **xrlens**. Or download the `.deb` from [Releases](https://github.com/oryanfang/xrlens/releases).

roothide only (package architecture `iphoneos-arm64e`). For rootless / rootful you need to change the packaging yourself, see [BUILDING.md](BUILDING.md).

## Support

xrlens is free. If it helps you, you can buy the author a coffee with WeChat: WeChat accepts Visa and Mastercard. On a phone, save the image, then in WeChat tap Scan › Album and choose it. A star on the repository helps too.

<p align="center"><img src="docs/wechat-reward.jpg" width="240" alt="WeChat tip code"></p>

## License

Licensed under the [PolyForm Noncommercial License 1.0.0](LICENSE): free for personal study, research and other noncommercial use; commercial use is not allowed.
