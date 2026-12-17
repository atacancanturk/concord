# Resolve a JDK for this project only. Never change the machine environment.
function Get-ConcordJdk {
    $candidates = @($env:JAVA_HOME)
    $compiler = Get-Command javac.exe -ErrorAction SilentlyContinue
    if ($compiler) { $candidates += Split-Path (Split-Path $compiler.Source) }
    $candidates += Get-ChildItem "$env:ProgramFiles\Java\jdk-*" -Directory -ErrorAction SilentlyContinue |
        Sort-Object LastWriteTime -Descending | ForEach-Object FullName
    foreach ($homeDir in $candidates) {
        if (!$homeDir -or !(Test-Path "$homeDir\bin\javac.exe") -or !(Test-Path "$homeDir\release")) { continue }
        $version = Select-String -Path "$homeDir\release" -Pattern '^JAVA_VERSION="(\d+)'
        if ($version -and [int]$version.Matches[0].Groups[1].Value -ge 21) { return $homeDir }
    }
    throw 'Set JAVA_HOME to a JDK supporting --release 21.'
}
