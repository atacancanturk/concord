function Get-ConcordMigrationSql {
    param([string]$Directory = "$PSScriptRoot/../db/migrations")
    $files = @(Get-ChildItem -File $Directory -Filter '*.sql' | Sort-Object Name)
    if (!$files.Count) { throw 'No migrations found' }
    Get-Content -Raw "$PSScriptRoot/../db/roles.sql"
    Get-Content -Raw "$PSScriptRoot/../db/bootstrap.sql"
    $version = 0
    foreach ($file in $files) {
        $version++
        if ($file.Name -cnotmatch '^V([0-9]{3})__[a-z][a-z0-9_]*\.sql$' -or [int]$Matches[1] -ne $version) {
            throw "Expected sequential migration $version at $file"
        }
        $sql = (Get-Content -Raw -Encoding utf8 $file.FullName).Replace("`r`n","`n")
        if (!$sql.Trim() -or $sql -match '(?im)^\s*(\\|(?:BEGIN|COMMIT|ROLLBACK)\s*;)') {
            throw "Migration must contain SQL within the managed transaction: $file"
        }
        # Keep the same uppercase SHA-256 digest on Windows PowerShell 5.1 and PowerShell 7.
        $sha = [Security.Cryptography.SHA256]::Create()
        try {
            $bytes = $sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($sql))
            $hash = [BitConverter]::ToString($bytes).Replace('-', '')
        } finally {
            $sha.Dispose()
        }
        $name = $file.Name
        @"
SELECT EXISTS (SELECT FROM schema_history WHERE version = $version) AS applied,
       EXISTS (SELECT FROM schema_history WHERE version = $version
               AND filename = '$name' AND checksum = '$hash') AS matches,
       EXISTS (SELECT FROM schema_history WHERE version > $version) AS later
\gset
\if :applied
    \if :matches
        \echo Verified $name
    \else
        DO 'BEGIN RAISE EXCEPTION ''Migration drift: $name''; END';
    \endif
\else
    \if :later
        DO 'BEGIN RAISE EXCEPTION ''Migration history gap: $name''; END';
    \endif
    $sql
    INSERT INTO schema_history(version, filename, checksum) VALUES ($version, '$name', '$hash');
    \echo Applied $name
\endif
"@
    }
    @"
SELECT EXISTS (SELECT FROM schema_history WHERE version > $version) AS ahead
\gset
\if :ahead
    DO 'BEGIN RAISE EXCEPTION ''Database newer than checkout''; END';
\endif
"@
}
