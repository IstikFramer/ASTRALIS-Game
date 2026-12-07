param(
 [Parameter(Mandatory=$true)][string]$GameDirectory,
 [Parameter(Mandatory=$true)][string]$OutputDirectory,
 [Parameter(Mandatory=$true)][string]$Version,
 [string]$Entrypoint='ASTRALIS.exe'
)
$ErrorActionPreference='Stop'
if($Version -notmatch '^[0-9]+\.[0-9]+\.[0-9]+([\-][a-zA-Z0-9.-]+)?$'){throw 'Invalid version'}
$game=(Resolve-Path -LiteralPath $GameDirectory).Path.TrimEnd('\','/')
$out=[IO.Path]::GetFullPath($OutputDirectory)
if($out.StartsWith($game+[IO.Path]::DirectorySeparatorChar,[StringComparison]::OrdinalIgnoreCase) -or $out -ieq $game){throw 'Output must be outside game directory'}
$null=New-Item -ItemType Directory -Force -Path $out
$files=@(Get-ChildItem -LiteralPath $game -File -Recurse | Sort-Object FullName | ForEach-Object{
 $rel=$_.FullName.Substring($game.Length+1).Replace('\','/')
 if($rel -ieq '.installed.json' -or $_.Length -ge 2147483648){throw "Unsupported asset: $rel"}
 $hash=(Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
 $asset=$hash+'.bin'
 Copy-Item -LiteralPath $_.FullName -Destination (Join-Path $out $asset) -Force
 [ordered]@{path=$rel;size=$_.Length;sha256=$hash;asset=$asset}
})
if(!($files | Where-Object {$_.path -ceq $Entrypoint})){throw 'Missing entrypoint'}
if(@($files.asset | Sort-Object -Unique).Count -gt 999){throw 'Too many assets for one GitHub Release; bundle game resources before publishing.'}
$manifest=[ordered]@{schema=1;version=$Version;entrypoint=$Entrypoint;files=$files}
[IO.File]::WriteAllText((Join-Path $out 'game-manifest.json'),($manifest | ConvertTo-Json -Depth 8),(New-Object Text.UTF8Encoding($false)))
