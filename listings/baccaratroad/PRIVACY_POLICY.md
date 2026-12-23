# Baccarat Road — Privacy Policy

**Last updated: 2026-11-13**

Baccarat Road ("the app") is published on Google Play by **Robin Hugh** (the developer
name shown on the app's Google Play store listing). This policy explains what the app
collects, why, and what it does not collect. It covers the Android app distributed on
Google Play under the package name `com.havenbrook.baccaratroad5271`.

Contact: **appaztra@outlook.com**

> 发布者名必须写 **Play 上显示的开发者名**（Robin Hugh），不是运营主体名。
> 自 2026-10-21 起 Google 强制执行这一条，LinkFlow 就是因为写成 Aztra Global 被拒的。
> 线上 `store/privacy-policy.html` 与本文件必须一致。

---

## The short version

- The app has **no accounts and no sign-in**. We never ask for your name, email,
  phone number, or address.
- The chips are **play money with no real-world value** — they cannot be bought, sold,
  cashed out or exchanged. There is no real-money gambling, no wagering, no prizes.
- Your chip balance and shoe history stay **on your device only**.
- The app does include analytics and attribution SDKs that report a **device
  identifier**. That is the only category of personal data that leaves your device.

---

## What we collect

### Device and app identifiers

The app bundles the following third-party SDKs, which collect identifiers so we can
measure installs and app usage:

| SDK | What it reports |
| --- | --- |
| AppsFlyer | Google Advertising ID, install referrer, app open / session events |
| Adjust | Google Advertising ID, app open / session events |
| Firebase Cloud Messaging | push registration token, device model, OS version |

Used to measure where installations come from, how many people open the app, and to
deliver notifications. **Not** used to build an advertising profile inside the app —
the app shows no advertisements. The `com.google.android.gms.permission.AD_ID`
permission is declared for this purpose.

### Network requests

On launch the app requests its configuration from our server. The request carries the
platform name, the application identifier and the device time zone name (e.g.
`Asia/Manila`). As with any internet request our server also receives the originating
**IP address**, used only to determine the country. It is not stored as part of a user
profile and is not used to locate anyone more precisely than country level.

---

## Not collected

Name · Email address · Phone number · Postal address · Photos · Videos · Files ·
Contacts · Calendar · Precise location (GPS) · Health data · Financial information ·
Payment details · Messages · Audio recordings · Web browsing history · List of
installed apps.

The app requests only `INTERNET` in its own manifest. No camera, microphone, location,
contacts or storage permissions. No sign-up, no login, no ad placement, no in-app
purchase.

---

## Stored only on your device

| Key | Contents |
| --- | --- |
| `chips_v1` | current play-money balance (a whole number) |
| `history_v1` | results of recent hands in the current shoe (player / banker / tie), used to draw the road maps |
| `commission_v1` | whether commission on banker wins is switched on |

All produced by the game itself. Nothing here is uploaded, attached to analytics
events, or sent to our server. Uninstalling deletes it; the in-app reset button returns
the balance to its starting value.

> 代码位置：`lib/storage/prefs_store.dart`。**改这三个键或新增持久化内容时，
> 本文件和 `store/privacy-policy.html` 要同步改** —— 数据安全表单填的就是这里。

---

## Sharing

Shared with AppsFlyer, Adjust and Google as our data processors for attribution and
messaging. We do not sell your data.

- [AppsFlyer privacy policy](https://www.appsflyer.com/legal/privacy-policy/)
- [Adjust privacy policy](https://www.adjust.com/terms/privacy-policy/)
- [Google privacy policy](https://policies.google.com/privacy)

---

## Security

All network traffic uses HTTPS.

---

## Children

The app simulates a casino card game and is **intended for adults aged 18 and over**.
It is not directed at children, and we do not knowingly collect data from children.

> 这一条与 Play Console 的 Target audience 申报必须一致：本包只能勾 **18 and over**。
> 其余上架包（拼图 / 工具）勾的是 13-15 / 16-17 / 18+，**本包不能照抄**。

---

## Your choices

- **Advertising ID** — reset it, or opt out of ad personalisation, in Android
  *Settings › Privacy › Ads*.
- **Notifications** — decline the permission prompt, or turn them off later in
  *Settings › Apps › Baccarat Road*. The app works either way.
- Delete everything stored locally by uninstalling, or via
  *Settings › Apps › Baccarat Road › Storage › Clear data*.
- To request deletion of data held by us or our processors, email the address above and
  include the approximate date of installation.

---

## Changes to this policy

If this policy changes we will update the date above and publish the new version at the
same URL.
