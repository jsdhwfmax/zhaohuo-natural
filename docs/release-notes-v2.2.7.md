## 和咖啡伴侣一起用

之前装好自然版，再装咖啡伴侣，有人会遇到立绘消失，旧管理器还提示“未知 winhttp.dll”或“受管文件被修改”。v2.2.7 可以识别这套运行库，直接共用，不用手动删 DLL。

1. **留着 v2.2.1 至 v2.2.6 的完整管理器**，下载 [小更新包](https://github.com/jsdhwfmax/zhaohuo-natural/releases/download/v2.2.7/ZhaoHuoPortraitManager-v2.2.7-small-update.zip)。解压后双击 `双击更新管理器.cmd`，选旧管理器文件夹。新版会生成在旁边，447 张图不用重下。
2. **第一次装或旧文件夹没了**，下载 [完整包](https://github.com/jsdhwfmax/zhaohuo-natural/releases/download/v2.2.7/ZhaoHuoPortraitManager-v2.2.7-win-x64.zip)，解压到游戏目录外。
3. 退出游戏，打开新版管理器，选含 `Mortal.exe` 的文件夹。选好外观，点“仅检查”，通过后点“应用当前角色”。以后安装咖啡伴侣时，别在停用列表里勾选 `ZhaoHuoNatural`。

如果美化目录已经被移到 `DisabledMods`，管理器会核对原安装记录，只恢复校验一致的文件，保留停用备份。单独卸载美化包会留下咖啡伴侣和共用运行库。

### 测试范围

在 Steam 版 1.0.6001.2（build `26844506`）的独立副本中，用[咖啡伴侣 v3.8.3 公开源码](https://github.com/kevinnie2003/LOMAssistant/tree/v3.8.3)编译插件，配合 BepInEx 6 Mono be.789 测试。两种安装顺序下，赵活自然版 47 张立绘和两处头像都通过实机检查。随时存档补丁已加载，未实际读写剧情存档，也未运行第三方安装器。其他运行库或改过的配置仍可能需要单独核对。

[实机测试记录](https://github.com/jsdhwfmax/zhaohuo-natural/blob/v2.2.7/verification/coffee-runtime-v2.2.7.json) · [反馈问题](https://github.com/jsdhwfmax/zhaohuo-natural/issues)
