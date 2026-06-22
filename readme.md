# JianyingWorkflow

JianyingWorkflow 是一个本地剪映草稿生成工作流。项目包含一个 macOS SwiftUI 图形界面和一个 Python/CutCLI 流水线，用来把多场景图片/视频素材、文案、配音和字幕自动写入剪映草稿。

## 功能

- 通过 macOS App 选择脚本保存目录、视频名、图片/视频素材和多段文案。
- 为每个场景生成 `scenes.json` 和 `script.txt`。
- 调用 `CutCLITool/scripts/cutcli_pipeline.py` 自动生成剪映草稿。
- 使用 macOS `say` 生成配音，并自动添加字幕、音频和背景素材。
- 支持每个场景使用一张图片背景或一个视频背景。

## 应用截图
![截图](./app.png)

## 目录结构

```text
.
├── JianyingWorkflow/
│   ├── JianyingWorkflow.xcodeproj
│   └── JianyingWorkflow/
│       ├── ContentView.swift
│       ├── JianyingWorkflowApp.swift
│       └── Assets.xcassets/
└── CutCLITool/
    ├── config.json
    ├── inputs/
    │   └── scenes.sample.json
    ├── scripts/
    │   └── cutcli_pipeline.py
    └── outputs/
```

## 环境要求

- macOS
- Xcode
- Python 3
- 剪映专业版
- `cutcli` 命令可在终端中访问
- macOS 自带命令：`say`、`afconvert`、`afinfo`、`mdls`

## 使用 macOS App

1. 用 Xcode 打开：

   ```bash
   open JianyingWorkflow/JianyingWorkflow.xcodeproj
   ```

2. 运行 `JianyingWorkflow` scheme。
3. 在顶部选择脚本保存目录，默认会保存到桌面的 `JianyingWorkflowScripts`。
4. 输入视频名。
5. 为每个场景选择图片或视频素材，填写素材名称和文案。
6. 点击生成，App 会写出脚本文件并调用 CutCLI 流水线创建剪映草稿。

每次生成会创建一个带时间戳的目录，包含：

```text
scenes.json
script.txt
pipeline.log
```

## 使用命令行流水线

也可以不经过 App，直接调用 CutCLI 流水线：

```bash
cd CutCLITool
python3 scripts/cutcli_pipeline.py run --scenes inputs/scenes.sample.json --name 多背景测试
```

`scenes.json` 示例：

```json
{
  "scenes": [
    {
      "background_image": "../assets/scene1.png",
      "text": [
        "第一段用一张背景图。",
        "这一段字幕和配音只覆盖第一个背景。"
      ]
    },
    {
      "background_video": "/path/to/video.mp4",
      "text": "第二个场景可以使用视频背景。"
    }
  ]
}
```

每个场景支持：

- `background_image`：图片背景路径。
- `background_video`：视频背景路径。
- `text`：字符串或字符串数组。

同一个场景只能使用 `background_image` 或 `background_video` 其中一个。相对路径会按 `scenes.json` 所在目录解析。

## 配置

主要配置在 `CutCLITool/config.json`：

```json
{
  "drafts_dir": "/Users/wjr/Movies/JianyingPro/User Data/Projects/com.lveditor.draft",
  "canvas": {
    "width": 1080,
    "height": 1920
  },
  "voice": {
    "name": "Ting-Ting",
    "rate": 180,
    "gap_us": 250000
  },
  "caption": {
    "font_size": 8,
    "text_color": "#FFFFFF",
    "border_color": "#000000",
    "border_width": 2,
    "transform_y": -0.72
  },
  "cutcli": "cutcli"
}
```

常用配置说明：

- `drafts_dir`：剪映草稿目录。
- `canvas.width` / `canvas.height`：草稿画布尺寸，默认竖屏 `1080x1920`。
- `voice.name`：macOS 语音名称。
- `voice.rate`：语速。
- `voice.gap_us`：每句文案之间的间隔，单位是微秒。
- `caption.transform_y`：字幕垂直位置。
- `cutcli`：CutCLI 命令路径。

## 产物

命令行流水线会在 `CutCLITool/outputs/<项目名>_<时间戳>/` 下生成：

- `manifest.json`：生成摘要。
- `script.txt`：合并后的文案。
- `captions.json`：字幕时间轴。
- `audios.json`：音频素材信息。
- `images.json` 或 `videos.json`：背景素材信息。
- `voices/`：生成的 `.m4a` 配音文件。

剪映草稿会写入 `config.json` 中的 `drafts_dir`。

## 常见问题

- 如果找不到 `cutcli`，确认它已安装，并且在终端执行 `cutcli --help` 能正常输出。
- 如果视频素材读取失败，先用剪映、QuickTime 或其他工具转成标准 `MP4/H.264`。
- 如果剪映里看不到草稿，检查 `CutCLITool/config.json` 里的 `drafts_dir` 是否和当前剪映专业版草稿目录一致。
- 图片背景不建议使用 SVG，请先转成 PNG/JPG/JPEG。
- 旧的 `CutCLITool/outputs/` 和剪映测试草稿可以定期清理，避免占用磁盘空间。
