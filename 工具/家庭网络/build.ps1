$ErrorActionPreference='Stop'
$base=Join-Path $PSScriptRoot '../../_local'
$sdk=Join-Path $base 'ai-session-bin/sdk'
$out=New-Item -ItemType Directory -Force -Path (Join-Path $PSScriptRoot 'bin')
$fw="$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319"
Copy-Item "$sdk/lib/net462/Microsoft.Web.WebView2.*.dll" $out.FullName
Copy-Item "$sdk/runtimes/win-x64/native/WebView2Loader.dll" $out.FullName
$refs=@('WindowsBase','PresentationFramework','PresentationCore') | ForEach-Object {"/reference:$fw\WPF\$_.dll"}
$refs+=@('Core','Wpf') | ForEach-Object {"/reference:$out\Microsoft.Web.WebView2.$_.dll"}
& "$fw/csc.exe" /nologo /codepage:65001 /target:winexe /platform:x64 /reference:System.Windows.Forms.dll /reference:System.Drawing.dll /reference:System.Xaml.dll @refs "/out:$out\HomeNetWatch.exe" "$PSScriptRoot\Window.cs"
if($LASTEXITCODE){throw 'Build failed'}
[IO.File]::WriteAllText("$out\source.txt",$PSScriptRoot)
[IO.File]::WriteAllText("$out\python.txt",(Get-Command python.exe).Source)
