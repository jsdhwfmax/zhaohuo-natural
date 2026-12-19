#requires -Version 5.1
# External, read-only runtime. Pin the complete official Windows x64 Mono build,
# plus the version of the preloader rewritten by the upstream Chinese-path fix.
$script:CoffeeCore = @{
    '0Harmony.dll' = '9710C782B13742FA23B9FC2C3608263BA6F1D08EF1342898FC26A8F539D3F247'
    'AssetRipper.Primitives.dll' = '80D06DCA66453B0FC8AA0EE001D817D076E8E1CB71347E78D22FCEAE25F3F48F'
    'BepInEx.Core.dll' = 'F994FECCEDA9CD747F087DAFB25324908A15C340B208ED794013E19331601124'
    'BepInEx.Preloader.Core.dll' = '70221191F45DEA711E33D800EC5FA6BB3A03F8ACEE9838D5D5D94D7E10DD2EF5'
    'BepInEx.Unity.Common.dll' = 'A5D9F973B4AE934F27204BE93B1BB62ECF7DADDC3F39D587B3B903C8682FB387'
    'BepInEx.Unity.Mono.dll' = 'BF28EDB70B9E43D0F2C471E0B13389DB39B0DCD8552C687775E86576C943422E'
    'BepInEx.Unity.Mono.Preloader.dll' = '9F128A6F345CF2B227A771FBF293D65C45B983379E4EE47D3340015D5555AB10'
    'Mono.Cecil.dll' = '7AE470288FFF4A402899C254D0A76CEFEF55877F5C54F96E83C797CC5BB6E2F6'
    'Mono.Cecil.Mdb.dll' = '5896D1898F616701FFF18F3B2C71E6B844D2390EF9F41E1C5FCCCE8CB27C698E'
    'Mono.Cecil.Pdb.dll' = '174DB44A067F58561510AF746F3CAEB032037762C57A31C8D9EE32DB25174984'
    'Mono.Cecil.Rocks.dll' = '54AC539FB5DDC8B44C0E9ACD0FCB7324F89D1A072EDF8EBC1B06DD691E3D3927'
    'MonoMod.RuntimeDetour.dll' = '6120A4A1FA3287B149F408EEAC04C017C6453E8FD69DBC5D12F1489C087385AB'
    'MonoMod.Utils.dll' = 'C764FA0141E3B9308AE25808BAEA11FEABC0B4843ECFC28EC5C5CC470D6AB420'
    'SemanticVersioning.dll' = '8603F22E2D552A37A9B59474E952FAD4320B53B20A902AB639E7A2ADDDF4FA3E'
}
$script:CoffeePatched = 'D0D02AD6BB0C5B70BB424CC761A125CD9634582CC0FF2A68A187564751A76AE3'
$script:CoffeeLoader = '8C6CDBC38836DEE87E3368F5DE1994D7C0CCEBF29E4CE7ABA3C0981F9375412C'
function Test-ZHCoffeeMarker([string]$Game) {
    $dll=Get-ZHChild $Game 'BepInEx\plugins\LOMAssistant\LOMAssistant.dll'
    Assert-ZHNoLink $dll
    return (Test-Path -LiteralPath $dll -PathType Leaf)
}
function Test-ZHFrameworkFile([string]$Relative) {
    return ($Relative -in @('winhttp.dll','doorstop_config.ini') -or $Relative -match '^BepInEx\\core\\[^\\:]+\.(dll|xml)$')
}
# Coffee's uninstaller keeps its Mono runtime when another plugin is present.
# A loader fingerprint is only a candidate. Test-ZHCoffee still checks all core DLLs.
function Test-ZHRetainedLoader([string]$Game) {
    $loader=Get-ZHChild $Game 'winhttp.dll';Assert-ZHNoLink $loader
    return ((Test-Path -LiteralPath $loader -PathType Leaf) -and (Get-ZHHash $loader) -eq $script:CoffeeLoader)
}
function Test-ZHCoffee([string]$Game) {
    $marker=Test-ZHCoffeeMarker $Game
    if(-not $marker -and -not (Test-ZHRetainedLoader $Game)){return $false}
    if($marker){
        $dir=Get-ZHChild $Game 'BepInEx\plugins\LOMAssistant'
        foreach($name in @('LOMAssistant','Newtonsoft.Json')){
            $file=Get-ZHChild $dir ($name+'.dll');Assert-ZHNoLink $file
            try{$id=[Reflection.AssemblyName]::GetAssemblyName($file)}catch{throw "咖啡伴侣组件缺失或损坏：$name.dll。请先修复咖啡伴侣。"}
            if($id.Name -cne $name){throw "咖啡伴侣组件名称不符：$name.dll。"}
        }
    }
    $loader=Get-ZHChild $Game 'winhttp.dll';$config=Get-ZHChild $Game 'doorstop_config.ini'
    foreach($p in @($loader,$config)){Assert-ZHNoLink $p;if(-not (Test-Path -LiteralPath $p -PathType Leaf)){throw '咖啡伴侣缺少加载器或配置，请先修复咖啡伴侣。'}}
    if((Get-ZHHash $loader) -notin @($script:CoffeeLoader,$script:LoaderHash) -or (Get-ZHMachine $loader) -ne 0x8664){throw '咖啡伴侣目录中的 winhttp.dll 不是已验证的 x64 加载器，未覆盖。'}
    Assert-ZHConfig $config
    $core=Get-ZHChild $Game 'BepInEx\core';Assert-ZHNoLink $core
    if(Test-Path -LiteralPath (Get-ZHChild $core 'BepInEx.dll')){throw '检测到混合运行库。请先修复咖啡伴侣的 BepInEx 6 Mono。'}
    foreach($name in $script:CoffeeCore.Keys){
        $file=Get-ZHChild $core $name;Assert-ZHNoLink $file
        if(-not (Test-Path -LiteralPath $file -PathType Leaf)){throw "咖啡伴侣运行库不完整，缺少 $name。"}
        $hash=Get-ZHHash $file
        if($hash -eq $script:CoffeeCore[$name]){continue}
        if($name -eq 'BepInEx.Unity.Mono.Preloader.dll' -and $hash -eq $script:CoffeePatched){continue}
        throw "咖啡伴侣运行库与已验证的 BepInEx 6 Mono be.789 不符：$name。未覆盖任何组件。"
    }
    return $true
}
function Get-ZHMirrorFile([string]$Mirror,[string]$Relative) {
    if(-not $Relative.StartsWith($script:PluginRelative+'\',[StringComparison]::OrdinalIgnoreCase)){throw '未允许恢复此路径。'}
    $file=Get-ZHChild $Mirror $Relative.Substring($script:PluginRelative.Length+1)
    Assert-ZHNoLink $file
    return $file
}
function Find-ZHCoffeeMirror([object]$Paths,[object]$Manifest,[switch]$Recovery) {
    if(-not $Recovery -and (Test-Path -LiteralPath $Paths.Plugin)){return}
    $records=@($Manifest.OwnedFiles|Where-Object{$_.RelativePath -like ($script:PluginRelative+'\*') -and ($Manifest.SchemaVersion -eq 3 -or $_.InstalledPresent)})
    if(-not @($records|Where-Object RelativePath -eq ($script:PluginRelative+'\ZhaoHuoNatural.dll')).Count){throw '缺少原美化插件记录，不能恢复。'}
    foreach($folder in @('BepInEx\DisabledMods','BepInEx\已停用的Mod')){
        $parent=Get-ZHChild $Paths.Game $folder;Assert-ZHNoLink $parent
        if(-not (Test-Path -LiteralPath $parent -PathType Container)){continue}
        foreach($stamp in @(Get-ChildItem -LiteralPath $parent -Directory|Where-Object Name -match '^\d{8}_\d{6}$'|Sort-Object Name -Descending)){
            $mirror=Get-ZHChild $stamp.FullName 'ZhaoHuoNatural';Assert-ZHNoLink $mirror
            if(-not (Test-Path -LiteralPath $mirror -PathType Container)){continue}
            $ok=$true
            foreach($r in $records){
                Assert-ZHManagedTarget $r.RelativePath
                $file=Get-ZHMirrorFile $mirror $r.RelativePath
                if(-not (Test-Path -LiteralPath $file -PathType Leaf) -or (Get-ZHHash $file) -ne $r.InstalledSha256){$ok=$false;break}
            }
            if($ok){return $mirror}
        }
    }
    throw '未找到与安装记录完全一致的美化目录。请检查咖啡伴侣的 DisabledMods 备份，暂时不要删文件。'
}

# Never repair a partly deleted or modified framework. Missing shared files
# are recoverable only with a recorded handoff or a complete disabled backup.
function Test-ZHDetachedRuntime([object]$Paths,[object]$Manifest) {
    if(-not $Manifest -or $Manifest.SchemaVersion -notin @(3,4)){return $false}
    if(Test-ZHCoffeeMarker $Paths.Game){return $false}
    foreach($relative in @('winhttp.dll','doorstop_config.ini','BepInEx\core')){
        $file=Get-ZHChild $Paths.Game $relative;Assert-ZHNoLink $file
        if(Test-Path -LiteralPath $file){return $false}
    }
    if($Manifest.PSObject.Properties['Environment'] -and $Manifest.Environment -eq 'CoffeeCompanion'){return $true}
    if(Test-Path -LiteralPath $Paths.Plugin){return $false}
    return [bool](Find-ZHCoffeeMirror $Paths $Manifest)
}
