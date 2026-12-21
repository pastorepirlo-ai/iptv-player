# Windows paketindeki kirpilmis libmpv-2.dll yerine tam surumu koyar.
# Kaynak: shinchiro/mpv-winbuild-cmake (mpv.io'nun yonlendirdigi Windows derlemesi).
# Surum ve SHA-256 sabittir; ozet tutmazsa derleme durur.
param([Parameter(Mandatory = $true)][string]$Dest)
$ErrorActionPreference = 'Stop'

$tag = '20261210'
$file = 'mpv-dev-x86_64-20261210-git-afd386480c.7z'
$sha = '9f7cb0c52e4e1297aa5ab2e33fe59273b81646a8d93b9361042d8d4c875d3af5'
$target = Join-Path $Dest 'libmpv-2.dll'
if (-not (Test-Path $target)) { throw "libmpv-2.dll beklenen yerde yok: $target" }

$tmp = Join-Path ([IO.Path]::GetTempPath()) ("mpv-" + [Guid]::NewGuid())
New-Item -ItemType Directory $tmp | Out-Null
$dll = Join-Path $tmp 'libmpv-2.dll'

$got = $false
try {
  $arc = Join-Path $tmp 'mpv.7z'
  Invoke-WebRequest "https://github.com/shinchiro/mpv-winbuild-cmake/releases/download/$tag/$file" -OutFile $arc -MaximumRetryCount 3 -RetryIntervalSec 5
  $got = $true
} catch {
  Write-Host "Kaynak surum indirilemedi: $($_.Exception.Message)"
}
if ($got) {
  $h = (Get-FileHash $arc -Algorithm SHA256).Hash.ToLower()
  if ($h -ne $sha) { throw "SHA-256 tutmuyor: $h" }
  7z e $arc "-o$tmp" 'libmpv-2.dll' -y | Out-Null
  if ($LASTEXITCODE -ne 0) { throw '7z acilamadi' }
} else {
  # Kaynak eski surumleri bir sure sonra siler: kendi son surumumuzdeki kopya kullanilir.
  gh release download -R $env:GITHUB_REPOSITORY -p 'iptv-windows.zip' -D $tmp
  if ($LASTEXITCODE -ne 0) { throw 'Yedek kaynak da alinamadi' }
  Expand-Archive (Join-Path $tmp 'iptv-windows.zip') (Join-Path $tmp 'zip')
  Copy-Item (Join-Path $tmp 'zip/libmpv-2.dll') $dll
}

# Gecmeli yayin filtresi gercekten var mi (kirpilmis surum yanlislikla paketlenmesin).
$txt = [Text.Encoding]::ASCII.GetString([IO.File]::ReadAllBytes($dll))
if (-not $txt.Contains('bwdif')) { throw 'libmpv icinde bwdif filtresi yok' }

Copy-Item $dll $target -Force
Write-Host "libmpv-2.dll: $((Get-Item $target).Length) bayt, SHA-256 $((Get-FileHash $target).Hash.ToLower())"
Remove-Item $tmp -Recurse -Force
