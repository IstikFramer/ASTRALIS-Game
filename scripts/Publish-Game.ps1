param(
 [Parameter(Mandatory=$true)][string]$GameDirectory,
 [Parameter(Mandatory=$true)][string]$Version
)
$ErrorActionPreference='Stop'
$PSNativeCommandUseErrorActionPreference=$false
$repo='IstikFramer/ASTRALIS-Game'
$tag='civilization-current'
if($env:GITHUB_REPOSITORY -cne $repo){throw 'Wrong repository.'}
if($Version -notmatch '^[0-9]+\.[0-9]+\.[0-9]+$' -or [version]$Version -lt [version]'0.1.0'){throw 'Invalid civilization version.'}
$gh=(Get-Command gh.exe -CommandType Application -ErrorAction Stop).Source
$out=Join-Path ([IO.Path]::GetTempPath()) ('astralis-publish-'+[Guid]::NewGuid().ToString('N'))
function Run-Gh([string[]]$CommandArgs){
 $result=& $gh @CommandArgs
 if($LASTEXITCODE -ne 0){throw "gh exited with $LASTEXITCODE : $($CommandArgs -join ' ')"}
 return ($result -join [Environment]::NewLine)
}
try{
 Write-Host "Packaging civilization $Version"
 & (Join-Path $PSScriptRoot 'New-GameRelease.ps1') -GameDirectory $GameDirectory -OutputDirectory $out -Version $Version
 $manifest=Join-Path $out 'game-manifest.json'
 $m=Get-Content -LiteralPath $manifest -Raw|ConvertFrom-Json
 $assets=@(Get-ChildItem -LiteralPath $out -Filter '*.bin' -File)
 Write-Host "Prepared $($assets.Count) unique assets."
 $releaseJson=& $gh release view $tag --repo $repo --json assets,isDraft 2>$null
 $viewExit=$LASTEXITCODE
 if($viewExit -ne 0){
  Write-Host "Creating draft release $tag"
  Run-Gh -CommandArgs @('release','create',$tag,'--repo',$repo,'--title','ASTRALIS Civilization delivery','--notes','Civilization assets and current version manifest.','--draft','--latest=false','--target',$env:GITHUB_SHA)|Out-Null
 }
 $release=(Run-Gh -CommandArgs @('release','view',$tag,'--repo',$repo,'--json','assets,isDraft'))|ConvertFrom-Json
 $existing=@{}
 foreach($a in $release.assets){$existing[$a.name]=$a}
 $old=Join-Path $out 'previous-manifest.json'
 $sameManifest=$false
 if($existing.ContainsKey('game-manifest.json')){
  Run-Gh -CommandArgs @('release','download',$tag,'--repo',$repo,'--pattern','game-manifest.json','--output',$old)|Out-Null
  $previous=Get-Content -LiteralPath $old -Raw|ConvertFrom-Json
  if([version]$Version -lt [version]$previous.version){throw 'Refusing to downgrade the release.'}
  if([version]$Version -eq [version]$previous.version){
   $before=@($previous.files|Sort-Object path|ForEach-Object {"$($_.path):$($_.sha256):$($_.size)"})
   $after=@($m.files|Sort-Object path|ForEach-Object {"$($_.path):$($_.sha256):$($_.size)"})
   if(($before -join '|') -cne ($after -join '|') -or $previous.entrypoint -cne $m.entrypoint){throw 'Version already published with different files; increase the version.'}
   $sameManifest=$true
   Write-Host 'Identical version already present; verifying existing assets.'
  }
 }
 $new=@($assets|Where-Object {!$existing.ContainsKey($_.Name)})
 if($existing.Count+$new.Count+1 -gt 1000){throw 'Release asset limit approaching.'}
 foreach($file in $assets){
  if($existing.ContainsKey($file.Name)){
   if([long]$existing[$file.Name].size -ne $file.Length){throw "Existing asset size mismatch: $($file.Name)"}
   continue
  }
  Write-Host "Uploading $($file.Name) ($($file.Length) bytes)"
  Run-Gh -CommandArgs @('release','upload',$tag,$file.FullName,'--repo',$repo)|Out-Null
 }
 $current=(Run-Gh -CommandArgs @('release','view',$tag,'--repo',$repo,'--json','assets,isDraft'))|ConvertFrom-Json
 $lookup=@{}
 foreach($a in $current.assets){$lookup[$a.name]=$a}
 foreach($entry in $m.files){
  if(!$lookup.ContainsKey($entry.asset) -or [long]$lookup[$entry.asset].size -ne [long]$entry.size){throw "Missing or incomplete game asset: $($entry.path)"}
 }
 if(!$sameManifest){
  Write-Host 'Uploading manifest after content verification.'
  Run-Gh -CommandArgs @('release','upload',$tag,$manifest,'--repo',$repo,'--clobber')|Out-Null
 }
 if($current.isDraft){
  Write-Host 'Making verified civilization release public.'
  Run-Gh -CommandArgs @('release','edit',$tag,'--repo',$repo,'--draft=false','--latest=false')|Out-Null
 }
 Write-Host "Published civilization $Version to $tag"
}finally{
 if(Test-Path -LiteralPath $out){Remove-Item -LiteralPath $out -Force -Recurse}
}
