param([switch]$Compare, [string]$Python)
$ErrorActionPreference = 'Stop'
Push-Location $PSScriptRoot
$prior = $env:PYTHONPATH
try {
    if (!$Python) {
        $bundled = "$HOME\.cache\codex-runtimes\codex-primary-runtime\dependencies\python\python.exe"
        $Python = if (Test-Path $bundled) { $bundled } else { 'python' }
    }
    $env:PYTHONPATH = if (Test-Path .build/python312) { "$PWD/.build/python312" } else { "$PWD/.build/python" }
    & $Python -m unittest discover -s evaluation -v
    if ($LASTEXITCODE -ne 0) { throw 'Document checks failed' }
    if ($Compare) {
        & $Python evaluation/compare.py
        if ($LASTEXITCODE -ne 0) { throw 'Local comparison failed' }
    }
} finally {
    $env:PYTHONPATH = $prior
    Pop-Location
}
