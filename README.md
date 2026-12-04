# 要塞行旅 · Fortress Trails

要塞行旅为《矮人要塞》冒险模式提供独立的 2.5D 像素客户端。由 **夜葵** 制作，开发过程中使用了 AI 辅助。

Fortress Trails is a standalone 2.5D pixel-art companion client for Dwarf Fortress Adventure Mode. Created by **夜葵** with AI assistance.

## 下载与游玩

1. 在 [0.1.2 Beta 发布页](https://github.com/CN-Xuan/fortress-trails/releases/tag/v0.1.2-beta) 下载并完整解压 Windows 客户端。
2. 安装《矮人要塞》53.17 和 DFHack 53.17-r1。进入一个冒险存档，并保持原版窗口打开。
3. 双击 `启动冒险2.5D.cmd`。如果一直等待联动，在 DFHack 控制台运行 `adventure-3d`。

左键点地移动，右键打开互动菜单，`I` 打开背包，`Tab` 打开系统菜单，`M` 打开世界地图。角色创建、存档退出和部分原版菜单在《矮人要塞》窗口完成。更多按键见 [测试版说明](BETA.md)。

## Download and play

1. Download the Windows package from the [0.1.2 Beta release](https://github.com/CN-Xuan/fortress-trails/releases/tag/v0.1.2-beta) and extract the whole archive.
2. Install Dwarf Fortress 53.17 and DFHack 53.17-r1. Load an Adventure Mode save and leave Dwarf Fortress open.
3. Double-click `启动冒险2.5D.cmd`. If the client keeps waiting, run `adventure-3d` in the DFHack console.

Left-click to move, right-click to interact, press `I` for inventory, `Tab` for the system menu, or `M` for the world map. Character creation, saving and exiting, and some menus use the original game window. The companion interface is in Simplified Chinese.

## Source and licensing

The Godot project is in `godot/`. Open it with Godot 4.7.2 and use the Windows export preset. The Lua bridge is `adventure-3d.lua`, and the local HTTP bridge uses Node.js 24.

Fortress Trails source code is licensed under [MIT](LICENSE). The bundled Godot and Node.js components have their own notices in [licenses](licenses/). Dwarf Fortress and DFHack are separate installations.
