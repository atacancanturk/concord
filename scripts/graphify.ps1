# Run from PowerShell 7. Without a query, refresh and validate the index only.
param([ValidateNotNullOrEmpty()][string]$Query)

$ErrorActionPreference = 'Stop'
$previousOut = $env:GRAPHIFY_OUT
$previousUtf8 = $env:PYTHONUTF8
Push-Location $PSScriptRoot/..
try {
    $cli = Join-Path $PWD '.build/graphify-env/Scripts/graphify.exe'
    if (!(Test-Path -LiteralPath $cli)) {
        throw "Missing $cli. See AGENTS.md for setup."
    }
    $env:GRAPHIFY_OUT = Join-Path $PWD '.build/graphify-out'
    $env:PYTHONUTF8 = '1'
    & $cli update src
    if ($LASTEXITCODE -ne 0) { throw "Graphify update failed ($LASTEXITCODE)." }
    $index = Join-Path $env:GRAPHIFY_OUT 'graph.json'
    $graph = Get-Content -LiteralPath $index -Raw -Encoding utf8 | ConvertFrom-Json -AsHashtable
    if (!$graph.nodes.Count) { throw 'Empty Graphify index.' }
    Write-Host "Graphify: $($graph.nodes.Count) nodes, $($graph.links.Count) links."
    if ($Query) {
        & $cli query $Query --budget 350
        if ($LASTEXITCODE -ne 0) { throw "Graphify query failed ($LASTEXITCODE)." }
    }
} finally {
    $env:GRAPHIFY_OUT = $previousOut
    $env:PYTHONUTF8 = $previousUtf8
    Pop-Location
}
