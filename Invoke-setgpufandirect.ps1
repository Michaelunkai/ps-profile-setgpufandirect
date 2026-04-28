$__extractedFunctionName = '_SetGpuFanDirect'
$__extractedCommandName = '_SetGpuFanDirect'
$__extractedScriptPath = $PSCommandPath
$__extractedArgs = @($args)
if ($__extractedArgs -contains '-SelfTest') {
    [pscustomobject]@{
        Function = $__extractedFunctionName
        Command = $__extractedCommandName
        Script = $__extractedScriptPath
        Exists = [bool](Test-Path -LiteralPath $__extractedScriptPath)
        Mode = 'SelfTest'
    } | ConvertTo-Json -Compress
    return
}

function _SetGpuFanDirect {
    # GPU fan control via nvml.dll (no MSI Afterburner required)
    # Also sets nvidia-smi power limit scaled by FanPct
    param(
        [int]$FanPct        = 100,
        [int]$PowerLimitPct = 100
    )
    if ($FanPct -lt 0)  { $FanPct = 0 }
    if ($FanPct -gt 100){ $FanPct = 100 }

    # --- 1. nvidia-smi: persistence mode + power limit ---
    if (Get-Command nvidia-smi -ErrorAction SilentlyContinue) {
        nvidia-smi -pm 1 2>$null | Out-Null
        # Scale watts: PowerLimitPct maps to 50-400W
        $watts = [int](100 + ($FanPct / 100.0) * 300)
        if ($watts -gt 400) { $watts = 400 }
        nvidia-smi -pl $watts 2>$null | Out-Null
        # Lock clocks to max so GPU stays at full performance even at idle
        $maxGpuClk = (nvidia-smi --query-gpu=clocks.max.graphics --format=csv,noheader,nounits 2>$null)
        if ($maxGpuClk) { $maxGpuClk = $maxGpuClk.Trim() } else { $maxGpuClk = "3090" }
        if ($maxGpuClk -notmatch '^\d+$') { $maxGpuClk = "3090" }
        nvidia-smi -lgc $maxGpuClk,$maxGpuClk 2>$null | Out-Null
    }

    # --- 2. NVML: force fan speed directly (bypasses zero-RPM stop) ---
    $nvmlScript = Join-Path $PSScriptRoot '_SetNvGpuFan.ps1'
    if (-not (Test-Path $nvmlScript)) {
        $nvmlScript = 'C:\Users\micha\Documents\WindowsPowerShell\_SetNvGpuFan.ps1'
    }
    if (Test-Path $nvmlScript) {
        & $nvmlScript -FanPct $FanPct
    } else {
        Write-Host "[GPU-FAN] _SetNvGpuFan.ps1 not found - only power limit applied" -ForegroundColor Yellow
    }

    # --- 3. Report final state ---
    if (Get-Command nvidia-smi -ErrorAction SilentlyContinue) {
        $info = nvidia-smi --query-gpu=fan.speed,power.draw,temperature.gpu,power.limit --format=csv,noheader,nounits 2>$null
        Write-Host "[GPU] Fan:$(($info -split ',')[0].Trim())% | Power:$(($info -split ',')[1].Trim())W/$(($info -split ',')[3].Trim())W | Temp:$(($info -split ',')[2].Trim())C" -ForegroundColor Cyan
    }
}

& $__extractedCommandName @__extractedArgs