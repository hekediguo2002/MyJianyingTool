#!/usr/bin/env python3
"""Generate a Jianying draft from a multi-scene JSON file."""

from __future__ import annotations

import argparse
import json
import os
import re
import subprocess
import sys
from dataclasses import dataclass
from datetime import datetime
from pathlib import Path
from typing import Any


ROOT = Path(__file__).resolve().parents[1]
CONFIG_PATH = ROOT / "config.json"


@dataclass
class LineAudio:
    text: str
    m4a_path: Path
    duration_us: int
    start_us: int
    end_us: int


@dataclass
class BackgroundMedia:
    kind: str
    path: Path
    width: int
    height: int
    duration_us: int | None = None


@dataclass
class Scene:
    index: int
    text: str
    lines: list[str]
    background: BackgroundMedia
    start_us: int = 0
    end_us: int = 0


def load_json(path: Path) -> Any:
    with path.open("r", encoding="utf-8") as f:
        return json.load(f)


def write_json(path: Path, data: Any) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, indent=2)
        f.write("\n")


def run(cmd: list[str], *, env: dict[str, str] | None = None, capture: bool = False) -> str:
    result = subprocess.run(
        cmd,
        check=True,
        text=True,
        stdout=subprocess.PIPE if capture else None,
        stderr=subprocess.PIPE if capture else None,
        env=env,
    )
    return result.stdout if capture else ""


def mdls_value(path: Path, attr: str) -> str:
    try:
        return run(["mdls", "-raw", "-name", attr, str(path)], capture=True).strip()
    except subprocess.CalledProcessError:
        return ""


def parse_mdls_number(value: str) -> float | None:
    if not value or value in {"(null)", "null"}:
        return None
    try:
        return float(value)
    except ValueError:
        return None


def media_dimensions(path: Path) -> tuple[int, int] | None:
    width = parse_mdls_number(mdls_value(path, "kMDItemPixelWidth"))
    height = parse_mdls_number(mdls_value(path, "kMDItemPixelHeight"))
    if width and height:
        return int(width), int(height)
    return None


def video_duration_us(path: Path) -> int | None:
    seconds = parse_mdls_number(mdls_value(path, "kMDItemDurationSeconds"))
    if seconds:
        return max(1, round(seconds * 1_000_000))
    return None


def resolve_asset_path(value: str, base_dir: Path) -> Path:
    expanded = os.path.expanduser(value)
    path = Path(expanded)
    if not path.is_absolute():
        path = base_dir / path
    return path.resolve()


def split_script(text: str) -> list[str]:
    lines: list[str] = []
    for raw_line in text.splitlines():
        line = raw_line.strip()
        if not line:
            continue
        parts = re.split(r"(?<=[。！？!?])\s*", line)
        lines.extend(part.strip() for part in parts if part.strip())
    return lines


def parse_afinfo_duration_us(output: str) -> int:
    match = re.search(r"estimated duration:\s*([0-9.]+)\s*sec", output)
    if not match:
        match = re.search(r"duration:\s*([0-9.]+)", output)
    if not match:
        raise RuntimeError("Cannot parse audio duration from afinfo output")
    seconds = float(match.group(1))
    return max(1, round(seconds * 1_000_000))


def synthesize_line(text: str, index: int, out_dir: Path, voice: dict[str, Any]) -> LineAudio:
    voice_name = str(voice.get("name", "Ting-Ting"))
    rate = str(voice.get("rate", 180))
    aiff_path = out_dir / f"voice_{index:03d}.aiff"
    m4a_path = out_dir / f"voice_{index:03d}.m4a"

    run(["say", "-v", voice_name, "-r", rate, "-o", str(aiff_path), text])
    run(["afconvert", "-f", "m4af", "-d", "aac", str(aiff_path), str(m4a_path)])
    info = run(["afinfo", str(m4a_path)], capture=True)
    duration_us = parse_afinfo_duration_us(info)
    aiff_path.unlink(missing_ok=True)
    return LineAudio(text=text, m4a_path=m4a_path, duration_us=duration_us, start_us=0, end_us=0)


def cutcli_env(config: dict[str, Any]) -> dict[str, str]:
    env = os.environ.copy()
    drafts_dir = str(config.get("drafts_dir", "")).strip()
    if drafts_dir:
        env["CUT_DRAFTS_DIR"] = os.path.expanduser(drafts_dir)
    return env


def create_draft(config: dict[str, Any], name: str) -> dict[str, Any]:
    canvas = config.get("canvas", {})
    output = run(
        [
            str(config.get("cutcli", "cutcli")),
            "--pretty",
            "draft",
            "create",
            "--name",
            name,
            "--width",
            str(canvas.get("width", 1080)),
            "--height",
            str(canvas.get("height", 1920)),
        ],
        env=cutcli_env(config),
        capture=True,
    )
    return json.loads(output)


def add_image_backgrounds(
    config: dict[str, Any],
    draft_id: str,
    backgrounds: list[tuple[BackgroundMedia, int, int]],
    work_dir: Path,
) -> None:
    if not backgrounds:
        return

    image_infos = [
        {
            "imageUrl": str(background.path),
            "width": background.width,
            "height": background.height,
            "start": start_us,
            "end": end_us,
        }
        for background, start_us, end_us in backgrounds
    ]
    image_json = work_dir / "images.json"
    write_json(image_json, image_infos)
    run(
        [str(config.get("cutcli", "cutcli")), "images", "add", draft_id, "--image-infos", f"@{image_json}"],
        env=cutcli_env(config),
        capture=True,
    )


def add_video_backgrounds(
    config: dict[str, Any],
    draft_id: str,
    backgrounds: list[tuple[BackgroundMedia, int, int]],
    work_dir: Path,
) -> None:
    if not backgrounds:
        return

    video_infos: list[dict[str, Any]] = []
    for background, start_us, end_us in backgrounds:
        if not background.duration_us:
            raise SystemExit("无法读取背景视频时长。请确认视频是 mp4/mov，并能被 macOS 预览。")

        cursor = start_us
        while cursor < end_us:
            segment_end = min(cursor + background.duration_us, end_us)
            video_infos.append(
                {
                    "videoUrl": str(background.path),
                    "width": background.width,
                    "height": background.height,
                    "duration": background.duration_us,
                    "start": cursor,
                    "end": segment_end,
                    "volume": 0,
                }
            )
            cursor = segment_end

    video_json = work_dir / "videos.json"
    write_json(video_json, video_infos)
    run(
        [str(config.get("cutcli", "cutcli")), "videos", "add", draft_id, "--video-infos", f"@{video_json}"],
        env=cutcli_env(config),
        capture=True,
    )


def add_audio(config: dict[str, Any], draft_id: str, items: list[LineAudio], work_dir: Path) -> None:
    audio_infos = [
        {
            "audioUrl": str(item.m4a_path),
            "duration": item.duration_us,
            "start": item.start_us,
            "end": item.end_us,
            "volume": 1,
        }
        for item in items
    ]
    audio_json = work_dir / "audios.json"
    write_json(audio_json, audio_infos)
    run(
        [str(config.get("cutcli", "cutcli")), "audios", "add", draft_id, "--audio-infos", f"@{audio_json}"],
        env=cutcli_env(config),
        capture=True,
    )


def add_captions(config: dict[str, Any], draft_id: str, items: list[LineAudio], work_dir: Path) -> None:
    captions = [{"text": item.text, "start": item.start_us, "end": item.end_us} for item in items]
    caption_json = work_dir / "captions.json"
    write_json(caption_json, captions)

    caption_config = config.get("caption", {})
    cmd = [
        str(config.get("cutcli", "cutcli")),
        "captions",
        "add",
        draft_id,
        "--captions",
        f"@{caption_json}",
        "--font-size",
        str(caption_config.get("font_size", 8)),
        "--text-color",
        str(caption_config.get("text_color", "#FFFFFF")),
        "--border-color",
        str(caption_config.get("border_color", "#000000")),
        "--border-width",
        str(caption_config.get("border_width", 2)),
        "--transform-y",
        str(caption_config.get("transform_y", -0.72)),
        "--bold",
    ]
    run(cmd, env=cutcli_env(config), capture=True)


def resolve_background(scene_data: dict[str, Any], index: int, config: dict[str, Any], base_dir: Path) -> BackgroundMedia:
    canvas = config.get("canvas", {})
    canvas_width = int(canvas.get("width", 1080))
    canvas_height = int(canvas.get("height", 1920))
    image_value = str(scene_data.get("background_image", scene_data.get("image", ""))).strip()
    video_value = str(scene_data.get("background_video", scene_data.get("video", ""))).strip()

    if image_value and video_value:
        raise SystemExit(f"第 {index} 个场景背景图片和背景视频只能选一个。")

    if image_value:
        path = resolve_asset_path(image_value, base_dir)
        if not path.exists():
            raise SystemExit(f"第 {index} 个场景背景图不存在: {path}")
        if path.suffix.lower() == ".svg":
            raise SystemExit("剪映不稳定支持 SVG 背景，请改用 PNG/JPG/JPEG。")
        dimensions = media_dimensions(path)
        width, height = dimensions if dimensions else (canvas_width, canvas_height)
        return BackgroundMedia("image", path, width, height)

    if video_value:
        path = resolve_asset_path(video_value, base_dir)
        if not path.exists():
            raise SystemExit(f"第 {index} 个场景背景视频不存在: {path}")
        dimensions = media_dimensions(path)
        duration_us = video_duration_us(path)
        if not dimensions or not duration_us:
            raise SystemExit("无法读取背景视频宽高或时长。请使用 mp4/mov，或先用剪映/QuickTime 转码。")
        return BackgroundMedia("video", path, dimensions[0], dimensions[1], duration_us)

    raise SystemExit(f"第 {index} 个场景缺少 background_image 或 background_video。")


def scene_text(scene_data: dict[str, Any], index: int) -> str:
    value = scene_data.get("text", scene_data.get("caption", ""))
    if isinstance(value, list):
        value = "\n".join(str(item) for item in value)
    text = str(value).strip()
    if not text:
        raise SystemExit(f"第 {index} 个场景缺少 text。")
    return text


def load_scenes(path: Path, config: dict[str, Any]) -> list[Scene]:
    data = load_json(path)
    raw_scenes = data if isinstance(data, list) else data.get("scenes") if isinstance(data, dict) else None
    if not isinstance(raw_scenes, list) or not raw_scenes:
        raise SystemExit("scenes 文件需要是数组，或包含 scenes 数组。")

    scenes: list[Scene] = []
    for index, raw in enumerate(raw_scenes, start=1):
        if not isinstance(raw, dict):
            raise SystemExit(f"第 {index} 个场景必须是 JSON 对象。")

        text = scene_text(raw, index)
        lines = split_script(text)
        if not lines:
            raise SystemExit(f"第 {index} 个场景文本为空。")

        scenes.append(
            Scene(
                index=index,
                text=text,
                lines=lines,
                background=resolve_background(raw, index, config, path.parent),
            )
        )

    return scenes


def safe_project_name(name: str) -> str:
    cleaned = re.sub(r"[^0-9A-Za-z_\u4e00-\u9fff-]+", "_", name).strip("_")
    return cleaned[:40] or "cutcli"


def run_pipeline(args: argparse.Namespace) -> int:
    config = load_json(CONFIG_PATH)
    scenes = load_scenes(args.scenes, config)

    stamp = datetime.now().strftime("%Y%m%d_%H%M%S")
    project_name = f"{safe_project_name(args.name)}_{stamp}"
    work_dir = ROOT / "outputs" / project_name
    voices_dir = work_dir / "voices"
    voices_dir.mkdir(parents=True, exist_ok=True)

    script_text = "\n\n".join(scene.text for scene in scenes)
    (work_dir / "script.txt").write_text(script_text.strip() + "\n", encoding="utf-8")

    voice = config.get("voice", {})
    gap_us = int(voice.get("gap_us", 250000))
    items: list[LineAudio] = []
    cursor = 0
    line_index = 1

    for scene in scenes:
        scene_items: list[LineAudio] = []
        scene.start_us = cursor
        scene_dir = voices_dir / f"scene_{scene.index:02d}"
        scene_dir.mkdir(parents=True, exist_ok=True)

        for text in scene.lines:
            item = synthesize_line(text, line_index, scene_dir, voice)
            item.start_us = cursor
            item.end_us = cursor + item.duration_us
            cursor = item.end_us + gap_us
            scene_items.append(item)
            items.append(item)
            line_index += 1

        scene.end_us = scene_items[-1].end_us

    draft = create_draft(config, project_name)
    draft_id = draft["draftId"]

    add_image_backgrounds(
        config,
        draft_id,
        [(scene.background, scene.start_us, scene.end_us) for scene in scenes if scene.background.kind == "image"],
        work_dir,
    )
    add_video_backgrounds(
        config,
        draft_id,
        [(scene.background, scene.start_us, scene.end_us) for scene in scenes if scene.background.kind == "video"],
        work_dir,
    )
    add_audio(config, draft_id, items, work_dir)
    add_captions(config, draft_id, items, work_dir)

    manifest = {
        "draft": draft,
        "scenes": [
            {
                "index": scene.index,
                "text": scene.text,
                "start_us": scene.start_us,
                "end_us": scene.end_us,
                "background": {
                    "kind": scene.background.kind,
                    "path": str(scene.background.path),
                    "width": scene.background.width,
                    "height": scene.background.height,
                    "duration_us": scene.background.duration_us,
                },
            }
            for scene in scenes
        ],
        "duration_us": items[-1].end_us,
        "lines": [
            {
                "text": item.text,
                "audio": str(item.m4a_path),
                "duration_us": item.duration_us,
                "start_us": item.start_us,
                "end_us": item.end_us,
            }
            for item in items
        ],
        "work_dir": str(work_dir),
    }
    write_json(work_dir / "manifest.json", manifest)
    print(json.dumps(manifest, ensure_ascii=False, indent=2))
    return 0


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description="根据多场景 JSON 生成剪映草稿。")
    sub = parser.add_subparsers(dest="command", required=True)

    run_parser = sub.add_parser("run", help="生成剪映草稿")
    run_parser.add_argument("--scenes", type=Path, required=True, help="多场景 JSON 文件")
    run_parser.add_argument("--name", required=True, help="视频名，也是剪映草稿名前缀")
    return parser


def main() -> int:
    parser = build_parser()
    args = parser.parse_args()
    if args.command == "run":
        return run_pipeline(args)
    parser.error("unknown command")
    return 2


if __name__ == "__main__":
    sys.exit(main())
