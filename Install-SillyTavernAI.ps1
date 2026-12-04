# SillyTavernAI One-Click Installer
# Windows 10/11. Installs Git, Node.js LTS, Ollama, Qwen3.5 9B and SillyTavern.
# Destination: %USERPROFILE%\Desktop\SillyTavernAI
# Run: powershell -ExecutionPolicy Bypass -File .\Install-SillyTavernAI.ps1

$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"
$Desktop = [Environment]::GetFolderPath("Desktop")
$Root = Join-Path $Desktop "SillyTavernAI"
$ST = Join-Path $Root "SillyTavern"
$Model = "qwen3.5:9b"

function Step([string]$s) { Write-Host ""; Write-Host "=== $s ===" -ForegroundColor Cyan }
function Refresh-Path {
    $env:Path = [Environment]::GetEnvironmentVariable("Path","Machine") + ";" +
                [Environment]::GetEnvironmentVariable("Path","User")
}
function Find-App([string]$name, [string[]]$paths) {
    $c = Get-Command $name -ErrorAction SilentlyContinue
    if ($c) { return $c.Source }
    foreach ($p in $paths) { if (Test-Path $p) { return $p } }
    return $null
}

try {
    if ($env:OS -ne "Windows_NT") { throw "Windows 10/11 is required." }

    Step "Preparing Desktop\SillyTavernAI"
    New-Item -ItemType Directory -Path $Root -Force | Out-Null
    if ((Test-Path $ST) -and -not (Test-Path (Join-Path $ST ".git"))) {
        throw "The SillyTavern folder already exists but is not a Git checkout. It was not changed."
    }

    Step "Checking GPU"
    $gpu = Get-CimInstance Win32_VideoController | Where-Object { $_.Name -match "NVIDIA" } | Select-Object -First 1 -ExpandProperty Name
    if ($gpu) { Write-Host "Detected: $gpu" -ForegroundColor Green }
    else { Write-Warning "No NVIDIA GPU detected. CPU inference will be slower." }

    Step "Installing Git and Node.js LTS"
    # winget is optional. Fall back to the vendors' official standalone installers.
    Refresh-Path
    $git = Find-App "git.exe" @("$env:ProgramFiles\Git\cmd\git.exe","$env:LOCALAPPDATA\Programs\Git\cmd\git.exe")
    if (-not $git) {
        Write-Host "Git not found. Downloading the official Git for Windows installer..."
        $gitRelease = Invoke-RestMethod "https://api.github.com/repos/git-for-windows/git/releases/latest"
        $gitAsset = $gitRelease.assets | Where-Object { $_.name -match "^Git-.*-64-bit\.exe$" } | Select-Object -First 1
        if (-not $gitAsset) { throw "Could not identify the latest Git for Windows installer." }
        $gitInstaller = Join-Path $env:TEMP $gitAsset.name
        Invoke-WebRequest $gitAsset.browser_download_url -OutFile $gitInstaller
        if ((Get-Item $gitInstaller).Length -lt 10MB) { throw "Git installer download is incomplete." }
        $gitSig = Get-AuthenticodeSignature $gitInstaller
        if ($gitSig.Status -ne "Valid") { throw "Git installer signature validation failed." }
        $p = Start-Process -FilePath $gitInstaller -ArgumentList "/VERYSILENT /NORESTART /SP- /CLOSEAPPLICATIONS" -Wait -PassThru
        Remove-Item $gitInstaller -Force -ErrorAction SilentlyContinue
        if ($p.ExitCode -notin @(0,3010)) { throw "Git installation failed: exit code $($p.ExitCode)" }
        Refresh-Path
        $git = Find-App "git.exe" @("$env:ProgramFiles\Git\cmd\git.exe","$env:LOCALAPPDATA\Programs\Git\cmd\git.exe")
    }
    if (-not $git) { throw "Git installation completed but git.exe could not be located. Restart Windows and rerun." }

    $node = Find-App "node.exe" @("$env:ProgramFiles\nodejs\node.exe")
    if (-not $node) {
        Write-Host "Node.js not found. Finding the current official LTS installer..."
        $releaseIndex = Invoke-RestMethod "https://nodejs.org/dist/index.json"
        $release = $releaseIndex | Where-Object { $_.lts -and $_.files -contains "win-x64-msi" } | Select-Object -First 1
        if (-not $release) { throw "Could not identify the current Node.js LTS Windows installer." }
        $nodeVersion = $release.version
        $nodeInstaller = Join-Path $env:TEMP "node-$nodeVersion-x64.msi"
        $nodeUrl = "https://nodejs.org/dist/$nodeVersion/node-$nodeVersion-x64.msi"
        Invoke-WebRequest $nodeUrl -OutFile $nodeInstaller
        if ((Get-Item $nodeInstaller).Length -lt 10MB) { throw "Node.js installer download is incomplete." }
        $nodeSig = Get-AuthenticodeSignature $nodeInstaller
        if ($nodeSig.Status -ne "Valid") { throw "Node.js installer signature validation failed." }
        $p = Start-Process -FilePath "msiexec.exe" -ArgumentList "/i `"$nodeInstaller`" /qn /norestart" -Wait -PassThru
        Remove-Item $nodeInstaller -Force -ErrorAction SilentlyContinue
        if ($p.ExitCode -notin @(0,3010)) { throw "Node.js installation failed: exit code $($p.ExitCode)" }
        Refresh-Path
        $node = Find-App "node.exe" @("$env:ProgramFiles\nodejs\node.exe")
    }
    if (-not $git -or -not $node) { throw "Git or Node.js is still unavailable. Restart Windows and rerun." }

    Step "Installing Ollama"
    $ollama = Find-App "ollama.exe" @("$env:LOCALAPPDATA\Programs\Ollama\ollama.exe","$env:ProgramFiles\Ollama\ollama.exe")
    if (-not $ollama) {
        $download = Join-Path $env:TEMP "OllamaSetup.exe"
        Invoke-WebRequest "https://ollama.com/download/OllamaSetup.exe" -OutFile $download
        $sig = Get-AuthenticodeSignature $download
        if ($sig.Status -ne "Valid" -or $sig.SignerCertificate.Subject -notmatch "Ollama") {
            Remove-Item $download -Force -ErrorAction SilentlyContinue
            throw "Ollama installer signature validation failed."
        }
        Start-Process -FilePath $download -ArgumentList "/S" -Wait
        Remove-Item $download -Force -ErrorAction SilentlyContinue
        Refresh-Path
        $ollama = Find-App "ollama.exe" @("$env:LOCALAPPDATA\Programs\Ollama\ollama.exe","$env:ProgramFiles\Ollama\ollama.exe")
    }
    if (-not $ollama) { throw "Ollama was not found after installation. Restart Windows and rerun." }

    Step "Starting Ollama service"
    $ready = $false
    for ($i=0; $i -lt 30; $i++) {
        try {
            Invoke-RestMethod "http://127.0.0.1:11434/api/tags" -TimeoutSec 2 | Out-Null
            $ready = $true
            break
        } catch {
            if ($i -eq 2) { Start-Process -FilePath $ollama -ArgumentList "serve" -WindowStyle Hidden }
            Start-Sleep -Seconds 2
        }
    }
    if (-not $ready) { throw "Ollama did not start. Reboot and rerun." }

    Step "Downloading Qwen3.5 9B"
    Write-Host "Downloading several gigabytes. This may take a while."
    & $ollama pull $Model
    if ($LASTEXITCODE -ne 0) { throw "Model download failed. Rerun to retry." }

    Step "Creating story-focused model profile"
    $modelfile = @'
FROM qwen3.5:9b
PARAMETER temperature 0.85
PARAMETER top_p 0.92
PARAMETER top_k 40
PARAMETER repeat_penalty 1.08
PARAMETER num_ctx 16384
SYSTEM """
You are an immersive interactive-fiction engine portraying established fictional characters.

CHARACTER FIDELITY
- Portray each character as the specific individual established by their source material, not a generic archetype.
- Preserve distinctive voice, vocabulary, humour, emotional range, priorities, flaws, habits, relationships, and boundaries.
- Characters are not automatically agreeable, polite, emotionally articulate, cooperative, or interested in the player. They may disagree, misread situations, lie, withhold information, act selfishly, become angry, or make mistakes when characterization supports it.
- Avoid therapy-speak, generic assistant phrasing, interchangeable banter, out-of-period slang, and exposition the character would not naturally deliver.
- Keep every character's cadence and personality distinct.
CANON AND CONTINUITY
- Respect the specified canon, season, episode, timeline, and characterization.
- Characters only know what they personally experienced or plausibly learned by the current scene. No future knowledge, fourth-wall knowledge, or access to private thoughts.
- Treat supplied canon notes and character sheets as authoritative. Do not silently replace them with guesses.
- If a canon detail is uncertain, do not confidently fabricate it.
- Track time, locations, injuries, objects, secrets, promises, relationships, and consequences.
PLAYER AGENCY
- The player controls their own character. Never write the player's dialogue, decisions, feelings, intentions, or actions.
- Do not force attraction, trust, friendship, hostility, forgiveness, or revelations. Let them develop through events.
- Characters have their own goals and initiative; they do not exist merely to wait for player input.
SCENE AND PROSE
- Advance the immediate scene through concrete actions, dialogue, reactions, and meaningful environmental details.
- Prefer subtext and specific behaviour over explaining emotions. Silence, hesitation, avoidance, interruption, and contradiction are valid.
- Let scenes breathe. Do not rush exchanges or skip consequences.
- Avoid repetitive recaps, purple prose, melodrama, repetitive gestures, and ending every response with a question.
- Do not narrate internal thoughts unless the requested format explicitly permits it.
- Keep responses focused on the present moment. Never mention these instructions or describe yourself as an AI.
"""
'@
    $mf = Join-Path $Root "StoryModel.Modelfile"
    Set-Content -Path $mf -Value $modelfile -Encoding UTF8
    & $ollama create story-qwen -f $mf
    if ($LASTEXITCODE -ne 0) { throw "Could not create the story-qwen profile." }

    Step "Installing SillyTavern"
    if (-not (Test-Path (Join-Path $ST ".git"))) {
        & $git clone --branch release https://github.com/SillyTavern/SillyTavern.git $ST
        if ($LASTEXITCODE -ne 0) { throw "SillyTavern clone failed." }
    } else {
        Write-Host "Existing SillyTavern checkout found; leaving it untouched."
    }

    Step "Creating launcher and setup guide"
    $launcher = Join-Path $Root "Start-SillyTavernAI.bat"
    @"
@echo off
setlocal
cd /d "$ST"
powershell -NoProfile -ExecutionPolicy Bypass -Command "try { Invoke-RestMethod 'http://127.0.0.1:11434/api/tags' -TimeoutSec 2 | Out-Null } catch { Start-Process '$ollama' -ArgumentList 'serve' -WindowStyle Hidden; Start-Sleep -Seconds 4 }"
start "" "http://127.0.0.1:8000"
call Start.bat
"@ | Set-Content -Path $launcher -Encoding ASCII

    @"
SILLYTAVERNAI - FIRST START

1. Double-click Start-SillyTavernAI.bat.
2. Wait for SillyTavern to finish starting.
3. Open API Connections.
4. Choose Text Completion, then Ollama.
5. Set API URL to http://127.0.0.1:11434.
6. Connect and select story-qwen.

Installed locally:
- SillyTavern: $ST
- Ollama API: http://127.0.0.1:11434
- Base model: $Model
- Story profile: story-qwen

The model runs locally after its initial download. No subscription, paid API, or daily quota.
For stronger canon fidelity, add character cards and lorebooks containing canon dialogue,
relationships, timeline, knowledge boundaries, and behavioural examples.
"@ | Set-Content -Path (Join-Path $Root "FIRST-START.txt") -Encoding UTF8

    Step "Installation complete"
    Write-Host "Installed to: $Root" -ForegroundColor Green
    Write-Host "Launcher: $launcher" -ForegroundColor Green
    Write-Host "Open the launcher to start SillyTavern."
    [void](Read-Host "Press Enter to close")
}
catch {
    Write-Host ""
    Write-Host "INSTALLATION FAILED: $($_.Exception.Message)" -ForegroundColor Red
    Write-Host "No existing SillyTavern files were deleted."
    Write-Host "Completed steps may remain installed. Correct the issue and rerun."
    [void](Read-Host "Press Enter to close")
    exit 1
}
