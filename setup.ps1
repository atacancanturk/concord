#Requires -Version 7.0
param([string]$Python)
$ErrorActionPreference = 'Stop'
if (!$IsWindows -or $env:PROCESSOR_ARCHITECTURE -ne 'AMD64') { throw 'Use Windows x64.' }
Push-Location $PSScriptRoot
try {
    function Install-ConcordArchive($Url, $Algorithm, $Digest, $Directory, $Executable) {
        if (Test-Path ".build/tools/$Directory/bin/$Executable") { return }
        $zip = ".build/tools/$Directory.zip"
        curl.exe --fail --location --retry 3 --silent --show-error --output $zip $Url
        if ($LASTEXITCODE -ne 0 -or (Get-FileHash $zip -Algorithm $Algorithm).Hash -ne $Digest) {
            throw "Download or checksum failed for $Directory"
        }
        tar.exe -xf $zip -C .build/tools
        if ($LASTEXITCODE -ne 0 -or !(Test-Path ".build/tools/$Directory/bin/$Executable")) {
            throw "Extraction failed for $Directory"
        }
        Remove-Item -LiteralPath $zip
    }
    New-Item -ItemType Directory -Force .build/tools | Out-Null
    Install-ConcordArchive 'https://github.com/adoptium/temurin21-binaries/releases/download/jdk-21.0.13.1%2B2/OpenJDK21U-jdk_x64_windows_hotspot_21.0.13.1_2.zip' SHA256 'bbebea1469996b276683c9299c227b294f85c847039c82633218186a4ad4fbf2' 'jdk-21.0.13.1+2' 'javac.exe'
    Install-ConcordArchive 'https://repo.maven.apache.org/maven2/org/apache/maven/apache-maven/3.9.11/apache-maven-3.9.11-bin.zip' SHA512 '03e2d65d4483a3396980629f260e25cac0d8b6f7f2791e4dc20bc83f9514db8d0f05b0479e699a5f34679250c49c8e52e961262ded468a20de0be254d8207076' 'apache-maven-3.9.11' 'mvn.cmd'
    if (!$Python) {
        $bundled = "$HOME/.cache/codex-runtimes/codex-primary-runtime/dependencies/python/python.exe"
        $Python = if (Test-Path $bundled) { $bundled } else { 'python' }
    }
    & $Python -c "import sys; sys.exit(sys.version_info[:2] != (3, 12))"
    if ($LASTEXITCODE) { throw 'Pass -Python with a Python 3.12 executable.' }
    & $Python -m pip install --no-cache-dir --only-binary=:all: --upgrade --target .build/python312 Pillow==12.2.0 reportlab==4.4.9 pypdfium2==4.30.0
    if ($LASTEXITCODE) { throw 'Document dependency installation failed' }
    npm.cmd install --prefix .build/browser --no-save --ignore-scripts --no-audit --no-fund --prefer-online playwright@1.60.0
    if ($LASTEXITCODE) { throw 'Playwright installation failed' }
} finally {
    Pop-Location
}
