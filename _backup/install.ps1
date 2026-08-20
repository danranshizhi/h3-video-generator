# H3 Video Generator Skill - Windows Installation Script
# Usage:
#   1. Local install:  .\install.ps1
#   2. Remote install: iex (iwr -UseBasicParsing https://raw.githubusercontent.com/<user>/h3-video-generator/main/install.ps1)

param(
    [string]$InstallDir = "$env:USERPROFILE\.trae-cn\skills"
)

$SkillName = "h3-video-generator"
$SkillPath = Join-Path $InstallDir $SkillName

Write-Host "=== H3 Video Generator Skill Installer ===" -ForegroundColor Cyan
Write-Host "Skill name: $SkillName"
Write-Host "Install dir: $SkillPath"
Write-Host ""

# Create install directory
if (-not (Test-Path $InstallDir)) {
    Write-Host "Creating install directory: $InstallDir"
    New-Item -Path $InstallDir -ItemType Directory -Force | Out-Null
}

# Detect source: script directory (local) or GitHub (remote)
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
if (-not $ScriptDir) { $ScriptDir = $PWD.Path }

if (Test-Path (Join-Path $ScriptDir "SKILL.md")) {
    Write-Host "Installing from local directory: $ScriptDir"
    # Local: copy files
    if (Test-Path $SkillPath) {
        Write-Host "Removing existing install at $SkillPath"
        Remove-Item -Recurse -Force $SkillPath
    }
    Copy-Item -Recurse $ScriptDir $SkillPath
} else {
    Write-Host "Installing from GitHub (remote)..."
    $Repo = "https://github.com/danranshizhi/h3-video-generator"
    if (Get-Command git -ErrorAction SilentlyContinue) {
        git clone $Repo $SkillPath
    } else {
        Write-Host "git not found, falling back to download zip..."
        $Zip = "$env:TEMP\h3-video-generator.zip"
        Invoke-WebRequest -Uri "$Repo/archive/refs/heads/main.zip" -OutFile $Zip
        Expand-Archive -Path $Zip -DestinationPath $env:TEMP -Force
        Move-Item "$env:TEMP\h3-video-generator-main" $SkillPath -Force
        Remove-Item $Zip
    }
}

# Verify install
if (Test-Path (Join-Path $SkillPath "SKILL.md")) {
    Write-Host ""
    Write-Host "=== Installation succeeded ===" -ForegroundColor Green
    Write-Host "Skill location: $SkillPath"
    Write-Host ""
    Write-Host "Usage:" -ForegroundColor Yellow
    Write-Host "  1. Restart Trae/agent IDE"
    Write-Host "  2. Provide: prompt + optional images + ComfyUI address with mgat"
    Write-Host "  3. AI will auto-route to T2VA / I2VA / Ref2VA based on image count"
    Write-Host ""
    Write-Host "Example:"
    Write-Host "  'prompt: baby sunscreen ad; comfyui: http://...?mgat=xxx; duration: 5s'"
} else {
    Write-Host ""
    Write-Host "=== Installation FAILED ===" -ForegroundColor Red
    Write-Host "SKILL.md not found at $SkillPath"
    exit 1
}
