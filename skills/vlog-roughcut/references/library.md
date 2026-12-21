# 我的影像库交接

下例中 `S` 为本技能的绝对路径。请在影像库和代码仓库以外的私有工作目录运行。需要 Python 3.9+。优先使用显式的 `--app` 或 `VLOG_LIBRARY_APP`，可指向应用包或内含的 FilmLibrary。仓库内的技能可自动找到同一仓库构建出的应用，也会查找 `~/Applications` 和 `/Applications`。库默认在 `~/Movies/我的影像库`，可用 `VLOG_LIBRARY_HOME` 或 `--library` 指定。全局选项置于 find 或 cut 前。不要创建空库或直接修改索引。

## 选一个入口

```sh
python3 "$S/scripts/vlog.py" find --handoff "$CODE" --out selected
python3 "$S/scripts/vlog.py" find --handoff latest --out last
python3 "$S/scripts/vlog.py" find --last-import --out batch
python3 "$S/scripts/vlog.py" find --receipt intake.json --out from-receipt
python3 "$S/scripts/vlog.py" find --from "$FIRST_DAY" --until "$LAST_DAY" --device pocket --out scenic
python3 "$S/scripts/vlog.py" find --event "$EVENT" --status 精选 --out picked
python3 "$S/scripts/vlog.py" find --draft --out current
python3 "$S/scripts/vlog.py" find --version "$VERSION" --out resume
```

- 本机 `FilmLibrary status` 的 `bridge` 为 2 时支持交接单、最近导入、草稿回存和定制成片归档。`$CODE` 是应用生成的完整 FL- 编号。交接单固定当时的范围，草稿或版本还含镜头顺序与本片取舍。`latest` 只表示最近明确生成的交接单。`--last-import` 只取最近一次实际导入，重复项按 `matching` 全指纹去重。`--receipt` 也可用命令行的原始导入 JSON。部分失败、空批次和相册计数需另行核对，不能套用上一批。
- 没有交接单时按用户指定的日期、事件或设备查库。日期含两端。设备筛选支持 `--device pocket`、`action`、`nano`、`iPhone`、自定义名称或 `DJI`（全部 DJI）。导入后如需修正标签，用应用的「更正设备」。输出时长与方向不要放进素材检索词。需要入库时调用影像库的导入入口，范围按本次要求限定。照片授权用应用界面，不直接读照片数据库。已经入库的素材按 ID 取回，不再复制一份素材库。
- `history` 查历史版本，`status` 查当前草稿。续剪会写出 edit.json。要补镜头时在同一授权范围另取候选，用 `--base` 传入上版 review.json。若只有续剪的 pool.json，先用上版 edit.json 运行一次无写库参数的 cut 取得 review.json。
- 先看 pool.json 的 items、skipped、locks、exclude。manual 是人工全库标记，manualPick 是指定采样点，pick 是代表画格，hit 是检索或交接指向的画格。shots 含采样和预览区间。usePixels 为真时，原片已确认需忽略设备旋转，手工提帧和定制渲染也要忽略旋转元数据。遇到锁定与拒选、离线冲突先解决，不能换成同名文件。

## 选点与输出

`board.py` 依赖 Pillow，抽视频帧还需 FFmpeg。缺 Pillow 可用 Codex 自带的 Python 环境，或直接逐张查看 thumb 并用 ffmpeg 抽样。下例应换成真实 ID 与区间，入出点按原片秒数。id 用完整 SHA-256 或本次唯一的至少十位前缀。shot 从 0 开始，不填按中点匹配最近采样。锁定只固定来源和区间，exclude 按整条素材排除。

```json
{
  "name": "穿过山口",
  "style": "旅行日记",
  "aspect": "横屏",
  "exclude": ["f0f98b21ad"],
  "cuts": [
    {"id":"5a61f434ca","start":2.4,"end":5.5,"reason":"弯道展开时露出山口","lock":true},
    {"id":"7d409b162c","start":8.3,"end":12.0,"reason":"接同一方向的湖岸移动，留到风声结束"}
  ]
}
```

```sh
python3 "$S/scripts/board.py" batch/pool.json --out shots
python3 "$S/scripts/vlog.py" cut batch/pool.json edit.json --limit 10 --out check
python3 "$S/scripts/board.py" batch/pool.json --plan check/plan.json --out boundaries
python3 "$S/scripts/vlog.py" cut batch/pool.json edit.json --limit 10 --out v1 --export
python3 "$S/scripts/board.py" batch/pool.json --plan v1/plan.json --movie "$MOVIE" --out qc
```

- 每次用新输出目录。cut 默认只生成 plan.json 和本片 review.json。`--base v1/review.json` 继承排除和锁定。保留上版，用户明确解除某项约束时只更新工作副本对应条目。硬时长用 `--limit 秒`，给封装留几帧余量。
- 用户明确要存入影像库草稿时用 `--save-draft`，仅请求方案就不写库。`--export` 调用应用从原片渲染、保存本片取舍、登记使用记录和新版本。未归档草稿默认受保护，另出成片加 `--keep-draft`，明确替换时才加 `--switch-draft`。保留工作目录中的 previous-draft、previous-review 及可能的 previous-delivery。不要并发写库，出现中断先查 history。切回应用可看到新成片，勾选或编辑时暂缓刷新，也可按 ⌘R。
- 从 edition.json 的 path 找到 成片.mp4。原生版本还包括 clips、剪辑清单.csv、剪辑工程.json、校验.json。影像库统一存储本片锁定与排除，续剪时自动读回。清单含私人路径，默认只给本机用户。

## 特殊画幅与声音

原生导出支持横屏 1920×1080、竖屏 1080×1920、方形 1080×1080，30 fps，至多 180 段。`--music` 会从头循环、降音量并混入原声。续剪原生版本时，已登记的配乐会沿用原文件及指纹，音源移走或内容改变会停止。确认换曲再指定 `--music 新文件`，明确只留原声才用 `--original-sound`。早期版本未保存音源时先检查旧片及原对话，不推定原曲。用户指定原曲高潮、独立声音设计、特殊比例、4K、字幕、叠化或调色时，按实际要求使用原片制作定制版。

```sh
python3 "$S/scripts/vlog.py" cut batch/pool.json edit.json --out check
python3 "$S/scripts/vlog.py" cut batch/pool.json edit.json --register "$MOVIE" --production-notes "$NOTES" --out v1
```

- `$MOVIE` 指已完成且检查过的本地 MP4。edit.json 中 aspect 填实际方向，cuts 照实填引用的库中原片及时间点。`$NOTES` 简述构图、叠化、音乐版本与入点、字幕或额外制作工程的位置。没有可追溯的原片清单时独立交付，别虚构关联。
- `--register` 由应用校验原片、复制并核对成片指纹、完整解码、保存真实规格，保留成片原字节。没有二次混音或转码，也不按原片时长伪造编号片段。清单记录来源，实际输出时间线可能包含转场或额外画面。需按真实时间线验片，不能用简单累加代替。若用户需要剪映接续，另保留实际编号片段和制作工程。
- 续剪定制版先看 find 生成的 delivery.json 和原版成片。延续实际画幅和声音要求，重做后再登记新成片。明确要改回原生规格时才用 `--native --export`。本机版本未支持 `--register` 时请单独交付并注明未入库。
