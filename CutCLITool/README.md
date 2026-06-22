# CutCLI 本地剪映草稿流水线

只保留一个调用接口：

```bash
python3 scripts/cutcli_pipeline.py run --scenes inputs/scenes.sample.json --name 多背景测试
```

`inputs/scenes.sample.json` 示例：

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
      "background_image": "../assets/scene2.png",
      "text": [
        "第二段可以换成另一张图。",
        "字幕、配音和背景会继续顺序拼接。"
      ]
    }
  ]
}
```

这个命令会根据多场景 JSON 自动生成配音、字幕、背景轨道，并写入剪映草稿。

每个 scene 支持：

- `background_image`：图片背景路径。
- `background_video`：视频背景路径。
- `text`：字符串或字符串数组。每一句会单独配音并生成字幕。

每个 scene 只能选一个背景：`background_image` 或 `background_video`。

相对路径按 `scenes.json` 所在目录解析。例如 `inputs/scenes.sample.json` 里的 `../assets/scene1.png` 会指向项目里的 `assets/scene1.png`。

## 配置

配置文件：[config.json](/Users/wjr/Desktop/work/Ai/jianyingworkflow/CutCLITool/config.json)

常用项：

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
  }
}
```

说明：

- `canvas.width/height`：画布尺寸，默认竖屏 `1080x1920`。
- `voice.name`：macOS 语音名称。
- `voice.rate`：语速。
- `voice.gap_us`：每句字幕和配音之间的间隔，单位是微秒。
- `caption.transform_y`：字幕垂直位置，`-1` 更靠下，`1` 更靠上。

查看 CutCLI 草稿摘要：

```bash
CUT_DRAFTS_DIR="/Users/wjr/Movies/JianyingPro/User Data/Projects/com.lveditor.draft" \
cutcli draft info "<草稿ID>" --pretty
```

## 产物位置

本地流水线产物：

```text
outputs/<项目名>/
```

包含：

- `manifest.json`：本次生成摘要。
- `script.txt`：实际文案。
- `captions.json`：字幕时间轴。
- `audios.json`：音频素材信息。
- `images.json` 或 `videos.json`：背景素材信息。
- `voices/`：本地生成的 `.m4a` 配音。

剪映草稿产物：

```text
/Users/wjr/Movies/JianyingPro/User Data/Projects/com.lveditor.draft/<草稿ID>/
```

CutCLI 会把素材复制到剪映草稿的 `Resources/` 目录。

## 注意事项

- CutCLI 的时间单位是微秒，脚本已自动处理。
- Mac 上“自动生成草稿”稳定；“自动点击剪映导出”暂不做，当前流程停在打开剪映手动导出。
- 如果 CutCLI 全局默认目录没生效，脚本会对每次命令显式设置 `CUT_DRAFTS_DIR`。
- 视频素材如果无法读取宽高或时长，先用剪映、QuickTime 或其他工具转成标准 `MP4/H.264`。
- 这台机器磁盘剩余空间有限，跑批量任务时定期清理旧的 `outputs/` 和不用的剪映测试草稿。
