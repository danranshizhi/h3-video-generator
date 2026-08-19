# H3 Video Generator Skill

A composite skill that auto-routes between T2VA / I2VA / Ref2VA based on user-provided image count, generates H3-compliant prompts, submits to ComfyUI, polls for completion, and downloads the final video.

## Quick Start

### Install

```powershell
# Windows (local)
.\install.ps1

# Windows (remote, after publishing to GitHub)
iex (iwr -UseBasicParsing https://raw.githubusercontent.com/danranshizhi/h3-video-generator/main/install.ps1)
```

```bash
# Linux/macOS (local)
./install.sh

# Linux/macOS (remote)
curl -fsSL https://raw.githubusercontent.com/danranshizhi/h3-video-generator/main/install.sh | bash
```

Default install path: `~/.trae-cn/skills/h3-video-generator/`

### Usage

After install, restart your Trae/agent IDE. Then in chat, provide:

```
提示词：宝宝防晒霜宣传
ComfyUI地址：http://183.222.230.12:58086?mgat=xxx
时长：5s
```

For image-based modes:

```
提示词：透明游戏鼠标产品展示
图片：D:\images\mouse.png
ComfyUI地址：http://...?mgat=xxx
时长：10s
```

```
提示词：穿红披风的小男孩面对黑色机甲怪兽
图片1：D:\images\hero.png  (主角参考)
图片2：D:\images\villain.png  (反派参考)
ComfyUI地址：http://...?mgat=xxx
时长：10s
```

## Mode Routing

| Input images | Mode | Workflow |
|--------------|------|----------|
| 0 | T2VA (text → video) | [workflows/t2va.json](workflows/t2va.json) |
| 1 | I2VA (first-frame image → video) | [workflows/i2va.json](workflows/i2va.json) |
| 2+ | Ref2VA (multi-reference → video) | [workflows/ref2va.json](workflows/ref2va.json) |

## File Structure

```
h3-video-generator/
├── SKILL.md                # Main skill doc (frontmatter + routing + execution flow)
├── README.md               # This file
├── install.ps1             # Windows installer
├── install.sh              # Linux/macOS installer
├── workflows/              # ComfyUI workflow JSON templates
│   ├── t2va.json           # MiniMaxH3ImageToVideo without first_frame (pure T2VA)
│   ├── i2va.json           # MiniMaxH3ImageToVideo with first_frame (I2VA)
│   └── ref2va.json          # MiniMaxH3ReferenceToVideo with multi ref_images (Ref2VA)
└── references/             # H3 prompt-writing spec
    ├── base-en.txt         # Base spec for T2VA/I2VA
    └── ref-en.txt          # Full-reference spec for Ref2VA
```

## Workflow Field Reference

### t2va.json (T2VA)
- Node `105:104` (`MiniMaxH3ImageToVideo`): edit `prompt`
- Node `105:111` (`PrimitiveFloat`): set `value` = duration in seconds
- Model: `minimax_h3_fl2va_pruned_int8_convrot.safetensors`

### i2va.json (I2VA)
- Node `105:104` (`MiniMaxH3ImageToVideo`): edit `prompt`; `first_frame` is wired to node `114`
- Node `114` (`LoadImage`): set `image` = uploaded filename
- Node `105:111` (`PrimitiveFloat`): set `value` = duration
- Model: same as T2VA

### ref2va.json (Ref2VA)
- Node `138` (`PrimitiveStringMultiline`): edit `value` = prompt text
- Node `136` (`MiniMaxH3ReferenceToVideo`): references node `138` for prompt
- Node `137` (`LoadImage`): `ref_image_0` (primary reference)
- Node `139` (`LoadImage`): `ref_image_1` (secondary reference)
- Add more `LoadImage` nodes for additional refs
- Node `132` (`PrimitiveFloat`): set `value` = duration
- Model: `minimax_h3_ref2va_pruned_int8_convrot.safetensors` (DIFFERENT from T2VA/I2VA!)

## Cloud Platform Authentication (mgat)

The `mgat` token is a short-lived JWT (typically 3-10 minutes). All API calls within a single generation MUST complete in this window:

1. `POST /api/prompt?mgat=xxx` — submit workflow
2. `GET /api/history/{prompt_id}?mgat=xxx` — poll until `status.completed == true`
3. `GET /api/view?filename=xxx&subfolder=xxx&type=output&mgat=xxx` — download video

If 401 occurs mid-flow, ask user for a fresh mgat from the browser URL.

## H3 Prompt Spec Highlights

The skill rewrites user prompts into H3-compliant form before submitting. Key elements:

- Overall style opening (e.g. "Realistic live-action cinematic look, ...")
- Shot-by-shot storyboard with `[Xs-Ys] Shot N:` time markers (must fit in duration)
- Camera movement per shot: type + amplitude + speed (e.g. "slow push-in with small amplitude at slow speed")
- Audio/soundscape paragraph (environmental + physical sounds)
- Music paragraph (instruments + tempo + dynamic changes)
- For I2VA/Ref2VA: reference images with `<Picture 1>` markers in the prompt

See [references/base-en.txt](references/base-en.txt) and [references/ref-en.txt](references/ref-en.txt) for the full spec.

## Requirements

- **ComfyUI cloud platform** with MiniMax H3 model deployed (UNet + VAE + CLIP)
- **mgat token** obtained from the cloud platform's browser URL
- **Trae/agent IDE** that supports skills (e.g. Trae CN, Doubao agent)
- For image upload: the cloud platform's `/api/upload/image` endpoint must be accessible

## Troubleshooting

| Symptom | Cause | Fix |
|---------|-------|-----|
| 401 on submit | mgat expired | Refresh browser, copy new mgat |
| 401 on poll | mgat expired mid-generation | Get fresh mgat, re-poll same prompt_id |
| Empty outputs | Generation failed | Check `/api/history/{id}` for status messages |
| Stuck > 10 min | Queue backlog or crash | Retry, or contact platform admin |
| Wrong mode chosen | Ambiguous image labels | Tell AI explicitly: "首帧" / "参考图" |

## License

MIT — see repository for details.
