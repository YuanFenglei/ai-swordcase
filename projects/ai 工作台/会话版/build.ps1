param([string]$Sdk)
$ErrorActionPreference='Stop'
$root=(Resolve-Path "$PSScriptRoot/../../..").Path
$base=Join-Path $root '_local/ai-session-bin'
if(!$Sdk){$Sdk=Join-Path $base 'sdk'}
$out=Join-Path $base ([BitConverter]::ToString([Security.Cryptography.SHA256]::Create().ComputeHash([IO.File]::ReadAllBytes("$PSScriptRoot\Window.cs"))).Replace("-","").Substring(0,12))
$exe=Join-Path $out 'Sessions.exe'
if(!(Test-Path $exe)){
    New-Item -ItemType Directory -Force $out | Out-Null
    Copy-Item "$Sdk/lib/net462/Microsoft.Web.WebView2.*.dll" $out
    Copy-Item "$Sdk/runtimes/win-x64/native/WebView2Loader.dll" $out
    $fw="$env:WINDIR/Microsoft.NET/Framework64/v4.0.30319"
    $refs=@('WindowsBase','PresentationFramework','PresentationCore') | ForEach-Object {"/reference:$fw\WPF\$_.dll"}
    $refs+=@('Core','Wpf') | ForEach-Object {"/reference:$out\Microsoft.Web.WebView2.$_.dll"}
    & "$fw/csc.exe" /nologo /codepage:65001 /target:winexe /platform:x64 /reference:System.Web.Extensions.dll /reference:System.Xaml.dll @refs "/out:$exe" "$PSScriptRoot\Window.cs"
    if($LASTEXITCODE){throw 'Build failed'}
}
$exe


