# Builds PixelPet.exe with the C# compiler that comes with Windows.
# Add -Test to also run the self-test, which opens no windows.
param([switch]$Test)
$ErrorActionPreference = 'Stop'
$here = $PSScriptRoot
$out = Join-Path $here 'out'
New-Item -ItemType Directory -Force $out | Out-Null
$csc = "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe"
$orig = Join-Path $here 'PixelPet.original.exe'

# The original's display settings, so he is drawn at the same size.
$text = [Text.Encoding]::UTF8.GetString([IO.File]::ReadAllBytes($orig))
$from = $text.IndexOf('<assembly ')
$to = $text.IndexOf('</assembly>', $from) + 11
[IO.File]::WriteAllText("$out\app.manifest", $text.Substring($from, $to - $from))

$common = '/nologo', '/optimize+', '/r:System.dll', '/r:System.Core.dll', '/r:System.Windows.Forms.dll', '/r:System.Drawing.dll', '/r:System.Web.Extensions.dll', "/resource:$orig,PixelPet.original"
& $csc $common /target:winexe "/win32manifest:$out\app.manifest" "/out:$out\PixelPet.exe" "$here\MousePet.cs" "$here\Tasks.cs"
if ($LASTEXITCODE) { throw 'The build failed.' }
if ($Test) {
  & $csc $common /target:exe /main:SelfTest "/win32manifest:$out\app.manifest" "/out:$out\selftest.exe" "$here\MousePet.cs" "$here\Tasks.cs" "$here\SelfTest.cs"
  if ($LASTEXITCODE) { throw 'The test build failed.' }
  & "$out\selftest.exe"
  if ($LASTEXITCODE) { throw 'The self-test failed.' }
}
"Built $out\PixelPet.exe"
