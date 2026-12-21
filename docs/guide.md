# 从导入到粗剪

[返回首页](../README.md) · [Skill 交接协议](../skills/vlog-roughcut/references/library.md)

## 用合成素材试用

先在项目根目录执行 `zsh build.sh`。示例需要完整测试依赖，使用临时目录，随系统清理后可能消失。所有命令在同一个终端运行。

```sh
APP="$PWD/我的影像库.app/Contents/MacOS/FilmLibrary"
DEMO="$(mktemp -d)"
zsh Tests/generate.sh "$DEMO/card"
export VLOG_LIBRARY_HOME="$DEMO/library"
"$APP" devices --folder "$DEMO/card"
"$APP" dji --folder "$DEMO/card" --count
"$APP" import --folder "$DEMO/card" --event 周末散步
"$APP" verify --hash
"$APP" --library "$DEMO/library"
```

1. 计数只看 `DCIM`，应有一段视频和一张照片。整个文件夹还含一条竖屏视频、一份重复视频和伴随文件。
2. 导入后应看到三个唯一原片。重复执行导入不会增加原片数量。`verify` 的 `changed` 和 `offline` 应为空。
3. 在应用里搜索「周末散步」，用「多选」勾选两项，打开「交给粗剪」核对范围并生成编号。可以试着更正某一条的设备标签，再按设备筛选。
4. 退出应用后，可在同一终端试用下方交接命令。完成后执行 `unset VLOG_LIBRARY_HOME`，避免继续把正式素材导入临时库。

## 相机与存储卡

先确认「访达」中看得到卷和 `DCIM`。设备支持时选择 USB 文件传输模式，使用能传数据的线。若机器只显示充电、摄像头或其他非磁盘模式，可以改用读卡器，或先将原片导出到一个本地文件夹。

- 「DJI 相机」只读取选中卷的 `DCIM`。检测时查看目录和文件名。多卷同时连接请明确选择一个，切换后重新检查型号与文件名选项。导入前可按日期和照片开关检查数量及容量。数量包含可能已入库的原片，日期检查可能读取元数据，正式导入才校验内容并去重。
- 默认认 DJI 或 OSMO 开头并接下划线、短横线或数字的文件名。自定义名称可勾选「包含其他文件名」，此时会纳入所选 `DCIM` 下所有支持的文件。混用卡建议改走「本地文件夹」并选更小的目录。
- 型号优先使用明确指定的标签，再看可识别的厂商与型号、文件名中的系列标识、卷名或目录线索。仅有 `DJI_` 前缀时无法据此区分 Pocket、Action 和 Nano。自动识别有误可用「更正设备」。同一个文件再次导入会保留原有标记，更正只更新库标签及清单。
- 自动归档默认关闭。手动开启后只在本次运行中、单个可识别的设备接入时生效，会读取所有日期和默认名称下的兼容照片与视频。需要日期限制、自定义文件名或选择多个卷时请手动导入。
- 伴随的低码率预览、字幕、代理文件和未支持的格式不会被归档。请自行额外保留需要的伴随文件。这款工具不执行清卡操作。

```sh
# 在源码目录中指定应用
APP="$PWD/我的影像库.app/Contents/MacOS/FilmLibrary"
"$APP" devices

# 将 CARD 设置为卷根目录或 DCIM 的绝对路径
"$APP" dji --folder "$CARD" --from 2025-03-01 --until 2025-03-02 --count
"$APP" dji --folder "$CARD" --from 2025-03-01 --until 2025-03-02 --event 周末散步

# 如果文件用了自定义前缀，核对来源后再放宽名称限制
"$APP" dji --folder "$CARD" --device action --include-other --videos --count
```

`--source` 接受 `devices` 返回的挂载路径。`--folder` 可用于本地复制出的卡目录。两者选一。`nano` 是保留的兼容命令，会明确指定 Nano。不同相机请优先用 `dji`。命令行参数置于动词之后。

## 手机与一般文件夹

在 Mac「照片」确认原片已同步，首次从应用点「iPhone 照片」并授权。可限制访问范围。仅能读取已授权且在系统照片库里可见的内容。照片入口要求起止日期，默认只取 `IMG_` 视频。按需要勾选照片，或放宽文件名前缀。隐藏项目、截图和录屏会被跳过。计数不下载原片，导入云端原件时 PhotoKit 可能访问网络。

```sh
"$APP" photos --from 2025-03-01 --until 2025-03-02 --count
"$APP" photos --from 2025-03-01 --until 2025-03-02 --event 周末散步 --pictures

# 将 MEDIA 设置为包含原片的文件夹
"$APP" import --folder "$MEDIA" --event 周末散步 --device GoPro
```

普通文件夹在命令行默认校验复制，`--reference` 只建索引。界面会为一般本地目录预选原位引用，实际操作以复选框为准。引用模式适用于会长期保留的硬盘目录。拔掉硬盘、移动或修改源文件都会影响后续剪辑。

日期含首尾两天。优先采用系统照片的拍摄时间、DJI 文件名时间、媒体元数据，最后尝试修改时间。按导入时 Mac 的本地时区处理，无时区的相机时间按本地解释。跨时区拍摄或相机时钟不准时，建议先放宽日期范围，再核对结果。

## 选片和交接

```sh
"$APP" search --device DJI
"$APP" search --query 'Pocket'
"$APP" search --device action --videos
"$APP" handoff --event 周末散步

# 刚执行 handoff 后，可取这一次的交接单
WORK="$(mktemp -d)"
python3 -B skills/vlog-roughcut/scripts/vlog.py --app "$APP" find --handoff latest --out "$WORK/selection"
```

交接单固定当时的素材范围。正在剪多个项目时，请用完整编号代替 `latest`。`--last-import` 是最近一次实际导入所匹配的素材，含重复命中的原片。交接和导入不能互换。手动精选与拒选作用于全库，某一版的锁定和排除只约束那部作品。

有 Skill 时，可以说“用这张交接单剪 30 秒竖屏，保留环境声，先存草稿”。交接单只在本机，助手还需具备访问相应库和应用的权限。只在明确要回存或导出时使用相应选项，详见 [Skill 示例](../skills/vlog-roughcut/references/library.md)。

## 存储和备份

- 默认存放于 `~/Movies/我的影像库`。`--library` 可显式指定目录，优先于 `VLOG_LIBRARY_HOME`。如需通过终端打开另一座库，请执行 `"$APP" --library "$LIBRARY"`，先将 `LIBRARY` 设置为绝对路径。双击应用通常不会继承终端的环境变量。
- 「年份 / 事件」下分为「01 原片」「02 素材索引」「03 选片」「04 剪辑工程」「05 成片」。原片位置清单记录真实位置。事件调整或更正标签后请用索引查找原件。
- 全局索引保存素材记录、缩略图、最近导入、交接单、草稿与版本。手工移动库内原件或直接编辑索引可能使关联失效。备份时退出应用，保留整座库、外部引用和使用过的配乐。
- `"$APP" verify --hash` 会读回全部在线原件，检查内容变动。查看 `offline`、`changed`、`missingImages`。出现失败或数量不符时先保留设备上的原件。校验只能检查已经登记的文件。
- 原生导出需要可用的 Python 3、ffmpeg 与 ffprobe。默认检查常见 Homebrew、MacPorts 目录和应用环境中的 PATH。可把 `VLOG_LIBRARY_FFMPEG_DIR` 设为两个可执行文件所在目录的绝对路径，再从同一终端启动。导出前请确认磁盘空间足够，包括中间片段和最终成片。

## 常见问题

| 现象 | 建议 |
| --- | --- |
| 检测不到来源 | 检查 USB 模式、读卡器和可移动卷权限。确认出现 `DCIM`，再点「重新检测」。只有媒体子目录时直接选本地文件夹 |
| 日期符合却计数为零 | 核对照片开关、前缀、时区和权限。文件夹自定义名称要明确放宽筛选 |
| 只有 DJI 标签 | 选择已知系列后导入，或批量更正。安装 ffprobe 可识别部分无法由系统直接读取的 MOV 标签 |
| 旧的候选池被拒绝 | 标记、设备或原片状态发生变化时重新执行 `find`，核对后再剪 |
| 没有找到同名 Skill | 可直接使用仓库脚本。安装脚本不会覆盖同名目录，需要多个版本时用不同的 `CODEX_HOME` |
| 需要报告问题 | 先用合成素材复现，按[隐私说明](../SECURITY.md)删去路径、媒体名和交接编号 |
