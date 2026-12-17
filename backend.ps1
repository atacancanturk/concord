param([switch]$Run, [switch]$Smoke)
$ErrorActionPreference = 'Stop'
Push-Location $PSScriptRoot
$vars = 'JAVA_HOME','NODE_PATH','POSTGRES_PASSWORD','SPRING_DATASOURCE_URL','SPRING_DATASOURCE_USERNAME','SPRING_DATASOURCE_PASSWORD','CONCORD_SEED'
$old = @{}
$container = $null
foreach ($key in $vars) { $old[$key] = [Environment]::GetEnvironmentVariable($key) }
try {
    . "$PSScriptRoot\jdk.ps1"
    $env:JAVA_HOME = Get-ConcordJdk
    .\verify.ps1
    $maven = '.build/tools/apache-maven-3.9.11/bin/mvn.cmd'
    if ($IsLinux) { $maven = (Get-Command mvn -ErrorAction Stop).Source }
    elseif (!(Test-Path $maven)) {
        $maven = '.build/apache-maven-3.9.11/bin/mvn.cmd'
        if (!(Test-Path $maven)) { $maven = (Get-Command mvn.cmd -ErrorAction Stop).Source }
    }
    if (Test-Path .build/browser/node_modules/playwright) { $env:NODE_PATH = "$PWD/.build/browser/node_modules" }
    $env:POSTGRES_PASSWORD = [Guid]::NewGuid().ToString('N')
    $env:SPRING_DATASOURCE_PASSWORD = [Guid]::NewGuid().ToString('N')
    $env:SPRING_DATASOURCE_USERNAME = 'concord_app'
    $env:CONCORD_SEED = [Guid]::NewGuid().ToString('N')
    $container = docker run --rm -d --tmpfs /var/lib/postgresql/data -e POSTGRES_PASSWORD -p 127.0.0.1::5432 postgres:17-alpine
    if ($LASTEXITCODE -ne 0) { throw 'Start Docker Desktop and retry.' }
    $env:POSTGRES_PASSWORD = $null
    for ($i=0; $i -lt 60; $i++) {
        docker exec $container pg_isready -h 127.0.0.1 -U postgres | Out-Null
        if ($LASTEXITCODE -eq 0) { break }
        Start-Sleep -Milliseconds 500
    }
    if ($i -eq 60) { throw 'PostgreSQL startup timed out' }
    $port = (docker port $container 5432/tcp).Split(':')[-1]
    $env:SPRING_DATASOURCE_URL = "jdbc:postgresql://127.0.0.1:$port/postgres"
    ("CREATE ROLE concord_app LOGIN PASSWORD '$env:SPRING_DATASOURCE_PASSWORD';" + [Environment]::NewLine +
        (Get-Content -Raw db/demo.sql)) | docker exec -i $container psql -X -q -v ON_ERROR_STOP=1 -U postgres
    if ($LASTEXITCODE -ne 0) { throw 'Database initialization failed' }
    if (!$Run -and !$Smoke) {
        Get-Content -Raw db/test.sql | docker exec -i $container psql -X -q -v ON_ERROR_STOP=1 -U postgres
        if ($LASTEXITCODE -ne 0) { throw 'Test fixture initialization failed' }
    }
    $goal = if ($Run -or $Smoke) { 'package' } else { 'test' }
    & $maven "-Dmaven.repo.local=$PWD/.build/m2" -B -ntp $goal "-DskipTests=$($goal -eq 'package')"
    if ($LASTEXITCODE -ne 0) { throw "Maven $goal failed" }
    if ($Run -or $Smoke) {
        # Synthetic per-run access codes. Never persist them or redirect demo output.
        $hmac = [Security.Cryptography.HMACSHA256]::new([Text.Encoding]::UTF8.GetBytes($env:CONCORD_SEED))
        foreach ($actor in 'buyer1','venue1','cashier1') {
            $mac = $hmac.ComputeHash([Text.Encoding]::UTF8.GetBytes($actor))
            $signature = [BitConverter]::ToString($mac).Replace('-','').ToLowerInvariant()
            if ($actor -eq 'buyer1') { $buyerCode = "$actor.$signature" }
            if (!$Smoke) { [Console]::WriteLine("$actor.$signature") }
        }
        $hmac.Dispose()
        if ($Smoke) {
            $demo = Start-Process -FilePath "$env:JAVA_HOME\bin\java.exe" -ArgumentList '-jar','target/concord-0.1.0-SNAPSHOT.jar','--server.port=18081' -WindowStyle Hidden -PassThru
            try {
                for ($i=0; $i -lt 30; $i++) {
                    Start-Sleep -Seconds 1
                    if ($demo.HasExited) { throw 'Packaged demo stopped unexpectedly' }
                    if (Get-NetTCPConnection -LocalPort 18081 -OwningProcess $demo.Id -State Listen -ErrorAction SilentlyContinue) { break }
                }
                if ($i -eq 30) { throw 'Packaged demo startup timed out' }
                $body = '{"supplier":"venue1","limit":50000000,"mode":"REVIEW_EXCESS","currency":"TRY"}'
                $offer = Invoke-RestMethod -Method Post -Uri http://127.0.0.1:18081/agreements -Headers @{ Authorization = "Bearer $buyerCode" } -ContentType application/json -Body $body
                if (!$offer.id -or $offer.active) { throw 'Unexpected proposal state' }
                Write-Host 'Packaged demo accepted the temporary buyer code and created a pending proposal.'
            } finally {
                if (!$demo.HasExited) { $demo.Kill(); $demo.WaitForExit() }
            }
            return
        }
        Write-Host 'Use the local demo codes above at http://127.0.0.1:8080'
        & "$env:JAVA_HOME\bin\java.exe" -jar target/concord-0.1.0-SNAPSHOT.jar
        if ($LASTEXITCODE -ne 0) { throw 'Demo failed' }
    }
} finally {
    if ($container -match '^[0-9a-f]{64}$') { docker stop $container | Out-Null }
    foreach ($key in $vars) { [Environment]::SetEnvironmentVariable($key,$old[$key]) }
    Pop-Location
}
