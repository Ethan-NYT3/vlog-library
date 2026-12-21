# Vlog Library · 我的影像库

**把 iPhone 和 DJI 拍的同一次旅行，整理到 Mac 上的同一个事件里。**

[English](README.en.md) · [试用演示](#先用八个镜头试试) · [导入指南](docs/guide.md) · [粗剪 Skill](skills/vlog-roughcut/SKILL.md) · [Apache-2.0](LICENSE)

![我的影像库实际界面，按拍摄日展示由本机生成的八段旅行素材，含 iPhone、Pocket、Action 和 Nano 示例](docs/previews/library.png)

同一段视频，存储卡上有一份，手机又同步了一份。Vlog Library 按原片内容去重，保留你选过的镜头。下次要用那段傍晚的海边列车，按日期、设备或标签就能找回原片，查看它用在哪一版成片里。

- **导入**　从 Mac「照片」按日期取原件，或从相机、读卡器和本地文件夹导入。相机复制后用 SHA-256 复核。
- **挑片**　给镜头打标签，标记精选、备选或拒选。可更正拍摄设备，保留原片位置。
- **交接**　把选中的素材交给可选的 `vlog-roughcut` Skill。影像库保存草稿、剪辑清单和成片版本，还能找回每段画面的来源。

## 先用八个镜头试试

需要 **macOS 15+** 和带 macOS 15 或更新 SDK 的 Xcode Command Line Tools。尚未安装开发工具时，先运行 `xcode-select --install` 并完成安装。

```sh
git clone https://github.com/Ethan-NYT3/vlog-library.git
cd vlog-library
zsh demo.sh
```

演示在 Mac 上生成 5 段视频、3 张照片和 1 份重复文件，实际导入后留下 8 项。无需连接相机、授权照片、安装 FFmpeg 或配置 AI 账号。上图就是这座演示库。

打开 **我的精选 → 交给粗剪**，确认只选中了帆船、列车和雪山三个镜头。也可以搜「灯塔」或按设备筛选。演示库位于 `.build` 下的独立临时目录，只用于试用。退出用 `⌘ Q`。

<details>
<summary>查看这三个镜头的交接界面</summary>

![交接前明确列出三条视频、来源和预览，原片留在本机](docs/previews/handoff.png)

交接单在同一台 Mac 上记录所选素材的 ID。生成交接单时不会向任何对话发送内容。安装可选 Skill 后，可以用完整编号指定这批素材，让助手先做一版草稿。[查看交接、续剪和导出示例](skills/vlog-roughcut/references/library.md)

</details>

## 导入自己的素材

在项目目录运行以下命令，打开正式应用。应用界面为简体中文，个人库默认在 `~/Movies/我的影像库`。

```sh
zsh build.sh
open "./我的影像库.app"
```

打开「导入素材」，给这趟出行的每一批素材填写同一个事件名。

| 来源 | 怎样导入 |
| --- | --- |
| iPhone / iCloud 照片 | 在应用内授予照片权限，选择起止日期，先查数量。默认取 `IMG_` 开头的视频。存于云端的原件可能需要 iCloud 下载 |
| DJI Pocket、Action、Nano | 选择 USB 文件传输模式或使用读卡器。Mac 挂载带有 `DCIM` 的卷后，选卷并预查数量。改过文件名前缀时，核对范围后勾选「包含其他文件名」 |
| 其他相机和硬盘 | 选择「本地文件夹」并填写设备名。固定硬盘可原位引用。对临时目录和存储卡，请取消「只建立索引」并保留原件备份 |

只有 `DJI_` 前缀时会保留通用 DJI 标签，确认型号后可批量更正。Pocket 和 Action 的测试使用模拟卡与合成元数据。实际连接取决于机型、固件和挂载方式。参见 [DJI 导出指引](https://repair.dji.com/help/content?customId=01700009294&lang=en&paperDocType=ARTICLE&re=US&spaceId=17) 和 [Pocket 3 常见问题](https://www.dji.com/osmo-pocket-3/faq)。

支持 MP4、MOV、M4V、JPEG、HEIC、HEIF、PNG、TIFF 等常见格式，解码取决于 macOS。跳过 LRF、THM、SRT 等伴随文件。需要无线传输、RAW 冲洗或全景拼接时请另用相应工具。

## 按需安装

| 用途 | 依赖 |
| --- | --- |
| 导入、归档、查找、人工选片、生成交接单 | 使用 macOS 原生框架。可选 ffprobe 补充部分 MOV 型号识别 |
| 原生导出、校验定制 MP4 | Python 3 和 FFmpeg，需含 ffprobe、libx264、AAC 和支持 `reset_sar` 的 scale 滤镜。建议 FFmpeg 8 |
| 粗剪 Skill | Python 3.9+。运行 `zsh Scripts/install-skill.sh` 关联本机 Codex，已有同名技能会保留。拼图预览另需 Pillow，视频抽帧需 FFmpeg |
| 完整测试 | Python 3.11+、含 libx265 的 FFmpeg、可用的 macOS 图形会话 |

使用 Homebrew 时可运行 `brew install python ffmpeg`。`python3 -B Scripts/doctor.py` 检查环境，`zsh Tests/run.sh` 运行合成素材回归。查询命令行选项请运行 `"./我的影像库.app/Contents/MacOS/FilmLibrary" help`。

## 隐私与反馈

应用没有遥测或项目上传入口。构建采用本机临时签名，重建后可能需要重新授予照片权限。原片、缩略图、交接单、CSV 和剪辑记录可能含私人信息，请分开保管源码、素材库和剪辑工作目录。使用外部助手前请确认素材处理范围。[查看隐私说明](SECURITY.md)

如果它帮你省下了一次手动整理，欢迎点右上角 **Star**。用过真实相机的话，也欢迎[报告机型和连接结果](https://github.com/Ethan-NYT3/vlog-library/issues/new?template=camera.yml)，成功和失败都很有用。请勿附带私人素材、路径或序列号。

[贡献指南](CONTRIBUTING.md) · [更新记录](CHANGELOG.md) · [Apache License 2.0](LICENSE)（专利许可见第 3 条）。第三方工具各自授权。本项目独立开发，与 Apple、DJI 等厂商无隶属关系。
