# 我的影像库 · Vlog Library

[English](README.en.md) · [使用指南](docs/guide.md) · [粗剪交接](skills/vlog-roughcut/references/library.md) · [隐私与安全](SECURITY.md)

一款给 Mac 用的本地素材管理工具。把同一次出行的 iPhone、DJI 相机和硬盘素材归入同一个事件，按内容去重，保留原片、人工选片、剪辑方案和成片之间的对应关系。

**先整理，再决定怎么剪。** 应用可以独立运行。选中要交给剪辑助手的素材，生成一张交接单。可选的 [vlog-roughcut Skill](skills/vlog-roughcut/SKILL.md) 负责选镜头、定节奏和编排，应用按明确的方案导出或登记成片。只做归档无需安装 Skill 或登录模型服务。

## 从源码启动

需要 macOS 15 或更新版本、支持 macOS 15 SDK 的 Xcode Command Line Tools。界面为简体中文。下载源码并解压，在项目目录打开终端。

```sh
# 如果还没有开发工具，先运行 xcode-select --install 并完成安装
zsh build.sh
open "./我的影像库.app"
```

应用采用本机临时签名。首次使用「iPhone 照片」时，在应用内授予所需照片权限。重建应用后，macOS 可能再次询问。

| 用途 | 额外组件 |
| --- | --- |
| 导入、归档、查找、人工选片、生成交接单 | 无需额外服务。安装 ffprobe 可补充部分 MOV 型号识别 |
| 原生导出、校验定制 MP4 | Python 3 和 FFmpeg，需含 ffprobe、libx264、AAC 和支持 `reset_sar` 的 scale 滤镜。建议 FFmpeg 8 |
| 运行 Skill 脚本 | Python 3.9+。拼图预览另需 Pillow，视频抽帧需 FFmpeg |
| 运行完整测试 | Python 3.11+、含 libx265 的 FFmpeg、可用的 macOS 图形会话 |

已使用 Homebrew 的用户可运行 `brew install python ffmpeg`。`python3 -B Scripts/doctor.py` 会报告可用功能，检查过程不枚举素材或账号。

## 第一次导入

打开「导入素材」，选择来源并填写同一个事件名，例如“周末散步”。

| 来源 | 操作与边界 |
| --- | --- |
| iPhone 照片 | Mac「照片」中按起止日期读取。可点「本周」和「先查数量」，默认取 `IMG_` 开头的视频。云端原件可能需要通过 iCloud 下载 |
| DJI Pocket、Action、Nano | 连接相机并选择文件传输，或插入存储卡。Mac 挂载带 `DCIM` 的存储卷后，选择该卷并点「先查数量」。原片校验复制到本机 |
| 其他相机或已有目录 | 选「本地文件夹」，可自定义设备名。固定硬盘可原位引用。对存储卡或临时目录，请取消勾选「只建立索引」 |

相机入口默认筛选 DJI 和 OSMO 命名的原片。自定义前缀请先核对卷，再勾选「包含其他文件名」。遇到多个来源必须明确选卷。没有可靠型号线索时只标为 `DJI`，可以单条或批量更正设备。已有库不会自动重命名或移动。

支持 MP4、MOV、M4V、JPEG、HEIC、HEIF、PNG、TIFF 等常见格式，解码能力取决于 macOS。跳过 LRF、THM、SRT 等伴随文件。仅提供本机可读取的卷和文件夹导入，不提供设备遥控、无线同步、RAW 冲洗或全景拼接。Pocket 和 Action 的回归测试使用模拟卡与合成元数据，实机取决于机型、固件和挂载方式。可参考 [DJI 导出指引](https://repair.dji.com/help/content?customId=01700009294&lang=en&paperDocType=ARTICLE&re=US&spaceId=17) 和 [Pocket 3 常见问题](https://www.dji.com/osmo-pocket-3/faq)。

## 试用与交接

- [用生成的测试素材试用](docs/guide.md#用合成素材试用)。全程无需连接相机或授权照片。
- 在应用中选片、标记精选或拒选。生成交接单后，把完整的 `FL-` 编号交给同一台 Mac 上的粗剪助手。最近一次导入和最近一次交接是两个范围。
- 可选运行 `zsh Scripts/install-skill.sh`，把仓库内的 Skill 链接到本机 Codex 技能目录。已有同名技能会保留。也可以直接用 [命令行脚本](skills/vlog-roughcut/references/library.md)。
- 在项目目录运行 `"./我的影像库.app/Contents/MacOS/FilmLibrary" help` 查看命令。设备、库目录、筛选和导出示例见[使用指南](docs/guide.md)。

## 数据与验证

默认库在 `~/Movies/我的影像库`。可以用绝对路径环境变量 `VLOG_LIBRARY_HOME` 另选目录。原位引用依赖源盘保持可用。请独立备份影像库和引用的原片，校验复制完成前保留相机或手机原件。

应用没有账号、遥测或项目上传入口。原片、缩略图、交接单、索引、CSV 和剪辑记录均可能含私人信息。请将影像库与工作目录放在源码目录之外。启用外部剪辑助手前请确认素材处理范围。详见[隐私与安全](SECURITY.md)。

```sh
python3 -B Scripts/release.py --check
zsh Tests/run.sh
```

见[贡献与验证说明](CONTRIBUTING.md)和[更新记录](CHANGELOG.md)。项目按 [Apache License 2.0](LICENSE) 提供，专利许可见第 3 条。第三方工具由使用者自行安装，遵循各自许可。本项目独立开发，与 Apple、DJI 等厂商无隶属关系。
