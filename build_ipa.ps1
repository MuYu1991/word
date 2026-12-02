$ErrorActionPreference = 'Stop'
$root = 'D:\WWW\word\flutter_app'
Set-Location $root

# ---- 纯 ASCII 推导中文名，彻底避开 ps1 文件编码问题 ----
$AppName = -join ([char[]](0x82F1, 0x8BED, 0x8BCD, 0x6C47, 0x8868))
$OutIpa  = $AppName + '.ipa'
$SrcZip  = 'Runner.app.zip'
$work    = Join-Path $root '_b'

Write-Host ('Name  : ' + $AppName)
Write-Host ('Output: ' + $OutIpa)

if (Test-Path $work)   { Remove-Item -Recurse -Force $work }
if (Test-Path $OutIpa) { Remove-Item -Force $OutIpa }
New-Item -ItemType Directory -Force $work | Out-Null

# ---- 1) unzip ----
Copy-Item $SrcZip (Join-Path $work '_t.zip') -Force
Set-Location $work
& tar -xf '_t.zip'
if ($LASTEXITCODE -ne 0) { Expand-Archive -LiteralPath '_t.zip' -DestinationPath '.' -Force }
Remove-Item '_t.zip' -Force
Set-Location $root

$app = Get-ChildItem $work -Directory -Recurse -Filter 'Runner.app' | Select-Object -First 1
if (-not $app) { throw 'Runner.app not found in zip' }
$plist = Join-Path $app.FullName 'Info.plist'
if (-not (Test-Path $plist)) { throw 'Info.plist not found' }

# ---- 2) rename display name via python plistlib ----
$py = Get-Command python -ErrorAction SilentlyContinue
if (-not $py) { throw 'Python 3 not found - required to edit binary plist.' }
$code  = 'import plistlib,sys' + "`n"
$code += 'p,n=sys.argv[1],sys.argv[2]' + "`n"
$code += 'd=plistlib.load(open(p,"rb"))' + "`n"
$code += 'print("Current:",d.get("CFBundleDisplayName"),"| ID:",d.get("CFBundleIdentifier"))' + "`n"
$code += 'd["CFBundleDisplayName"]=n' + "`n"
$code += 'd["CFBundleName"]=n' + "`n"
$code += 'plistlib.dump(d,open(p,"wb"))' + "`n"
$code += 'print("Changed to:",n)' + "`n"
$tmp = Join-Path $work '_p.py'
Set-Content -Path $tmp -Value $code -Encoding ASCII
& python $tmp $plist $AppName
if ($LASTEXITCODE -ne 0) { throw 'plist edit failed' }

# ---- 3) pack via python zipfile (Payload prefix guaranteed) ----
$payload = Join-Path $work 'Payload'
New-Item -ItemType Directory -Force $payload | Out-Null
Move-Item -Path $app.FullName -Destination $payload -Force
Set-Location $root
$packer = Join-Path $work '_pack.py'
$pc  = 'import zipfile,os,sys' + "`n"
$pc += 'work,out=sys.argv[1],sys.argv[2]' + "`n"
$pc += 'z=zipfile.ZipFile(out,"w",zipfile.ZIP_DEFLATED)' + "`n"
$pc += 'for r,_,fs in os.walk(os.path.join(work,"Payload")):' + "`n"
$pc += '    for f in fs:' + "`n"
$pc += '        p=os.path.join(r,f)' + "`n"
$pc += '        z.write(p,os.path.relpath(p,work).replace(os.sep,"/"))' + "`n"
$pc += 'z.close();print("packed")' + "`n"
Set-Content -Path $packer -Value $pc -Encoding ASCII
$asciiOut = Join-Path $work 'out.ipa'
& python $packer $work $asciiOut
if (-not (Test-Path $asciiOut)) { throw 'pack failed' }
Move-Item -Force -LiteralPath $asciiOut -Destination (Join-Path $root $OutIpa)

# ---- 4) verify ----
if (-not (Test-Path $OutIpa)) { throw 'ipa not found: ' + $OutIpa }
Add-Type -AssemblyName System.IO.Compression.FileSystem
$size = (Get-Item $OutIpa).Length
Write-Host ('Size: ' + $size)
if ($size -lt 1000000) { throw 'ipa too small, pack broken' }
try {
    $z = [System.IO.Compression.ZipFile]::OpenRead($OutIpa)
    $names = @($z.Entries.FullName)
    $z.Dispose()
} catch {
    throw 'zip open failed: ' + $_.Exception.Message
}
Write-Host ('Entries: ' + $names.Count)
Write-Host ('Backslash: ' + @($names | Where-Object { $_ -like '*\*' }).Count)
$names | Select-Object -First 4 | ForEach-Object { Write-Host ('  ' + $_) }
$ok = @($names | Where-Object { $_ -like 'Payload/Runner.app/*' } | Select-Object -First 1)
if ($ok.Count -gt 0) { Write-Host 'Structure: OK' } else { Write-Host 'Structure: FAIL' }

# ---- 5) cleanup ----
Set-Location $root
Remove-Item -Recurse -Force $work
Write-Host ('DONE -> ' + $OutIpa)