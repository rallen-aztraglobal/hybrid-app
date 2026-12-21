# 上架包的 Firebase + Adjust 配置 —— 可直接交给 Claude 执行的 prompt

把下面 `---` 之间的内容整段复制给 Claude（Mac 端也一样），把开头三个变量换成本次要配的包。

这份 runbook 是从实际做 12 个上架包的过程里攒出来的，**所有「坑」都是真踩过的**，
不是预防性提醒。照着做能一次过；不照着做大概率卡在同样的地方。

---

## 任务

给一个新的上架包配好 Adjust 与 Firebase，并把结果回填到代码与文档。

**本次的包：**

```
APP_NAME  = <例：EdgeLoop>
PACKAGE   = <例：com.bellcroft.edgeloop8451>
DIR       = listings/<例：edgeloop>
```

## 你需要知道的前提

- 浏览器里已登录 Adjust（`suite.adjust.com`）与 Firebase 控制台，账号是运营的。
  **不要自己注册账号、不要输入任何密码。** 登录状态没有就停下来问人。
- 全部配置必须与既有包 **ColorStack** 逐项一致 —— 这批包的申报口径要求一致，
  某个包设置不同才是问题。
- 做完每一步都要**验证**，不要凭「点了按钮」就认为成功。这份 runbook 里
  每一步都给了验证方法，跳过验证是最容易出错的地方。

---

## 第一部分：Adjust

### 1. 新建 App

打开 `https://suite.adjust.com/apps/new-app`，填三项：

| 字段 | 值 |
| --- | --- |
| App name | `APP_NAME` |
| Reporting currency | **PHP - Philippine Peso** |
| This app has a user base outside of the European Economic Area only | **勾上** |

> 最后那个勾是一条**关于用户群的合规声明**，不是技术开关。现有 12 个包全部勾了，
> 所以新包也勾以保持一致。若运营改变主意要投 EEA 用户，所有包都要一起取消勾选 ——
> 这件事你不要自己决定，照现状做，并在汇报里提一句。

提交后页面会弹「App added」，**App Token 就在那个弹窗和列表里**。

### 2. 拿 App Token —— 不要从截图读

**这是真踩过的坑：** 我从截图把 `jmnqnzl3ury8` 读成了 `jmnqnzl3urj8`（`y` 看成 `j`），
之后所有页面一直转圈，差点当成浏览器卡死。

正确做法是从 DOM 里取：

```js
// 在 https://suite.adjust.com/apps 页面执行
// 先用搜索框过滤（列表有分页，不过滤可能根本找不到新建的 App）
const setV=(el,v)=>{const s=Object.getOwnPropertyDescriptor(HTMLInputElement.prototype,'value').set;
  s.call(el,v);el.dispatchEvent(new Event('input',{bubbles:true}));};
setV(document.querySelector('input[type=search]'), 'APP_NAME');
// 等几秒后：
[...document.querySelectorAll('a[href$="/details"]')]
  .map(a=>a.getAttribute('href'))
  .filter((v,i,s)=>s.indexOf(v)===i);
// → ["/apps/<这就是 App Token>/details"]
```

### 3. 加 Android 平台

打开 `https://suite.adjust.com/apps/<APP_TOKEN>/platform-settings`：

1. 点 **Android**
2. 点 **Google Play Store**
3. App ID 填 `PACKAGE`
4. **Android App Links 保持关闭**（ColorStack 就是关的）
5. Save

**验证**（页面文本里应当出现这四行）：

```
Store              Google Play Store
App ID             PACKAGE
Android App Links  Disabled
```

### 4. 建 7 个事件

事件名固定为这 7 个（与 ColorStack 同构）：

```
AddToCart  CompleteRegistration  Login  OldRegPurchase  OpenBLanding  Purchase  TPFirstDeposit
```

> 上架包本体**只发 `OpenBLanding`**，其余 6 个是渠道壳 APK 的事件契约（ADR-0013）。
> 建齐只是为了让所有 App 结构一致，不影响运行。

逐个建。每个事件走这个流程（`https://suite.adjust.com/apps/<APP_TOKEN>/events/add-event`）：

```js
// ① 赋值（不要用键盘输入，理由见下）
const setV=(el,v)=>{const s=Object.getOwnPropertyDescriptor(HTMLInputElement.prototype,'value').set;
  s.call(el,v);el.dispatchEvent(new Event('input',{bubbles:true}));el.dispatchEvent(new Event('change',{bubbles:true}));};
const el=[...document.querySelectorAll('input')].find(i=>i.placeholder==='Event name');
setV(el,'AddToCart');
el.value;              // ← 读回确认，必须等于你设的值

// ② 提交（用 JS 点，不要用坐标点）
const btn=[...document.querySelectorAll('button')].find(b=>b.textContent.trim()==='Add event');
if(btn.disabled) throw new Error('按钮仍禁用 —— 说明上一步赋值没被 React 接收');
btn.click();
```

**两个真踩过的坑：**

- **同一批操作里如果有页面跳转（navigate），之后的键盘输入不生效。** 表现是：
  字段明明是聚焦的，`type` 也报成功，但值是空的，点保存报「至少一个字符」。
  用上面的 JS 原生 setter 就没这个问题。
- **用坐标点「Add event」时好时坏**（按钮位置随页面提示条变化）。用 JS 按文本找按钮最稳。

**验证：** 每建完一个就回 `/events` 读页面文本，确认事件名和 token 都在列表里。
全部建完后列表应当正好 7 行。

### 5. 记下所有 token

从 `/events` 页面抄下 7 个事件的 token。你需要的是：

- **App Token**（第 2 步拿到的）
- **`OpenBLanding` 的事件 token**（客户端唯一会发的那个）
- 其余 5 个也记下来，写进 CSV

---

## 第二部分：Firebase

### 6. 注册 Android 应用

打开 `https://console.firebase.google.com/u/0/project/hybrid-listings-51660/settings/general`，
往下滚到 **Your apps** → **Add app** → 选 **Android**。

| 字段 | 值 |
| --- | --- |
| Android package name | `PACKAGE` |
| App nickname | `APP_NAME` |
| Debug signing certificate SHA-1 | **留空** |

> **不要加 SHA 指纹。** 现有 12 个包都没加 —— 加了不会更安全，只会让这个包与其余的不一致。

**填完先逐字符回读再提交**（同样是因为不能信截图）：

```js
const ins=[...document.querySelectorAll('input')].filter(i=>i.offsetParent);
const pkg=ins.find(i=>(i.placeholder||'').includes('com.company'));
const nick=ins.find(i=>(i.placeholder||'').includes('My Android App'));
JSON.stringify({pkg:pkg.value.split('').join('·'), nick:nick.value.split('').join('·')});
```

点 **Register app**。

> **注意：不要用 `document.body.innerText` 判断是否注册成功。** 这个向导渲染在
> shadow DOM 里，`innerText` 读不到它的内容，会让你误以为失败而重复提交。
> 看截图：第 1 步打勾 + 出现「Download google-services.json」按钮 = 成功。

### 7. 下载并**裁剪** google-services.json

点 **Download google-services.json**，文件会落到下载目录。

**下载下来的那份包含项目里全部 App 的 client 条目**（现在有 13 条）。
直接放进包里，等于在这个 APK 里明写另外十几个上架包的包名 —— 任何人解压 APK
就能看出这些包同属一家，这正是各包使用互不相关厂商命名空间想避免的事。

用这个脚本裁成只留本包：

```js
// node trim-gs.js <下载的文件> <PACKAGE> <目标路径>
const fs = require('fs');
const [src, pkg, dst] = process.argv.slice(2);
const j = JSON.parse(fs.readFileSync(src, 'utf8'));
const before = j.client.map(c => c.client_info.android_client_info.package_name);
const kept = j.client.filter(c => c.client_info.android_client_info.package_name === pkg);
if (kept.length !== 1) {
  console.error(`✗ ${pkg}: 匹配到 ${kept.length} 条，期望 1 条。文件里有: ${before.join(', ')}`);
  process.exit(1);
}
j.client = kept;
fs.mkdirSync(require('path').dirname(dst), { recursive: true });
fs.writeFileSync(dst, JSON.stringify(j, null, 2) + '\n');
console.log(`✓ ${before.length} 条 → 1 条，写入 ${dst}`);
console.log(`  mobilesdk_app_id = ${kept[0].client_info.mobilesdk_app_id}`);
```

放到 `DIR/android/app/google-services.json`。

**验证：**

```bash
grep -o '"package_name": "[^"]*"' DIR/android/app/google-services.json | sort -u
# 只应出现 PACKAGE 一行
```

---

## 第三部分：回填代码与验证

### 8. 回填 gate_config.dart

编辑 `DIR/lib/gate/gate_config.dart` 两处：

```dart
static String get adjustAppToken => '<App Token>';
static String get adjustOpenBLandingToken => '<OpenBLanding 的事件 token>';
```

> 保持 `TODO_` 前缀时 `TrackingService` 会跳过 Adjust 初始化，全链路 no-op（不崩，
> 只是不上报）。两个 token 必须**都**填，缺一个也是整条 no-op。

同时写一份事件 CSV 到 `DIR/store/adjust-events.csv`，供渠道中台 Console 上传：

```
token,name,unique
"<token>","AddToCart","false"
"<token>","CompleteRegistration","false"
... 共 7 行
```

### 9. 重新构建并验证（**这一步不能省**）

放入 `google-services.json` 会让 gradle 里的 `google-services` 插件从「跳过」
变成「真正生效」—— 构建路径变了，必须重新出包。

```bash
cd DIR && flutter build apk --release
```

三道验证，全部要跑：

```bash
# ① 插件确实生效，且生成的是本包自己的 app_id
grep -o 'name="google_app_id"[^<]*<' \
  build/app/generated/res/processReleaseGoogleServices/values/values.xml
# 应等于 trim 脚本打印的 mobilesdk_app_id

# ② Adjust token 确实编进了产物，且没有别包的 token
unzip -p build/app/outputs/flutter-apk/app-release.apk | grep -ac '<App Token>'
# 应 > 0

# ③ 没有夹带其他上架包的包名
unzip -p build/app/outputs/flutter-apk/app-release.apk \
  | grep -acE 'com\.northglade\.calcpad5170|com\.vividnest\.colorstack5821'
# 应为 0
```

> **③ 必须带阳性对照。** 把 `PACKAGE` 代进去再跑一次，应当 > 0。
> 少了这个对照，命令写错时会稳定返回 0，看起来像「干净」其实什么都没查。
> 我就遇到过 `strings` 命令在这台机器上不存在，六个包全打了 ✓，实际每次都在空输入上比较。

> ⚠️ **2026-12-07 实测：上面 ②③ 的 `unzip -p | grep -ac` 在 Windows 上不可用。**
> 跑阳性对照（查本包自己的包名）也返回 0。原因不是命令缺失，是**包名在 APK 里
> 根本不以点分 ASCII 存在**：`AndroidManifest.xml` 里是 **UTF-16LE**，
> `classes*.dex` 里是**斜杠形式**（`com/games/goldjoker`）。
> 改用下面这个三编码扫法（Python，无外部依赖），阳性对照才会命中：
>
> ```python
> import zipfile, sys
> apk, needles = sys.argv[1], sys.argv[2:]
> enc = lambda s: [s.encode(), s.encode('utf-16-le'), s.replace('.', '/').encode()]
> with zipfile.ZipFile(apk) as z:
>     for n in needles:
>         pats = enc(n)
>         hit = [e.filename for e in z.infolist()
>                if any(p in z.read(e) for p in pats)]
>         print(('HIT  ' if hit else 'none ') + n, hit[:3])
> ```
>
> 跑法：`python -I scan.py app-release.apk <本包包名> <兄弟包包名...>`
> —— 本包必须 HIT，兄弟包必须全 none。

### 10. 跨包唯一性

Adjust 的 token **绝不能跨包复用** —— 复用会把这个包的安装与会话归到别的 App 上。
做完后全仓库查一遍：

```bash
grep -rl '<App Token>' --include=gate_config.dart listings/
# 只应出现 1 个包
```

### 11. 更新文档

`DIR/` 下这几份里有对应的状态行，把「❌ 待填 / 未放入」改成实际值：

```
README.md                     Adjust token / google-services.json 两行
README_GATE.md                编译期配置表里的两行 + Firebase 一节
PLAY_CONSOLE_FORM_ANSWERS.md  提交前清单里的两项
SUBMISSION_NOTES.md           还缺的表里的两行
SECURITY_NOTES.md             Firebase 配置那一行
```

**文档与代码不符是这批包最常见的问题。** 改完后交叉核对一遍：文档里写的 token
与 `gate_config.dart` 里的必须一字不差。

---

## 汇报时要说清楚的

1. App Token、`OpenBLanding` token、`mobilesdk_app_id` 三个值
2. 三道构建验证的**实际输出**（不是「已验证」四个字）
3. EEA 那个勾选 —— 提醒它是合规声明，当前按现状勾上了
4. 任何你没做成的事，明说，不要含糊过去

## 绝对不要做的

- 不要注册账号、不要输入密码
- 不要点任何法律声明的同意（IARC、开发者条款等）
- 不要把 `.jks`、`key.properties`、`local.properties` 提交进 git
- 不要跳过验证步骤
- 不要从截图读 token —— 从 DOM 读

---

## 附录：动手前先核对现状（**重要**）

截至 2026-09-14，下面 12 个包**已经全部配完**，Adjust App + 7 个事件 + Firebase
注册 + 裁剪过的 `google-services.json` 一个不缺。

**如果你要配的包在这张表里，不要新建任何东西** —— Adjust 重复建 App 会得到第二个
token，两个 App 都会收数据，事后很难分清也删不干净。这种情况下只做核对。

| 包目录 | 包名 | Adjust App Token | `OpenBLanding` |
| --- | --- | --- | --- |
| colorstack | `com.vividnest.colorstack5821` | `bytg13h7yubk` | `y2qjxp` |
| calcpad | `com.northglade.calcpad5170` | `g7gf649m26f4` | `t3o4dk` |
| tilefit | `com.emberlane.tilefit4482` | `vh0qyczvs6bk` | `es4a16` |
| nonopix | `com.oakmere.nonopix3927` | `fpny286clibk` | `ur46ap` |
| linkflow | `com.wrenfield.linkflow6142` | `r1akj2bp7xts` | `fqjboe` |
| minegrid | `com.pinehollow.minegrid5083` | `u57nz7eapfcw` | `obtq6c` |
| unitshift | `com.mossgate.unitshift4610` | `qv7x4u8c7bi8` | `7pdbn6` |
| tickpad | `com.larkspur.tickpad7358` | `oi2l8k6c3k00` | `9it54r` |
| checklane | `com.thornbury.checklane2894` | `m4r7coxl34sg` | `h759bt` |
| edgeloop | `com.bellcroft.edgeloop8451` | `g1usefapvwg0` | `tmzqo0` |
| dayspan | `com.haymoor.dayspan3306` | `jmnqnzl3ury8` | `3e00vd` |
| reptimer | `com.quillford.reptimer7719` | `9sgzjiaxgfeo` | `av2feh` |

Firebase 项目统一是 `hybrid-listings-51660`（project_number `609439342540`），
12 个包都注册在里面，**都没有 SHA 指纹**。

> ⚠️ **2026-12-07 逐个核对 Adjust 后台，上表「7 个事件一个不缺」对 3 个包不成立：**
>
> | 包 | 实际自定义事件 | 缺 |
> | --- | --- | --- |
> | calcpad | 0 个（只有默认 `General Revenue`） | 全部 7 个 |
> | colorstack | 1 个（`OpenBLanding`） | 其余 6 个 |
> | tilefit | 1 个（`OpenBLanding`） | 其余 6 个 |
>
> 其余 9 个（nonopix / linkflow / minegrid / unitshift / tickpad / checklane /
> edgeloop / dayspan / reptimer）确实是 7 个，与表一致。
>
> **运行上没有影响** —— 上架包本体只发 `OpenBLanding`，而 calcpad 连这个都没有，
> 它的 B 面落地事件现在是**收不到**的。按本文档的规矩「发现不一致，报告，不要
> 自己改」，这里只记录；要不要补由运营定。
>
> 另：`decktallypro` 在 Adjust 里有 App，但没有任何自定义事件 —— 它不在上表 12
> 个里，属于未配状态，不是不一致。

### 第 0 步：先跑这个

```bash
cd <仓库根>/listings && for d in */; do d=${d%/}
  gc=$(find "$d" -name gate_config.dart | head -1); [ -n "$gc" ] || continue
  at=$(grep -o "adjustAppToken => '[^']*'" "$gc" | sed "s/.*'\(.*\)'/\1/")
  ob=$(grep -o "adjustOpenBLandingToken => '[^']*'" "$gc" | sed "s/.*'\(.*\)'/\1/")
  gs=$(find "$d" -name google-services.json | head -1)
  nc=$([ -n "$gs" ] && grep -c '"package_name"' "$gs" || echo -)
  printf '%-12s adjust=%-14s openB=%-8s gs.clients=%s\n' "$d" "${at:-无}" "${ob:-无}" "$nc"
done
```

读结果按这个判断：

| 看到什么 | 含义 | 怎么做 |
| --- | --- | --- |
| token 有值、`gs.clients=1` | 已配完 | **什么都别建**，只核对 |
| token 是 `TODO_…`、`gs.clients=-` | 全新包 | 从第 1 步开始走全流程 |
| token 有值但 `gs.clients` > 1 | 忘了裁剪 | 只补第 7 步（裁剪 + 重新构建验证） |
| token 有值但 `gs.clients=-` | Adjust 好了、Firebase 没做 | 只走第二部分 |
| 两个包 token 相同 | **严重** | 立刻停下报告，不要自行改动 |

### 核对模式（包已配完时做这些，只读不写）

1. `gs.clients` 全部等于 1
2. 12 个 App Token 两两不重复，12 个 `OpenBLanding` token 两两不重复
3. 抽查 Adjust 后台：该 App 的事件列表正好 7 个，名字与上面那串完全一致
   （Adjust 还会自带一个 `General Revenue`，不算在这 7 个里，列表页会显示 8 行）
4. 抽查 Firebase：`settings/general` 里该包名存在，且 SHA 指纹区是空的
5. 文档里写的 token 与 `gate_config.dart` 里的一字不差

发现不一致 —— **报告，不要自己改**。这批包的配置是相互对齐的，
单独改一个包往往是把问题从「一处不一致」变成「两处不一致」。
