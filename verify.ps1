$ErrorActionPreference = 'Stop'
Push-Location $PSScriptRoot
try {
    . "$PSScriptRoot\jdk.ps1"
    $bin = Join-Path (Get-ConcordJdk) 'bin'
    $compiler = Join-Path $bin 'javac'
    $runtime = Join-Path $bin 'java'
    New-Item -ItemType Directory -Force -Path '.build' | Out-Null
    $sources = Get-ChildItem src/main/java/concord/*.java,src/test/java/concord/*.java
    & $compiler --release 21 -encoding UTF-8 -d .build $sources.FullName
    if ($LASTEXITCODE -ne 0) { throw 'Compilation failed' }
    & $runtime -cp .build concord.SpendingPolicyTest
    if ($LASTEXITCODE -ne 0) { throw 'Checks failed' }
    & $runtime -cp .build concord.AgreementTest
    if ($LASTEXITCODE -ne 0) { throw 'Agreement checks failed' }
    & $runtime -cp .build concord.AgreementTermsTest
    if ($LASTEXITCODE -ne 0) { throw 'Terms checks failed' }
    & $runtime -cp .build concord.DinnerTest
    if ($LASTEXITCODE -ne 0) { throw 'Dinner checks failed' }
    & $runtime -cp .build concord.Demo
    if ($LASTEXITCODE -ne 0) { throw 'Demo failed' }
} finally {
    Pop-Location
}
