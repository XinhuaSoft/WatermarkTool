[CmdletBinding()]
param(
    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]]$PythonArgs
)

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$pythonScript = Join-Path $scriptDir 'watermark_tool.py'
$requirementsPath = Join-Path $scriptDir 'requirements.txt'
$venvPath = Join-Path $scriptDir '.venv'
$venvPython = Join-Path $venvPath 'Scripts\python.exe'
$activateScript = Join-Path $venvPath 'Scripts\Activate.ps1'

if (-not (Test-Path -Path $pythonScript -PathType Leaf)) {
    Write-Error "Python script not found: $pythonScript"
    exit 1
}

if (-not $PythonArgs -or $PythonArgs.Count -eq 0) {
    Write-Host 'Usage example:'
    Write-Host '  .\run_watermark.ps1 input.pdf output.pdf --text "CONFIDENTIAL" --position tile'
    exit 1
}

$bootstrapExe = $null
$bootstrapArgs = @()

if (Get-Command python -ErrorAction SilentlyContinue) {
    $bootstrapExe = 'python'
} elseif (Get-Command py -ErrorAction SilentlyContinue) {
    $bootstrapExe = 'py'
    $bootstrapArgs = @('-3')
} else {
    Write-Error 'Python is not found. Install Python and ensure python or py is in PATH.'
    exit 1
}

if (-not (Test-Path -Path $venvPython -PathType Leaf)) {
    Write-Host "Creating virtual environment at: $venvPath"
    & $bootstrapExe @bootstrapArgs -m venv $venvPath
    if ($LASTEXITCODE -ne 0) {
        Write-Error 'Failed to create virtual environment.'
        exit $LASTEXITCODE
    }
}

Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass -Force
. $activateScript

$exitCode = 0

try {
    if (Test-Path -Path $requirementsPath -PathType Leaf) {
        $requiredPackages = @(
            Get-Content -Path $requirementsPath |
                ForEach-Object { $_.Trim() } |
                Where-Object { $_ -and -not $_.StartsWith('#') } |
                ForEach-Object { ($_ -split '[<>=!~\[]', 2)[0].Trim() } |
                Where-Object { $_ }
        )

        $missingPackages = @()
        foreach ($pkg in $requiredPackages) {
            & python -m pip show $pkg *> $null
            if ($LASTEXITCODE -ne 0) {
                $missingPackages += $pkg
            }
        }

        if ($missingPackages.Count -gt 0) {
            Write-Host "Installing missing dependencies: $($missingPackages -join ', ')"
            & python -m pip install -r $requirementsPath
            if ($LASTEXITCODE -ne 0) {
                throw 'Failed to install dependencies.'
            }
        } else {
            Write-Host 'All dependencies are already installed in the virtual environment.'
        }
    }

    & python $pythonScript @PythonArgs
    $exitCode = $LASTEXITCODE
}
finally {
    if (Get-Command deactivate -ErrorAction SilentlyContinue) {
        deactivate
    }
}

exit $exitCode
