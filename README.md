# 雾凇精简版 · Rime 输入法配置

把 [weasel](https://github.com/rime/weasel)（小狼毫）+ [rime-ice](https://github.com/iDvel/rime-ice)（雾凇拼音）
调成一套**开箱即用**的配置：

- **零广告**、零弹窗、零云同步 —— 纯本地开源，没有皮肤商店和资讯推送
- **省内存**：只留一个方案，实测 30 MB 左右（默认 11 个方案全开会到 60 MB+）
- **省磁盘**：168 MB（默认 213 MB）
- **好看**：Apple Mist 液态玻璃主题，8 套配色，跟随系统深色模式自动切换
- **个人词库**：一行一个词，脚本自动注音，编译进词库最高优先级
- **模糊音**：zh/z、ch/c、sh/s、n/l、in/ing、en/eng 互认，打错也能出词
- **终端类应用英文直通**：VS Code、Windows Terminal、Git Bash、WSL 里默认英文，不弹候选框
- **修好 32 位程序**：老版 Electron 客户端（企业 OA、IM）也能正常调用输入法

---

## 装

### 前置

| 需要 | 说明 |
| --- | --- |
| Windows 10 / 11 | x64 |
| [Weasel 0.17.4](https://rime.im/download/) | 没装的话脚本会试着用 winget / choco 装 |
| Python 3 | 用来生成个人词库，装的时候记得勾 "Add to PATH" |
| git | 用来拉 rime-ice；没有会自动走 zip 下载 |

### 一条命令

```powershell
# 先下载这个仓库
git clone https://github.com/zaijianleba/rime-ice-lite.git
cd rime-ice-lite

# 装
powershell -ExecutionPolicy Bypass -File install.ps1
```

或者不下载，直接跑：

```powershell
irm https://fastly.jsdelivr.net/gh/zaijianleba/rime-ice-lite@main/install.ps1 | iex
```

`raw.githubusercontent.com` 在国内多数网络下访问不了，上面这条用的是 jsdelivr 的 Fastly 节点，
国内可直连。如果还是不通，换成 GitHub 代理：

```powershell
irm https://gh-proxy.com/https://raw.githubusercontent.com/zaijianleba/rime-ice-lite/main/install.ps1 | iex
```

装完先按 Windows 的 `Win+Space`，在系统输入法列表中选择 **Rime**。进入 Rime 后，`Ctrl+Space` 可切换中英文。首次编译要等 2–5 分钟。

安装包内置了一份个人词库。若电脑无法访问 Python 包源，安装仍可完成；安装后若要重新生成个人词库，再安装 `pypinyin` 即可。

### 参数

| 参数 | 作用 |
| --- | --- |
| `-Fix32Bit` | 额外注册 32 位 TSF 组件（老 Electron 客户端用得上），会弹 UAC |
| `-KeepAllSchemas` | 保留雾凇全部 11 个方案，内存会到 60 MB+ |
| `-NoDeploy` | 只准备文件，不编译（想先看看改了什么） |
| `-Yes` | 不问确认 |

```powershell
# 例如：顺手修好 32 位程序
powershell -ExecutionPolicy Bypass -File install.ps1 -Fix32Bit
```

---

## 用

### 加自己的词

编辑 `%APPDATA%\Rime\my_words.txt`，一行一个词：

```
嵌入式
单片机
车机
```

想调优先级就加个 Tab 和数字（越大越靠前，默认 10000）：

```
车机	15000
```

然后重建 + 重编译：

```powershell
cd $env:APPDATA\Rime
python build_my_dict.py my_words.txt
& "$env:ProgramFiles\Rime\weasel-0.17.4\WeaselDeployer.exe" /deploy
```

#### 不想公开的词放哪

公司名、住址、车名、账号这类不该进公开仓库的词，放同目录的
`my_words.local.txt`（已被 `.gitignore` 忽略），格式完全一样：

```powershell
python build_my_dict.py my_words.txt my_words.local.txt
```

两个词表会按顺序合并，同名的词以先出现的为准。重新安装或升级时
`my_words.local.txt` 会被自动保留，不会丢。

### 从自己的聊天记录挖词

`tools/mine_chat.py` 会从 Hermes 的会话数据库里找出**你自己敲过**的高频词
（只读 `role='user'` 的消息，排除工具日志和代码），输出候选列表：

```powershell
python tools/mine_chat.py --top 500 --minfreq 3
python tools/filter_new.py      # 和雾凇已有词库求差集，只留真正缺的
```

思路是"只补雾凇没有的词"——187 万条的词库不缺量，缺的是你的专有名词。

### 换主题

`overlay/weasel.custom.yaml` 里 8 套现成的：

```
apple-mist-light-sage   薄荷绿（默认浅色）
apple-mist-light-sky    天蓝
apple-mist-light-lilac  淡紫
apple-mist-light-sand   沙色
apple-mist-dark-*       对应的深色版
```

改这两行即可：

```yaml
style/color_scheme: apple-mist-light-lilac
style/color_scheme_dark: apple-mist-dark-lilac
```

想要更透明就把 `back_color` 尾两位（alpha）从 `D9` 提到 `E8`；想要更小的圆角把
`corner_radius` 从 `13` 调到 `8`。

---

## 里面有什么

```
overlay/                 覆盖到 Rime 用户目录的配置文件
  default.custom.yaml    只留 rime_ice 一个方案（省内存的关键）
  rime_ice.custom.yaml   用户词典学习 / 整句 / 长词补全 / 7 候选 / 8 条模糊音
  weasel.custom.yaml     Apple Mist 主题 + 应用兼容 + 关通知托盘
  my_words.txt           个人词表，203 个词，改这个就行
  my_words.local.txt     私有词表（自己新建，不进仓库）
tools/
  build_my_dict.py       词表 -> my.dict.yaml（pypinyin 自动注音）
  patch_dict.py          把 - my 挂进 rime_ice.dict.yaml 的 import_tables
  mine_chat.py           从 Hermes 会话里挖你自己的高频词
  filter_new.py          挖出来的词和雾凇词库求差集
  fix-weasel-x86.ps1     注册 32 位 TSF 组件
install.ps1              一键安装
install.cmd              双击版
fix-32bit.cmd            单独修 32 位，右键以管理员运行
```

**仓库里不含 rime-ice 本体**（68 MB，含 187 万词条）。安装脚本会现场拉一份，
所以你拿到的是"配置 + 你的词"，不是一份臃肿的副本。

---

## 踩过的坑

这些都是实际调试出来的，写在配置注释里省得再踩一遍：

1. **`patch: style:` 会整块覆盖**，把 rime-ice 自带的 `color_scheme` 冲掉，
   候选框变全透明。要用斜杠路径 `style/color_scheme:` 单独打补丁。
2. **`rime_ice.dict.yaml` 不是标准 YAML**，`yaml.safe_load` 会报 tab 错误，
   编辑器插件也可能拒绝写入。用 Python 直接读写文本。
3. **`build/*.table.bin` 是 marisa-trie 压缩格式**，`grep` 查词永远 MISS。
   验证部署成功要看日志里的 `collecting entries from my.dict.yaml`。
4. **`table.bin` 里 `- my` 放最后权重最高**，放前面会被上游词库的同名词条覆盖。
5. **32 位程序看不到输入法**，不是 Electron 版本问题，是只注册了 64 位 TSF。
   补 `SysWOW64\weasel.dll` 并注册即可。
6. **0.17.4 官方版没有毛玻璃**（`blur_window` 只在 fxliang 分支），
   想要玻璃感只能靠半透明 + 圆角 + 阴影凑。

---

## 卸载 / 回滚

安装脚本把你原来的 `%APPDATA%\Rime` 改名成 `Rime.backup.<时间戳>`，
想回去就把新目录删掉、把备份改回来，然后重新 `/deploy`。

---

## 许可证

配置和脚本：MIT。
rime-ice 是 GPL-3.0，weasel 是 GPL-3.0，都按各自协议使用。

主题 [Apple Mist](https://github.com/Yester03/rime-theme) 版权归 yester-code。
