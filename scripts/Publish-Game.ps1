param(
 [Parameter(Mandatory=$true)][string]$GameDirectory,
 [Parameter(Mandatory=$true)][string]$Version
)
$ErrorActionPreference='Stop'
# Explicit release command; never publish the technical preview as a finished game.
$repo='IstikFramer/ASTRALIS-Game'
if($env:GITHUB_REPOSITORY -cne $repo){throw 'Run only in the dedicated ASTRALIS-Game repository.'}
if($Version -notmatch '^[0-9]+\.[0-9]+\.[0-9]+$' -or [version]$Version -lt [version]'0.1.0'){throw 'Only accepted playable game versions >= 0.1.0 can be published.'}
$tag='civilization-current'
$out=Join-Path ([IO.Path]::GetTempPath()) ('astralis-publish-'+[Guid]::NewGuid().ToString('N'))
function Invoke-GitHubCli($arguments){
 $result=& gh.exe @arguments
 if($LASTEXITCODE -ne 0){throw "GitHub release command failed: $($arguments -join ' ')"}
 return $result
}
try{
 & (Join-Path $PSScriptRoot 'New-GameRelease.ps1') -GameDirectory $GameDirectory -OutputDirectory $out -Version $Version
 $manifest=Join-Path $out 'game-manifest.json'
 $m=Get-Content -LiteralPath $manifest -Raw|ConvertFrom-Json
 $previousPreference=$ErrorActionPreference
 try{
  $ErrorActionPreference='Continue'
  $r=& gh.exe release view $tag --repo $repo --json assets 2>$null
  $viewExit=$LASTEXITCODE
 }finally{$ErrorActionPreference=$previousPreference}
 if($viewExit -ne 0){
  Invoke-GitHubCli @('release','create',$tag,'--repo',$repo,'--title','ASTRALIS Civilization delivery','--notes','Civilization assets and current version manifest.','--latest=false','--target',$env:GITHUB_SHA)|Out-Null
  $r=Invoke-GitHubCli @('release','view',$tag,'--repo',$repo,'--json','assets')
 }
 $existing=@{}
 foreach($a in ($r|ConvertFrom-Json).assets){$existing[$a.name]=$a}
 $old=Join-Path $out 'previous-manifest'
 if($existing.ContainsKey('game-manifest.json')){
  Invoke-GitHubCli @('release','download',$tag,'--repo',$repo,'--pattern','game-manifest.json','--output',$old)|Out-Null
  $oldVersion=[version](Get-Content -LiteralPath $old -Raw|ConvertFrom-Json).version
  if([version]$Version -le $oldVersion){throw 'Game version must increase.'}
 }
 $assets=@(Get-ChildItem -LiteralPath $out -Filter '*.bin' -File)
 $new=@($assets|Where-Object {!$existing.ContainsKey($_.Name)})
 if($existing.Count+$new.Count+1 -gt 1000){throw 'Release asset limit approaching; use a new storage schema before publishing.'}
 foreach($file in $assets){
  if($existing.ContainsKey($file.Name)){
   if([long]$existing[$file.Name].size -ne $file.Length){throw "Existing asset size mismatch: $($file.Name)"}
   continue
  }
  Invoke-GitHubCli @('release','upload',$tag,$file.FullName,'--repo',$repo)|Out-Null
 }
 # Verify asset names and sizes before exposing the new manifest.
 $current=(Invoke-GitHubCli @('release','view',$tag,'--repo',$repo,'--json','assets')|ConvertFrom-Json).assets
 $lookup=@{}
 foreach($a in $current){$lookup[$a.name]=$a}
 foreach($entry in $m.files){
  if(!$lookup.ContainsKey($entry.asset) -or [long]$lookup[$entry.asset].size -ne [long]$entry.size){throw "Missing or incomplete game asset: $($entry.path)"}
 }
 Invoke-GitHubCli @('release','upload',$tag,$manifest,'--repo',$repo,'--clobber')|Out-Null
 Write-Host "Published game version $Version. Launcher updates are independent."
}finally{
 if(Test-Path -LiteralPath $out){Remove-Item -LiteralPath $out -Force -Recurse}
}
