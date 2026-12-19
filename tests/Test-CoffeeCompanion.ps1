#requires -Version 5.1
# Supply a separate, unpacked runtime fixture. No installer, game or third-party
# plugin code is executed. The original fixture is never modified.
[CmdletBinding()]
param([Parameter(Mandatory=$true)][string]$Fixture,[string]$OutputPath)
$ErrorActionPreference='Stop';Set-StrictMode -Version 2.0
$repo=Split-Path -Parent $PSScriptRoot
$Fixture=(Resolve-Path -LiteralPath $Fixture).Path
function Test-CodeHash([string]$Path){$text=[IO.File]::ReadAllText($Path).TrimStart([char]0xFEFF).Replace("`r`n","`n").Replace("`r","`n");$sha=[Security.Cryptography.SHA256]::Create();try{([BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($text)))).Replace('-','')}finally{$sha.Dispose()}}
$codeHashes=[ordered]@{}
foreach($file in @('installer/ZhaoHuoInstaller.psm1','installer/CoffeeCompanion.ps1','installer/CharacterManager.ps1','installer/CharacterState.ps1','installer/CharacterTransactions.ps1','tests/Test-CoffeeCompanion.ps1')){$codeHashes[$file]=Test-CodeHash (Join-Path $repo $file)}
$module=Import-Module (Join-Path $repo 'installer\ZhaoHuoInstaller.psm1') -Force -PassThru
$work=Join-Path $PSScriptRoot ('.work\coffee-'+[Guid]::NewGuid().ToString('N'))
$package=$repo;$plugin='BepInEx\plugins\ZhaoHuoNatural'
$quiet={param($Message,$Level)};$checks=New-Object 'System.Collections.Generic.List[string]'
function Write-Text([string]$Path,[string]$Text){New-Item -ItemType Directory -Path (Split-Path -Parent $Path) -Force|Out-Null;[IO.File]::WriteAllText($Path,$Text,(New-Object Text.UTF8Encoding($false)))}
function Save-Json([string]$Path,[object]$Value){Write-Text $Path ($Value|ConvertTo-Json -Depth 20)}
function Hash([string]$Path){(Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash}
function Assert([bool]$Condition,[string]$Name){if(-not $Condition){throw ('FAIL: '+$Name)};$checks.Add($Name);Write-Host ('PASS: '+$Name)}
function State([string]$Game){Get-Content -LiteralPath (Join-Path $Game 'BepInEx\ZhaoHuoNatural-install\ActiveManifest.json') -Raw -Encoding UTF8|ConvertFrom-Json}
function Snapshot([string]$Root){$map=@{};if(Test-Path -LiteralPath $Root){foreach($f in @(Get-ChildItem -LiteralPath $Root -Recurse -File)){$map[$f.FullName.Substring($Root.Length+1)]=Hash $f.FullName}};return $map}
function Same([hashtable]$Before,[hashtable]$After){if($Before.Count-ne $After.Count){return $false};foreach($k in $Before.Keys){if($Before[$k]-ne $After[$k]){return $false}};return $true}
function Apply([string]$Game,[string]$Character,[string]$Variant){Set-PortraitAppearance -GamePath $Game -PackageRoot $package -CharacterId $Character -VariantId $Variant -Log $quiet}
function Check([string]$Game,[string]$Character,[string]$Variant){Set-PortraitAppearance -GamePath $Game -PackageRoot $package -CharacterId $Character -VariantId $Variant -CheckOnly -Log $quiet}
$pe=New-Object byte[] 256;$pe[0]=0x4D;$pe[1]=0x5A;$pe[0x3C]=0x80;$pe[0x80]=0x50;$pe[0x81]=0x45;$pe[0x84]=0x64;$pe[0x85]=0x86
function New-Game([string]$Name,[switch]$Existing){
    $game=Join-Path $work ($Name+'\steamapps\common\LegendOfMortal')
    New-Item -ItemType Directory -Path (Join-Path $game 'Mortal_Data\Managed') -Force|Out-Null
    [IO.File]::WriteAllBytes((Join-Path $game 'Mortal.exe'),$pe);[IO.File]::WriteAllBytes((Join-Path $game 'UnityPlayer.dll'),$pe)
    Write-Text (Join-Path ([IO.Directory]::GetParent($game).Parent.FullName) 'appmanifest_1859910.acf') '"AppState" { "buildid" "90000001" }'
    $hashes=[ordered]@{}
    foreach($name in @('Assembly-CSharp.dll','Mortal.Core.dll','Mortal.Story.dll','Fungus.dll')){$file=Join-Path $game ('Mortal_Data\Managed\'+$name);Write-Text $file ('INERT TEST ASSEMBLY '+$name);$hashes[$name]=Hash $file}
    & $module {param($Hashes) $script:SupportedGameBuilds=@([pscustomobject]@{BuildId='90000001';Hashes=$Hashes})} $hashes
    return $game
}
function Add-Coffee([string]$Game){
    $names=@('winhttp.dll','doorstop_config.ini','BepInEx\plugins\LOMAssistant\LOMAssistant.dll','BepInEx\plugins\LOMAssistant\Newtonsoft.Json.dll')
    $names+=@(& $module {$script:CoffeeCore.Keys|ForEach-Object{'BepInEx\core\'+$_}})
    foreach($name in $names){
        $dest=Join-Path $Game $name
        New-Item -ItemType Directory -Path (Split-Path -Parent $dest) -Force|Out-Null
        Copy-Item -LiteralPath (Join-Path $Fixture $name) -Destination $dest -Force
    }
    return $names
}
function Shared-Snapshot([string]$Game,[string[]]$Names){
    $out=@{};foreach($n in $Names){$out[$n]=Hash (Join-Path $Game $n)};return $out
}
$a=New-Game 'A'
$null=Apply $a player natural
$names=Add-Coffee $a
$external=Shared-Snapshot $a $names
$before=Snapshot $a
Assert ((Check $a player natural).Status -eq 'Checked' -and (Same $before (Snapshot $a))) 'Preflight is read-only after Coffee replaces loader'
Assert ((Apply $a player natural).Status -eq 'Applied') 'Existing installation transfers framework ownership'
Assert (@((State $a).OwnedFiles|Where-Object RelativePath -notlike ($plugin+'\*')).Count -eq 0) 'No shared file remains owned'
Assert ((Apply $a player natural).Status -eq 'NoOp') 'Reapplying is idempotent'
$disabled=Join-Path $a 'BepInEx\DisabledMods\20261207_123456'
New-Item -ItemType Directory -Path $disabled -Force|Out-Null
Move-Item -LiteralPath (Join-Path $a $plugin) -Destination $disabled
$mirror=Join-Path $disabled 'ZhaoHuoNatural'
Write-Text (Join-Path $mirror 'unknown.dll') 'unregistered'
$sel=Join-Path $mirror 'characters.json';$saved=[IO.File]::ReadAllBytes($sel)
Write-Text $sel 'altered'
Assert (-not (Get-PortraitManagerState $a $package).CanApply) 'Corrupt disabled backup rejected'
[IO.File]::WriteAllBytes($sel,$saved)
$before=Snapshot $a
Assert ((Get-PortraitManagerState $a $package).CanApply -and (Same $before (Snapshot $a))) 'Disabled data detected without writing'
Assert ((Apply $a player natural).ChangedFiles -ge 47) 'Registered disabled portraits restored'
Assert ((Test-Path -LiteralPath $sel) -and -not (Test-Path -LiteralPath (Join-Path $a ($plugin+'\unknown.dll')))) 'Mirror preserved and unknown files excluded'
Assert ((Same $external (Shared-Snapshot $a $names))) 'Restoration preserves external framework'
$art=(Get-ChildItem (Join-Path $a ($plugin+'\Portraits')) -Filter *.png|Select-Object -First 1).FullName
$bytes=[IO.File]::ReadAllBytes($art);Write-Text $art 'bad'
Assert (-not (Get-PortraitManagerState $a $package).CanApply) 'Active art tampering is still rejected'
[IO.File]::WriteAllBytes($art,$bytes)
Uninstall-PortraitManager -GamePath $a -Log $quiet
Assert ((Same $external (Shared-Snapshot $a $names))) 'Normal uninstall leaves Coffee intact'
$b=New-Game 'B'
$names=Add-Coffee $b
$external=Shared-Snapshot $b $names
Assert ((Apply $b player natural).Status -eq 'Applied') 'Fresh installation after Coffee'
Assert ((Same $external (Shared-Snapshot $b $names))) 'Fresh install preserves every shared file'
foreach($path in @('winhttp.dll','doorstop_config.ini','BepInEx\core\BepInEx.Core.dll','BepInEx\core\BepInEx.Unity.Mono.Preloader.dll','BepInEx\plugins\LOMAssistant\LOMAssistant.dll')){
    $dst=Join-Path $b $path;Write-Text $dst 'bad'
    Assert (-not (Get-PortraitManagerState $b $package).CanApply) ('Bad input rejected: '+$path)
    Copy-Item -LiteralPath (Join-Path $Fixture $path) -Destination $dst -Force
}
$c=New-Game 'C'
$null=Apply $c player natural
$names=Add-Coffee $c
$external=Shared-Snapshot $c $names
Uninstall-PortraitManager -GamePath $c -Log $quiet
Assert ((Same $external (Shared-Snapshot $c $names))) 'Direct uninstall before reapply preserves Coffee'
# Reproduce the two upstream uninstall branches by moving only fixture data.
$removed=Join-Path $work 'uninstalled'
New-Item -ItemType Directory -Path $removed -Force|Out-Null
Move-Item -LiteralPath (Join-Path $b 'BepInEx\plugins\LOMAssistant') -Destination (Join-Path $removed 'coffee-B')
$retained=@($names|Where-Object{$_ -notlike 'BepInEx\plugins\*'})
$before=Shared-Snapshot $b $retained
Assert ((Apply $b player white).Status -eq 'Applied') 'Retained be.789 without Coffee plugin supports switching'
Assert (Same $before (Shared-Snapshot $b $retained)) 'Retained loader and core are not overwritten'
Uninstall-PortraitManager -GamePath $b -Log $quiet
Assert (Same $before (Shared-Snapshot $b $retained)) 'Retained core survives direct uninstall'
$d=New-Game 'D'
$null=Apply $d player xianxia
$null=Apply $d 'xiahou-lan' refined
$names=Add-Coffee $d
$held=Join-Path $d 'BepInEx\DisabledMods\20261219_204400'
New-Item -ItemType Directory -Path $held -Force|Out-Null
Move-Item -LiteralPath (Join-Path $d $plugin) -Destination $held
foreach($rel in @('BepInEx\plugins\LOMAssistant','winhttp.dll','BepInEx\core')){
    Move-Item -LiteralPath (Join-Path $d $rel) -Destination $removed
}
$before=Snapshot $d
$failed=$false
try{$null=Apply $d player white}catch{$failed=$_.Exception.Message -match '不完整|未知'}
Assert ($failed -and (Same $before (Snapshot $d))) 'Partial removal remains blocked without writes'
Move-Item -LiteralPath (Join-Path $d 'doorstop_config.ini') -Destination $removed
$before=Snapshot $d
$backup=Snapshot $held
Assert ((Check $d player white).Status -eq 'Checked' -and (Same $before (Snapshot $d))) 'Removed framework and disabled portraits can be checked without modifying files'
Assert ((Apply $d player white).Status -eq 'Applied') 'Restores shipped framework and switches a disabled xianxia portrait to white'
Assert ((Get-PortraitManagerState $d $package).CanApply -and (Same $backup (Snapshot $held))) 'Restored install valid and disabled backup untouched'
Assert (((State $d).Characters|Where-Object Id -eq 'xiahou-lan').SelectedVariantId -eq 'refined') 'Unrelated character selection retained'
Assert ((Hash (Join-Path $d 'winhttp.dll')) -eq (Hash (Join-Path $repo 'Loader\winhttp.dll'))) 'Restored runtime uses the pinned offline loader'
Assert ((Apply $d player white).Status -eq 'NoOp') 'Reapplying after recovery does not change files'
Uninstall-PortraitManager -GamePath $d -Log $quiet
Assert ((-not (Test-Path (Join-Path $d 'winhttp.dll'))) -and (Same $backup (Snapshot $held))) 'Uninstall removes only the reinstalled framework and active art'
$report=[ordered]@{Passed=$true;TestCount=$checks.Count;Checks=@($checks.ToArray());CodeHashAlgorithm='SHA256-UTF8-noBOM-LF-v1';CodeHashes=$codeHashes;RuntimeInputs=$external;Scope='Offline synthetic game, real manager assets and separately built Coffee 3.9.1 fixture. No third-party binaries distributed.'}
if($OutputPath){Save-Json $OutputPath $report}
Write-Host ('Passed: '+$checks.Count)
