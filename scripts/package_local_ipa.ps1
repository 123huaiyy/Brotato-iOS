<#
.SYNOPSIS
    Packages CI-built Brotato-iOS-Shell-unsigned.ipa with your local PC Brotato 1.2.0.6
    Brotato.pck and official Brotato app icon (extracted directly from Brotato.pck)
    into a ready-to-install iOS IPA (LiveContainer-3.8.14-Ultimate / SideStore / TrollStore).
#>
param(
    [string]$CiArtifactDir = "E:\移植3\Brotato-iOS\out\ci",
    [string]$PcGameDir = "E:\移植3\Brotato",
    [string]$OutputDir = "E:\移植3\Brotato-iOS\dist"
)

$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem
Add-Type -AssemblyName System.Drawing

$shellIpa = (Get-ChildItem -LiteralPath $CiArtifactDir -Recurse -Filter "Brotato-iOS-Shell-unsigned.ipa" -File | Select-Object -First 1).FullName
$pckPath = Join-Path $PcGameDir "Brotato.pck"

if (-not $shellIpa -or -not (Test-Path -LiteralPath $shellIpa)) {
    throw "Missing Brotato-iOS-Shell-unsigned.ipa under $CiArtifactDir"
}
if (-not (Test-Path -LiteralPath $pckPath)) {
    throw "Missing Brotato.pck at $pckPath"
}

$stage = Join-Path $env:TEMP ("brotato-pack-" + [Guid]::NewGuid().ToString("N").Substring(0, 8))
New-Item -ItemType Directory -Force -Path $stage, $OutputDir | Out-Null

function Extract-FileFromGodotPck([string]$PckFile, [string]$ResPath) {
    $fs = [System.IO.File]::OpenRead($PckFile)
    $br = New-Object System.IO.BinaryReader($fs)
    try {
        $magic = [System.Text.Encoding]::ASCII.GetString($br.ReadBytes(4))
        if ($magic -ne "GDPC") { throw "Invalid PCK magic: $magic" }
        $pckVer = $br.ReadUInt32()
        $null = $br.ReadBytes(12) # ver major/minor/patch
        if ($pckVer -eq 1) {
            $null = $br.ReadBytes(64)
        } elseif ($pckVer -eq 2) {
            $null = $br.ReadBytes(76)
        }
        $count = $br.ReadUInt32()
        for ($i = 0; $i -lt $count; $i++) {
            $plen = $br.ReadUInt32()
            $path = [System.Text.Encoding]::UTF8.GetString($br.ReadBytes($plen)).TrimEnd([char]0)
            $off = $br.ReadUInt64()
            $sz = $br.ReadUInt64()
            $null = $br.ReadBytes(16)
            if ($pckVer -ge 2) { $null = $br.ReadUInt32() }
            if ($path -eq $ResPath) {
                $null = $fs.Seek([long]$off, [System.IO.SeekOrigin]::Begin)
                return $br.ReadBytes([int]$sz)
            }
        }
        return $null
    } finally {
        $br.Close(); $fs.Close()
    }
}

try {
    Write-Host "[1/4] Extracting Brotato-iOS-Shell-unsigned.ipa..."
    [System.IO.Compression.ZipFile]::ExtractToDirectory($shellIpa, $stage)
    $appDir = Join-Path $stage "Payload\Brotato.app"
    if (-not (Test-Path -LiteralPath $appDir)) { throw "Payload/Brotato.app not found in shell IPA" }

    Write-Host "[2/4] Copying Brotato.pck (v1.2.0.6 + DLC1 + DLC2)..."
    Copy-Item -LiteralPath $pckPath -Destination (Join-Path $appDir "Brotato.pck") -Force

    Write-Host "[3/4] Extracting official Brotato icon from Brotato.pck (res://brotato_icon.png)..."
    $iconBytes = Extract-FileFromGodotPck -PckFile $pckPath -ResPath "res://brotato_icon.png"
    if ($iconBytes -and $iconBytes.Length -gt 64) {
        $ms = New-Object System.IO.MemoryStream(,$iconBytes)
        $img = [System.Drawing.Image]::FromStream($ms)
        foreach ($spec in @(
            @{ Name = "AppIcon60x60@2x.png"; Size = 120 },
            @{ Name = "AppIcon60x60@3x.png"; Size = 180 },
            @{ Name = "AppIcon76x76@2x~ipad.png"; Size = 152 },
            @{ Name = "AppIcon83.5x83.5@2x~ipad.png"; Size = 167 }
        )) {
            $bmp = New-Object System.Drawing.Bitmap($spec.Size, $spec.Size)
            $g = [System.Drawing.Graphics]::FromImage($bmp)
            $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
            $g.Clear([System.Drawing.Color]::FromArgb(255, 28, 28, 34))
            $g.DrawImage($img, 0, 0, $spec.Size, $spec.Size)
            $g.Dispose()
            $bmp.Save((Join-Path $appDir $spec.Name), [System.Drawing.Imaging.ImageFormat]::Png)
            $bmp.Dispose()
        }
        $img.Dispose(); $ms.Dispose()

        $plistPath = Join-Path $appDir "Info.plist"
        $plist = [System.IO.File]::ReadAllText($plistPath, [System.Text.Encoding]::UTF8)
        if (-not $plist.Contains("CFBundleIcons")) {
            $iconXml = @"
    <key>CFBundleIcons</key>
    <dict>
        <key>CFBundlePrimaryIcon</key>
        <dict>
            <key>CFBundleIconFiles</key>
            <array>
                <string>AppIcon60x60</string>
            </array>
        </dict>
    </dict>
    <key>CFBundleIcons~ipad</key>
    <dict>
        <key>CFBundlePrimaryIcon</key>
        <dict>
            <key>CFBundleIconFiles</key>
            <array>
                <string>AppIcon60x60</string>
                <string>AppIcon76x76</string>
                <string>AppIcon83.5x83.5</string>
            </array>
        </dict>
    </dict>
</dict>
"@
            $plist = $plist -replace "</dict>\s*</plist>", "$iconXml`n</plist>"
            [System.IO.File]::WriteAllText($plistPath, $plist, (New-Object System.Text.UTF8Encoding $false))
        }
        Write-Host "  Injected official Brotato icons into App bundle and Info.plist"
    }

    $rootSig = Join-Path $appDir "_CodeSignature"
    if (Test-Path -LiteralPath $rootSig) { Remove-Item -LiteralPath $rootSig -Recurse -Force }

    Write-Host "[4/4] Compressing final Brotato-1.2.0.6-iOS-unsigned.ipa..."
    $finalIpa = Join-Path $OutputDir "Brotato-1.2.0.6-iOS-unsigned.ipa"
    if (Test-Path -LiteralPath $finalIpa) { Remove-Item -LiteralPath $finalIpa -Force }

    $fs = [System.IO.File]::Create($finalIpa)
    $zip = New-Object System.IO.Compression.ZipArchive($fs, [System.IO.Compression.ZipArchiveMode]::Create)
    try {
        $payloadRoot = Join-Path $stage "Payload"
        $files = Get-ChildItem -LiteralPath $payloadRoot -Recurse -File
        foreach ($f in $files) {
            $rel = "Payload/" + $f.FullName.Substring($payloadRoot.Length + 1).Replace('\', '/')
            $level = if ($rel -match '\.(pck|png)$') {
                [System.IO.Compression.CompressionLevel]::Fastest
            } else {
                [System.IO.Compression.CompressionLevel]::Optimal
            }
            $entry = $zip.CreateEntry($rel, $level)
            if ($rel -eq "Payload/Brotato.app/Brotato") {
                $entry.ExternalAttributes = (0x81ED -shl 16) # 0100755
            } else {
                $entry.ExternalAttributes = (0x81A4 -shl 16) # 0100644
            }
            $es = $entry.Open()
            $inFs = [System.IO.File]::OpenRead($f.FullName)
            try { $inFs.CopyTo($es) } finally { $inFs.Dispose(); $es.Dispose() }
        }
    } finally {
        $zip.Dispose(); $fs.Dispose()
    }

    $szMB = [Math]::Round((Get-Item $finalIpa).Length / 1MB, 2)
    Write-Host "SUCCESS: $finalIpa ($szMB MB)"
} finally {
    if (Test-Path -LiteralPath $stage) { Remove-Item -LiteralPath $stage -Recurse -Force }
}
