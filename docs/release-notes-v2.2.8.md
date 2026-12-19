## 游戏更新后提示“版本不受支持”？

先让 Steam 把《活侠传》更新到 **1.0.6001.5**（build `27412509`），再用 v2.2.8 管理器。家庭共享的玩家也按这套步骤操作，管理器只核对游戏版本和文件。

- **还留着 v2.2.1 至 v2.2.7 的完整管理器文件夹**，下[小更新包](https://github.com/jsdhwfmax/zhaohuo-natural/releases/download/v2.2.8/ZhaoHuoPortraitManager-v2.2.8-small-update.zip)就够了。解压后双击 `双击更新管理器.cmd`，选旧管理器文件夹。新版会生成在旁边，447 张图不用重下。
- **第一次装，或只剩游戏里的插件**，下[完整包](https://github.com/jsdhwfmax/zhaohuo-natural/releases/download/v2.2.8/ZhaoHuoPortraitManager-v2.2.8-win-x64.zip)，解压到游戏目录外。

退出游戏，双击新文件夹里的 `打开美化管理器.cmd`，选含 `Mortal.exe` 的游戏目录。选好外观，点“仅检查”，通过后点“应用当前角色”。

## 咖啡伴侣卸了，立绘怎么恢复？

用上面的步骤重新应用一次。咖啡伴侣留下的完整 be.789 运行库可以继续用。整套加载器都被移除时，管理器会核对原共用记录或停用备份，补装随包运行库。请保留 `DisabledMods`，也不用手动删 `winhttp.dll`。如果只剩部分组件或备份被改过，检查会停下来，请把“检测原因”和文件名发来。

本次在独立游戏副本中测试了七人立绘、原画回退和咖啡伴侣卸载后的恢复。共存测试使用[咖啡伴侣 v3.9.1 公开源码](https://github.com/kevinnie2003/LOMAssistant/tree/v3.9.1)构建的插件。没有载入剧情存档，也没有使用另一位家庭成员的账号登录。

**关于咖啡伴侣日志**  如果看到 `AutoSaveSlotPanel._currentData` 的类型转换错误，我们单独运行咖啡伴侣 3.9.1 时也能复现。报错出在它读取存档栏信息的代码里，本轮立绘测试通过。美化包没有修改咖啡伴侣的存档逻辑。

[实机测试记录](https://github.com/jsdhwfmax/zhaohuo-natural/blob/v2.2.8/verification/runtime-build27412509/compatibility-runtime.json) · [反馈问题](https://github.com/jsdhwfmax/zhaohuo-natural/issues)
