---
name: "h3-video-generator"
description: "Generate H3 videos via ComfyUI with auto mode routing. Invoke when user provides prompt + optional images + ComfyUI address and wants T2VA/I2VA/Ref2VA video generation. 0 images → T2VA, 1 image → I2VA, >1 images → Ref2VA."
---

# H3 Video Generator Skill

This skill generates videos using MiniMax H3 via ComfyUI cloud platform. It auto-routes between three modes based on the number of input images, generates H3-compliant prompts, submits to ComfyUI, polls for completion, and downloads the final video to local disk.

## When to Invoke

Invoke this skill when the user provides:

- **Required**: A prompt describing the desired video content (in any language, will be rewritten to H3 spec)
- **Required**: A ComfyUI cloud address with `mgat` token (e.g. `http://183.222.230.12:58086?mgat=xxx`)
- **Optional**: One or more images via chat interaction:
  - **@图片引用 (Recommended)**: User uploads images in chat and references them with `@图片1`, `@图片2`, etc. in the prompt.
  - Cloud-uploaded image (user attaches image in chat; platform provides temporary CDN URL)
  - Remote URL (e.g. `https://example.com/photo.png`)
  - Local file path (e.g. `C:\Users\<username>\Desktop\photo.png`) - only if explicitly provided
- **Optional**: Duration in seconds (default: 8s, range 5-10s)
- **Optional**: Resolution (e.g. "720p", "1080p", "480p", "1:1", "9:16 vertical")

Do NOT invoke for: pure text generation without ComfyUI, image editing, or non-H3 video tasks.

## Mode Routing Decision Tree

```
User input →
├── 0 images + prompt           → T2VA  → workflows/t2va.json
├── 1 image + prompt            → I2VA  → workflows/i2va.json
└── 2+ images + prompt          → Ref2VA → workflows/ref2va.json
```

**Ambiguity handling**:
- If the user labels a single image as "主角参考" / "人物参考" / "character reference" → use Ref2VA instead (load it into `ref_image_0` only)
- If the user labels a single image as "首帧" / "开场画面" / "first frame" → I2VA (default)
- For @图片 references, support inline labels: `@图片1(主角参考)` or `@图片2(反派参考)` to indicate role
- If unsure, ask the user to clarify, defaulting to I2VA

## Security Notice

### ⚠️ Security Boundaries

This skill handles sensitive operations (local file access, image upload, authenticated API calls). AI agents MUST respect these boundaries:

1. **No directory scanning**: Never auto-scan `%TEMP%`, `%LOCALAPPDATA%`, desktop, downloads, or other system directories for images. Only process files the user **explicitly specifies** by path or attaches in chat.
2. **HTTPS recommended**: When the user provides an `http://` ComfyUI URL, warn: "HTTP connection detected. Your mgat token and session cookie could be intercepted. Consider using HTTPS if available."
3. **Host awareness**: Report the target host before submitting: "Submitting to ComfyUI at {host} — confirm this is your intended server."
4. **No credential persistence**: Never log, store, or echo `mgat` tokens or session cookies.

---

## Mandatory Image Detection Protocol (MUST DO BEFORE EVERYTHING ELSE)

> **This step is NON-NEGOTIABLE. You CANNOT skip this step even if the user did NOT explicitly mention images.**
> Before mode routing, workflow modification, or any ComfyUI operations, you MUST perform this image detection check.

### Step 0.1: Inspect User Message for Images

**Check for ALL of the following image indicators:**
1. **@图片 references**: Does the prompt contain `@图片1`, `@图片2`, etc.? (This is the primary method)
2. **Visual attachments**: Does the user's message contain any image (thumbnail, attachment, inline image)?
3. **Explicit mentions**: Did the user say "这张图" / "参考图" / "上传的图片" / "this image" / "reference image"?
4. **URLs**: Does the message contain any image URL?
5. **File paths**: Does the message contain an image file path (`.png`, `.jpg`, `.jpeg`, `.webp`)? (Less common)

### Step 0.2: Retrieve Image from @图片 References or User-Provided Sources

If `@图片N` references are found, map them to the images the user uploaded in the current conversation.

**For @图片引用 (Primary Method):**
```
1. Count the number of @图片 references (e.g., @图片1, @图片2 = 2 images)
2. Retrieve the corresponding images from the conversation context (the images the user just uploaded)
3. The images should be accessible via the platform's temporary file path or CDN URL
4. Map @图片1 to the first uploaded image, @图片2 to the second, etc.
5. If the user uploaded more images than @图片 references, use the @图片 references to determine which ones to use (default: use all)
```

If no `@图片N` references, fall back to other methods:

**For local IDE (Trae) — STRICT MODE:**
```
1. If user provided an explicit file path → verify file exists and read it
2. If user uploaded an image in chat → retrieve via platform-provided method
   - Check for temporary file path provided by the IDE
   - Check for Trae cache directories for recent saves (LIMITED to the last session)
3. NEVER auto-scan %TEMP%, %LOCALAPPDATA%, desktop, downloads, or other system directories
4. If image cannot be retrieved → go to Step 0.3 (ASK USER)
```

**For cloud platforms (豆包/Doubao/Web):**
```
1. Extract CDN URL from the message (may be auto-provided by platform)
2. If URL found → download and use
3. If NO URL → go to Step 0.3 (ASK USER)
```

### Step 0.3: Ask User When Image Cannot Be Retrieved

> **DO NOT silently fall back to T2VA when images are detected but not accessible.**

When you detect an image but cannot retrieve its file path:
1. Explicitly state: "I detected your @图片 references or uploaded images, but I cannot access their file paths."
2. Ask the user to provide:
   - Re-upload the images in chat, OR
   - The local file path (e.g., `C:\Users\<username>\Desktop\image.png`), OR
   - A public URL to the image
3. **Wait for user response before proceeding** - DO NOT default to T2VA

### Step 0.4: Confirm Image Count

Only after successfully completing Steps 0.1-0.3:
- Count the number of accessible images
- Report to user: "Detected N image(s)"
- Proceed to Mode Routing Decision Tree

### Anti-Patterns (FORBIDDEN)

- ❌ "No images detected" when the user clearly uploaded an image or used @图片 references
- ❌ Silently falling back to T2VA without asking
- ❌ Skipping image check because "the user didn't mention images"
- ❌ Ignoring @图片 references as valid image indicators
- ❌ Counting only explicitly provided file paths as images

## Image Source Handling

Images may come from different sources. Handle each type appropriately before uploading to ComfyUI.

### Type 0: @图片引用 (Primary - Recommended)

The user uploads images and references them with `@图片1`, `@图片2`, etc. in the prompt.
This is the most natural interaction pattern. The images are already in the conversation context.

**Detection**: Look for `@图片` followed by a number in the user's message.

```powershell
# The platform provides temporary paths or URLs for uploaded images
# Map @图片1 to the first uploaded image, @图片2 to the second, etc.
# These are usually in a temp directory or accessible via CDN
$imgBytes = [System.IO.File]::ReadAllBytes($platformProvidedPath)
$fileName = [System.IO.Path]::GetFileName($platformProvidedPath)
```

### Type 1: Local File Path (Local IDE / Trae)

The user provides an absolute local path like `C:\Users\<username>\Desktop\image.png`.

```powershell
# Verify file exists and read bytes
$imgBytes = [System.IO.File]::ReadAllBytes($localPath)
$fileName = [System.IO.Path]::GetFileName($localPath)
```

### Type 2: Cloud-Uploaded Image (豆包 / Doubao / Web Platform)

When the user uploads an image directly in a cloud platform chat, the platform provides a temporary CDN URL. Detect this by checking if the user's message contains an image attachment or a CDN URL.

**Detection**: Look for image URLs in common CDN patterns:
- `https://cdn.doubao.com/...`
- `https://*.doubao.com/...`
- `https://*.byte*cdn.com/...`
- Or any direct image URL (ending in `.png`, `.jpg`, `.jpeg`, `.webp`, `.bmp`)

```powershell
# Download from cloud URL to temp location
$tempDir = [System.IO.Path]::GetTempPath()
$tempFile = Join-Path $tempDir "h3_upload_$(Get-Random).png"
Invoke-WebRequest -Uri $cloudImageUrl -OutFile $tempFile
$imgBytes = [System.IO.File]::ReadAllBytes($tempFile)
$fileName = [System.IO.Path]::GetFileName($tempFile)
# After upload to ComfyUI, clean up temp file
Remove-Item $tempFile
```

### Type 3: Remote URL

The user provides a direct URL to an image (e.g., `https://example.com/photo.jpg`).

```powershell
# Download URL to temp
$tempDir = [System.IO.Path]::GetTempPath()
$tempFile = Join-Path $tempDir "h3_upload_$(Get-Random).png"
Invoke-WebRequest -Uri $url -OutFile $tempFile
$imgBytes = [System.IO.File]::ReadAllBytes($tempFile)
$fileName = [System.IO.Path]::GetFileName($tempFile)
Remove-Item $tempFile
```

### Upload to ComfyUI (Common for All Types)

```powershell
$boundary = [System.Guid]::NewGuid().ToString()
$headerText = "--$boundary`r`nContent-Disposition: form-data; name=`"image`"; filename=`"$fileName`"`r`nContent-Type: image/png`r`n`r`n"
$headerBytes = [System.Text.Encoding]::UTF8.GetBytes($headerText)
$footerBytes = [System.Text.Encoding]::UTF8.GetBytes("`r`n--$boundary--`r`n")
$ms = New-Object System.IO.MemoryStream
$ms.Write($headerBytes, 0, $headerBytes.Length)
$ms.Write($imgBytes, 0, $imgBytes.Length)
$ms.Write($footerBytes, 0, $footerBytes.Length)

$uploadResp = Invoke-RestMethod -Uri "$baseUrl/api/upload/image" -Method Post -WebSession $session -ContentType "multipart/form-data; boundary=$boundary" -Body $ms.ToArray()
$comfyFileName = $uploadResp.name  # Use this in the workflow
```

### Fallback: When Image Cannot Be Retrieved

**Scenario A - @图片引用 detected but images not accessible**:
1. Tell the user: "I detected your @图片 references, but I cannot access the uploaded images."
2. Ask user to:
   - Re-upload the images in chat, OR
   - Provide the file's local path (e.g., `C:\Users\<username>\Desktop\image.png`), OR
   - Provide a public URL to the image
3. **NEVER silently fall back to T2VA** - always ask the user first

**Scenario B - Image detected in chat but path not accessible (Local IDE)**:
1. Tell the user: "I can see you uploaded an image, but I cannot access its file path directly."
2. Ask user to provide the file's local path (e.g., `C:\Users\<username>\Desktop\image.png`)
3. Suggest saving the image to the project directory or a known location
4. **NEVER silently fall back to T2VA** - always ask the user first

**Scenario C - Local file path not found**: The user provides a path but file doesn't exist.
1. Tell the user the file was not found at the given path
2. Ask them to verify the path or provide a different image location
3. Suggest: "You can also drag the image into the chat and use @图片1 reference"

**Scenario D - Cloud Platform (豆包/Doubao)**: The uploaded image CDN URL is not accessible.
1. Inform the user the uploaded image couldn't be retrieved
2. Ask them to try uploading again or provide a direct URL
3. As last resort, fall back to T2VA mode (no image) and let user know

**Scenario E - Remote URL**: The provided URL returns 404 or times out.
1. Report the URL was inaccessible
2. Ask user to verify the URL or provide an alternative

**Scenario F - Multiple images**: One image fails but others succeed.
1. Skip the failed image and continue with successful ones
2. Adjust mode routing (e.g., if 2 images but 1 fails, downgrade from Ref2VA to I2VA)
3. Inform the user which image(s) failed

## Execution Flow

### Step 1: Generate H3-Compliant Prompt

Read the appropriate reference file based on mode:

- T2VA / I2VA → read [references/base-en.txt](references/base-en.txt)
- Ref2VA → read [references/ref-en.txt](references/ref-en.txt)

Rewrite the user's raw prompt into H3-compliant form. For ComfyUI's single-string `prompt` field, flatten the three H3 fields (`integrated_multimodal_description`, `overall_soundscape`, `non_diegetic_music`) into one continuous string with `\n\n` separators. Keep these elements:

- Overall style opening line (e.g. "Realistic live-action cinematic look, ...")
- Shot-by-shot storyboard with `[Xs-Ys] Shot N:` time markers
- Camera movement per shot (type + amplitude + speed, e.g. "slow push-in with small amplitude at slow speed")
- Audio/soundscape paragraph (environmental + physical sounds)
- Music paragraph (instruments + tempo + dynamic changes)
- For I2VA/Ref2VA: include image references like `<Picture 1>` in the prompt
  - **Mapping rule**: `@图片1` → `<Picture 1>`, `@图片2` → `<Picture 2>`, etc.
  - Example: If user says "小男孩用@图片1 小女孩用@图片2", rewrite to "The boy <Picture 1> and the girl <Picture 2>..."

### Step 2: Establish Session (Cookie Authentication)

**CRITICAL**: Do this BEFORE any API calls (including image upload). The cloud platform uses **cookie-based session authentication**, NOT URL parameter auth. The `mgat` token in the URL is used only ONCE to establish a session cookie.

#### 2a. Pre-Flight Security Check

Before establishing a session, perform these checks:

```
1. PROTOCOL CHECK: Does base_url use HTTPS?
   - If http:// → WARN user: "HTTP connection detected. Your mgat token and session cookie could be intercepted. Consider using HTTPS if available."
   - If https:// → OK, proceed
2. HOST REPORT: Inform user of target host:
   - "Target ComfyUI host: {hostname}:{port} — confirm this is your intended server."
3. CREDENTIAL SANITIZATION: Never include full mgat token in logs or echo output
```

#### 2b. Establish Session

```powershell
Invoke-WebRequest -Uri "{base_url}/?mgat={mgat}" -SessionVariable session
# Now $session contains the authentication cookie
```

After this, ALL subsequent API calls must use `-WebSession $session` (PowerShell) or equivalent cookie jar. Do NOT append `?mgat=xxx` to API URLs — it will cause "授权已失效" errors.

**Session lifetime**: The cookie session is valid for approximately 10 minutes. All steps (upload + submit + poll + download) should complete within this window.

### Step 3: Upload Images and Modify Workflow

This step handles both image upload (if needed) and workflow modification. **Session from Step 2 must be used for all API calls here.**

#### 3a. Upload Images (I2VA / Ref2VA only)

Process images based on their source (see [Image Source Handling](#image-source-handling) section), then upload to ComfyUI:

```powershell
# After reading/downloading the image bytes into $imgBytes and $fileName
$boundary = [System.Guid]::NewGuid().ToString()
$headerText = "--$boundary`r`nContent-Disposition: form-data; name=`"image`"; filename=`"$fileName`"`r`nContent-Type: image/png`r`n`r`n"
$headerBytes = [System.Text.Encoding]::UTF8.GetBytes($headerText)
$footerBytes = [System.Text.Encoding]::UTF8.GetBytes("`r`n--$boundary--`r`n")
$ms = New-Object System.IO.MemoryStream
$ms.Write($headerBytes, 0, $headerBytes.Length)
$ms.Write($imgBytes, 0, $imgBytes.Length)
$ms.Write($footerBytes, 0, $footerBytes.Length)

$uploadResp = Invoke-RestMethod -Uri "{base_url}/api/upload/image" -Method Post -WebSession $session -ContentType "multipart/form-data; boundary=$boundary" -Body $ms.ToArray()
$comfyFileName = $uploadResp.name  # Use this in the workflow
```

For cloud-uploaded images or remote URLs, download to a temp file first, then upload. Clean up temp files after successful upload.

#### 3b. Modify Workflow Template

Read the matching workflow JSON from `workflows/`:
- T2VA → [workflows/t2va.json](workflows/t2va.json)
- I2VA → [workflows/i2va.json](workflows/i2va.json)
- Ref2VA → [workflows/ref2va.json](workflows/ref2va.json)

Modify these fields:
- **prompt field**: replace with H3-compliant prompt
  - t2va.json / i2va.json: edit `prompt` in node `105:104`
  - ref2va.json: edit `value` in node `138` (PrimitiveStringMultiline)
- **duration field**: change `value` in node `105:111` (t2va/i2va) or `132` (ref2va)
- **resolution field**: change `megapixels` in node `115` (ResolutionSelector)
- **image fields** (I2VA/Ref2VA only):
  - I2VA: set `image` in node `114` to the uploaded filename from Step 3a
  - Ref2VA: set `image` in nodes `137`, `139`, etc. for `ref_image_0`, `ref_image_1`, ...

### Step 4: Submit to ComfyUI

```powershell
$body = @{ prompt = $workflow; client_id = "h3-skill" } | ConvertTo-Json -Depth 10
$resp = Invoke-RestMethod -Uri "{base_url}/api/prompt" -Method Post -WebSession $session -ContentType "application/json; charset=utf-8" -Body $body
$promptId = $resp.prompt_id
```

### Step 5: Poll for Completion

```powershell
$history = Invoke-RestMethod -Uri "{base_url}/api/history/{prompt_id}" -WebSession $session
# Task complete when: $history.{prompt_id}.status.completed == $true
```

Poll every 1-5 seconds. Typical generation time: 2-5 minutes.

### Step 6: Download Video

Extract output info from the history response's `outputs["92"].images[0]`:

```powershell
$filename = $outputs."92".images[0].filename   # e.g. "MiniMax_H3_00027_.mp4"
$subfolder = $outputs."92".images[0].subfolder   # e.g. "video"
$dlUrl = "{base_url}/api/view?filename=$filename&subfolder=$subfolder&type=output"
Invoke-WebRequest -Uri $dlUrl -WebSession $session -OutFile $outputPath
```

**Output path**: Save to the current working directory as `output_{topic}_{duration}s_{resolution}.mp4`. Use `Get-Location` or the user's specified output directory. Do NOT hard-code absolute paths like `d:\project\...`.

### Step 7: Report to User

Tell the user:
- Mode used (T2VA / I2VA / Ref2VA)
- prompt_id
- Local file path
- File size
- Generation time

## Workflow Field Reference

### t2va.json (T2VA - Text to Video)
- Node `105:104`: `MiniMaxH3ImageToVideo` — edit `prompt`, keep `width`/`height`/`length`/`clip`/`vae`
- Node `105:111`: `PrimitiveFloat` — set `value` to duration in seconds (5-10)
- Model: `minimax_h3_fl2va_pruned_int8_convrot.safetensors`
- No image inputs

### i2va.json (I2VA - Image to Video)
- Node `105:104`: `MiniMaxH3ImageToVideo` — edit `prompt`, note `first_frame` is wired to node `114`
- Node `114`: `LoadImage` — set `image` to the uploaded first-frame filename
- Node `105:111`: `PrimitiveFloat` — set `value` to duration
- Model: `minimax_h3_fl2va_pruned_int8_convrot.safetensors` (same as T2VA, image conditioned via `first_frame`)

### ref2va.json (Ref2VA - Reference to Video)
- Node `138`: `PrimitiveStringMultiline` — edit `value` to set the prompt (NOT `105:104` directly)
- Node `136`: `MiniMaxH3ReferenceToVideo` — references node `138` for prompt
- Node `137`: `LoadImage` — `ref_image_0` (primary reference, e.g. character)
- Node `139`: `LoadImage` — `ref_image_1` (secondary reference, e.g. scene)
- Add more `LoadImage` nodes for `ref_image_2`, `ref_image_3` if user provides more than 2 images, and wire them into node `136`'s `ref_images.ref_image_N`
- Node `132`: `PrimitiveFloat` — set `value` to duration
- Model: `minimax_h3_ref2va_pruned_int8_convrot.safetensors` (different from T2VA/I2VA!)

## Resolution Mapping Rules

When the user specifies a resolution, map it to the correct `megapixels` value for node `115` (ResolutionSelector).

### Common Resolution Mappings (16:9 Aspect Ratio)

| megapixels | Output Resolution (multiple=32) | User-friendly label |
|-----------|--------------------------------|---------------------|
| 0.2       | 608 x 352                      | Low / 360p          |
| 0.3       | 736 x 416                      | ~420p               |
| 0.4       | 880 x 480                      | 480p (SD)           |
| 0.5       | 960 x 544                      | ~540p               |
| 0.6       | 1056 x 608                     | ~600p               |
| 0.7       | 1152 x 640                     | ~640p               |
| 0.8       | 1216 x 672                     | ~672p               |
| 0.9       | 1280 x 736                     | ~720p (HD)          |
| 1.0       | 1344 x 768                     | ~768p               |
| 1.2       | 1504 x 832                     | ~832p               |
| 1.5       | 1664 x 928                     | ~960p               |
| 1.8       | 1824 x 1024                    | 1024p+              |
| 2.0       | 1920 x 1088                    | Full HD (1080p)     |

### User Input Examples and Mapping

| User says | megapixels | Notes |
|-----------|------------|-------|
| "480p" / "480" | 0.4 | Standard definition |
| "720p" / "720" | 0.9 | HD |
| "1080p" / "1080" | 2.0 | Full HD |
| "低画质" / "low" | 0.2 | Minimum |
| "高质量" / "high" | 1.5 | High quality |
| "最高画质" / "max" | 2.0 | Maximum (may be slower) |
| Not specified | 0.4 | Default (480p) |

### Aspect Ratio Options

The `aspect_ratio` field in node `115` supports these presets:

| Value (exact) | Description | User-friendly label |
|---------------|-------------|---------------------|
| `"1:1 (Square)"` | 1:1 | "方形" / "square" |
| `"2:3 (Portrait Photo)"` | 2:3 竖屏 | "竖屏照片" / "portrait photo" |
| `"3:2 (Photo)"` | 3:2 横屏 | "横屏照片" / "photo" |
| `"3:4 (Portrait Standard)"` | 3:4 竖屏 | "竖屏标准" / "portrait standard" |
| `"4:3 (Standard)"` | 4:3 标准 | "标准" / "standard" |
| `"9:16 (Portrait Widescreen)"` | 9:16 竖屏宽屏 | "竖屏" / "vertical" / "portrait widescreen" |
| `"16:9 (Widescreen)"` | 16:9 宽屏 | "横屏" / "widescreen" (**默认: T2VA, Ref2VA**) |
| `"21:9 (Ultrawide)"` | 21:9 超宽屏 | "超宽屏" / "ultrawide" |

**Default values**:
- T2VA / Ref2VA → `"16:9 (Widescreen)"` (横屏)
- I2VA → `"1:1 (Square)"` (因首帧图通常为方形，且 `ImageScaleToTotalPixels` 节点会自动缩放)

### Conflict Resolution

- **I2VA mode**: If user specifies an aspect ratio, set it. If not, keep the workflow default (1:1). The `ImageScaleToTotalPixels` node (119) will auto-scale the first-frame image to match.
- **Ref2VA / T2VA mode**: If user specifies resolution, set both `megapixels` and `aspect_ratio`. Default is 0.4 megapixels / 16:9.

### ⚠️ Performance Warning

- **1080p (2.0 MP)**: May cause OOM (Out of Memory) errors on cloud platforms with limited VRAM. Use only if the platform has sufficient GPU memory.
- **720p (0.9 MP)**: Recommended maximum for most cloud platforms. Good balance of quality and speed.
- **540p-480p (0.5-0.4 MP)**: Safest option. Fastest generation, lowest VRAM usage.
- If a generation fails with OOM, retry with a lower resolution (reduce `megapixels` by 0.2).

### Megapixels Value Validation

The `megapixels` field accepts arbitrary float values within the node's valid range. The table above lists all valid presets and their output resolutions. If a specific value fails (e.g. `1.8`), try the nearest standard value (`2.0` or `1.5`).

## Cloud Platform Authentication Notes

Different cloud platforms have different mgat policies:

- **Cookie-based (verified)**: Platform `183.222.230.12:58086` uses cookie sessions. Visit `/?mgat=xxx` once to establish a session cookie, then use `-WebSession $session` for all API calls. Do NOT append `?mgat=xxx` to API URLs — it causes "授权已失效" errors.
- **URL-param platforms**: Some platforms may accept `?mgat=xxx` on every API call directly. Try this only if cookie-based approach fails.

**Default behavior (verified working)**:
1. `Invoke-WebRequest -Uri "{base}/?mgat={mgat}" -SessionVariable session` (establish cookie)
2. All subsequent calls: `Invoke-RestMethod -Uri "{base}/api/..." -WebSession $session`
3. Download: `Invoke-WebRequest -Uri "{base}/api/view?..." -WebSession $session -OutFile $path`

## Error Handling

| Error | Cause | Recovery |
|-------|-------|----------|
| "授权已失效" on API calls | Using `?mgat=xxx` in API URL instead of session cookie | Switch to session-based auth (Step 3) |
| Session expired | Cookie lifetime exceeded (~10 min) | Ask user for fresh mgat, re-establish session |
| 401 on submit | Session not established or expired | Re-visit `/?mgat=xxx` to get new session |
| Task stuck > 10 min | Queue backlog or worker crash | Check `/api/queue` with session, otherwise retry submit |
| Empty outputs | Generation failed silently | Check `/api/history/{id}` for error messages in status |
| Node errors on submit | Workflow JSON malformed | Re-read the template, verify Edit didn't break JSON structure |

## Example User Session

### Session 1: Basic T2VA (5s, 480p)

```
User: 提示词：宝宝防晒霜宣传；ComfyUI：http://...?mgat=xxx；时长：5s
AI: [Reads base-en.txt, generates H3 prompt]
    [Reads workflows/t2va.json (0 images = T2VA)]
    [Edits prompt field, sets duration to 5]
    [Establishes session: Invoke-WebRequest /?mgat=xxx -SessionVariable session]
    [POST /api/prompt with -WebSession $session → prompt_id: abc123]
    [Polls /api/history/abc123 with -WebSession $session every 5s]
    [Task completes after 230s]
    [GET /api/view?filename=MiniMax_H3_00025_.mp4 with -WebSession $session]
    [Writes to output_baby_sunscreen_5s_480p.mp4]
AI: 视频已生成：output_baby_sunscreen_5s_480p.mp4 (544 KB, 880x480)
```

### Session 2: T2VA with Resolution + Aspect Ratio (10s, 720p, 9:16)

```
User: 提示词：秋季夏令营介绍；输出：720p 9:16 10s；ComfyUI：http://...?mgat=xxx
AI: [Reads base-en.txt, generates H3 prompt]
    [Reads workflows/t2va.json (0 images = T2VA)]
    [Edits prompt field, sets duration to 10, megapixels to 0.9, aspect_ratio to "9:16 (Portrait Widescreen)"]
    [Establishes session, POST /api/prompt with -WebSession $session → prompt_id: def456]
    [Polls with -WebSession $session until completed]
    [Downloads video with -WebSession $session]
AI: 视频已生成：output_camp_10s_720p_9x16.mp4 (3.2 MB, 736x1280)
```

### Session 3: I2VA with @图片引用 (User Uploads in Chat, 1080p 1:1)

```
User: [Uploads mouse.png in chat] 提示词：透明游戏鼠标产品展示 @图片1；输出：1080p 1:1 10s
ComfyUI：http://...?mgat=xxx
AI: [Detects @图片1 reference, retrieves uploaded image from conversation context]
    [Establishes session]
    [Uploads mouse.png to ComfyUI via -WebSession $session]
    [Reads workflows/i2va.json (1 image = I2VA)]
    [Edits prompt, sets first_frame to mouse.png, megapixels to 2.0, aspect_ratio to "1:1 (Square)"]
    [POST /api/prompt with -WebSession $session → ...]
AI: 视频已生成：output_mouse_10s_1080p_1x1.mp4 (8.5 MB, 1088x1088)
```

### Session 4: I2VA with Cloud-Uploaded Image (豆包/Doubao)

```
User: [上传图片] 提示词：网球场上打羽毛球的女生 @图片1；输出：720p 8s
ComfyUI：http://...?mgat=xxx
AI: [Detects cloud-uploaded image via @图片1 reference and CDN URL]
    [Downloads image to temp dir: h3_upload_12345.png]
    [Uploads temp file to ComfyUI]
    [Reads workflows/i2va.json (1 image = I2VA)]
    [Edits prompt, sets first_frame to uploaded filename]
    [Establishes session, POST /api/prompt → prompt_id: ghi789]
    [Polls until completion]
    [Downloads video, cleans up temp image]
AI: 视频已生成：output_badminton_girl_8s_720p.mp4 (2.3 MB, 1280x736)
```

### Session 5: Ref2VA with @图片引用 (Multiple Images, 720p 9:16)

```
User: [Uploads hero.png and villain.png] 提示词：穿红披风的小男孩面对黑色机甲怪兽 @图片1 @图片2
输出：720p 9:16 8s；ComfyUI：http://...?mgat=xxx
AI: [Detects @图片1 and @图片2 references, retrieves both uploaded images]
    [Uploads both to ComfyUI: hero.png, villain.png]
    [Reads workflows/ref2va.json (2 images = Ref2VA)]
    [Edits prompt, sets ref_image_0=hero.png, ref_image_1=villain.png, megapixels=0.9, aspect_ratio="9:16 (Portrait Widescreen)"]
    [Establishes session, POST /api/prompt → ...]
    [Polls until completion, downloads video]
AI: 视频已生成：output_boy_vs_monster_8s_720p_9x16.mp4 (3.1 MB, 736x1280)
```

### Session 6: Ref2VA with Remote URL Images

```
User: 提示词：赛博朋克城市夜景；参考图1：https://example.com/char.png；参考图2：https://example.com/scene.png
输出：720p 8s；ComfyUI：http://...?mgat=xxx
AI: [Downloads both images from URLs to temp dir]
    [Uploads both to ComfyUI: char.png, scene.png]
    [Reads workflows/ref2va.json (2 images = Ref2VA)]
    [Edits prompt, sets ref_image_0=char.png, ref_image_1=scene.png]
    [Establishes session, POST /api/prompt → ...]
    [Polls until completion, downloads video, cleans up temp files]
AI: 视频已生成：output_cyberpunk_8s_720p.mp4 (3.1 MB, 1280x736)
```

## Reference Files

- [references/base-en.txt](references/base-en.txt) — H3 base spec for T2VA/I2VA
- [references/ref-en.txt](references/ref-en.txt) — H3 full-reference spec for Ref2VA (six-section rewrite)

## No Temporary Files Policy

**CRITICAL**: Do NOT create any temporary script files (.ps1, .py, .bat) during skill execution. All commands must be executed inline via the `Shell` tool.

- ❌ **FORBIDDEN**: Creating files like `run.ps1`, `submit.py`, `temp.sh` for intermediate steps
- ✅ **REQUIRED**: Execute PowerShell commands directly in the `Shell` tool using inline syntax
- ✅ **REQUIRED**: If a command is too long, break it into multiple sequential `Shell` calls, NOT by writing to a file
- ✅ **REQUIRED**: Save only the final video output file to the user-specified directory
- ✅ **REQUIRED**: Clean up any temporary data files (e.g., uploaded images copied locally) after the task completes

### Why?

Each skill invocation should be clean and leave only the intended output. Creating multiple script files pollutes the user's workspace and makes debugging confusing.

### Correct Pattern

```
# ✅ DO: Execute inline
Shell("powershell -Command 'Invoke-WebRequest -Uri http://... -UseBasicParsing'")

# ❌ DON'T: Create then execute
Write("run.ps1", "...")
Shell("powershell -File run.ps1")
```

## Installation

```bash
npx skills add danranshizhi/h3-video-generator --yes
```
