# typora-decipher

Typora 1.14.18（Windows x64）试用期常驻补丁：让试用保持 15 天、隐藏左下角“未激活”角标并自动关闭试用弹窗。

> 仅用于学习 / 个人研究。Typora 是付费软件，长期使用请购买正版授权；云同步、授权校验等联网功能本补丁不涉及。

## 给使用者的下载与安装

### 方式一：一键包（推荐）

1. 打开本仓库的 [Releases](../../releases/latest)，下载 `Typora分享包.zip`。
2. **右键 → 全部解压缩**（不要在压缩包预览里直接双击）。
3. 双击 `补丁\一键安装.cmd`，按窗口提示走完：
   - 没装 Typora：脚本会自动弹出 `typora-setup-x64.exe` 让你安装；
   - 已装 Typora：直接开始打补丁。
4. 看到 `[完成]` 后直接用 Typora 即可。以后重启电脑也不用手动开守护。

### 方式二：只拿脚本（自己装 Typora）

1. 自行安装 Typora 1.14.18（Windows x64）。
2. 本页点 `Code → Download ZIP`，解压。
3. 双击 `补丁\一键安装.cmd`（已装好 Typora 时不需要安装包）。

详细说明见 [使用说明.txt](使用说明.txt)。卸载：双击 `补丁\一键卸载.cmd`。

## 仓库里有什么

| 路径 | 说明 |
|---|---|
| `补丁/一键安装.cmd` | 入口：定位/安装 Typora → 界面补丁 → 后台守护 → 启动 Typora |
| `补丁/一键卸载.cmd` | 停止守护、删除自启、还原界面 |
| `补丁/setup_all.ps1` `uninstall_all.ps1` | 上面两个入口的实际逻辑 |
| `补丁/apply_quiet.ps1` `revert_quiet.ps1` | 写入 / 还原 `resources\window.html` 注入点与 `quiet.js` |
| `补丁/install_guard.ps1` `guard.ps1` `refresh.ps1` `quiet.js` | 后台守护与界面静默脚本 |
| `使用说明.txt` | 给朋友的完整操作说明 |

`typora-setup-x64.exe` 与 `Typora分享包.zip` **不进 git**（>100 MB 会被 GitHub 拒收），放在 Releases 附件里。

## 已知限制

- 仅 Windows 10/11 x64，免管理员权限。
- Typora 自动升级后守护约 15 秒内重写界面注入；若失效，重跑一次 `补丁\一键安装.cmd`。
- 已有 Typora 运行中时安装脚本会先结束 Typora 进程。
