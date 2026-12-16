# Cellar Pilot · 地下室托管

面向《以撒的结合：忏悔+》普通单人局的 Lua Mod。每局默认关闭，托管时只接管移动和射击。想自己决定开门和拿道具时，可以单独开启战斗托管。

## 使用

1. 将 [cellar_pilot](cellar_pilot) 整个目录放入游戏安装目录的 `mods`，确认入口是 `mods/cellar_pilot/main.lua`。游戏内使用无需 Python。
2. 在 Mods 菜单启用 **Cellar Pilot**，进入单人局后按 **F8** 开启托管，再按一次关闭。
3. **F7** 在 `Auto` 和 `Fight` 之间切换。`Auto` 会拾取物品、使用钥匙、探索房间并尝试下层。`Fight` 清房后交还操作，下次战斗再接管。

显示 `Manual travel` 时可以自己走动。需要手动选道具或走特殊路线时，建议先按 F8 关闭托管。显示 `Off - see log` 时，在游戏的 `log.txt` 中搜索 `[Cellar Pilot]`。

## 自动模式怎么选

策略见 [strategy.lua](cellar_pilot/strategy.lua)。下表中的优先级是托管策略，链接指向灰机 Wiki 的游戏机制说明。

| 遇到的情况 | 托管选择 |
| --- | --- |
| 红心与魂心合计不超过一颗 | 优先补血。普通红心和[混合心](https://isaac.huijiwiki.com/wiki/实体/5/10)同时可用时，先补红心，给混合心留出转成魂心的机会。 |
| 免费被动道具二选一 | 优先选[品质](https://isaac.huijiwiki.com/wiki/道具)较高的，品质相同选路径较短的。致盲诅咒下跳过道具底座。 |
| 房间分岔 | 优先可进入的[星象房和宝箱房](https://isaac.huijiwiki.com/wiki/特殊房间)。发现上锁分支且缺钥匙时，血量充足就先探索普通房找钥匙，拿到后折返。低血量时减少绕路。 |
| 上锁的箱子 | 给房门保留最后一把钥匙。[金钥匙](https://isaac.huijiwiki.com/wiki/钥匙圈)或[回形针](https://isaac.huijiwiki.com/wiki/T19)能免费开箱时可直接开。持有[充钱游戏](https://isaac.huijiwiki.com/wiki/C380)时不主动花硬币开锁。 |
| 刺箱子、拟态箱子 | 持有[扁锉](https://isaac.huijiwiki.com/wiki/T151)才主动接触。 |
| 商店、恶魔交易、主动道具 | 留给玩家处理。 |

路径规划会尝试绕开不选的物品，惯性、吸附效果和其他 Mod 仍可能造成误拾。密集弹幕、特殊攻击方式和多阶段首领可能需要手动接管。脚本不负责从菜单开局或死亡后重开。

## 后台模拟

在仓库根目录运行。需要 Python、[测试依赖](test/requirements.txt)和本机游戏的 `resources/scripts/enums.lua`。Steam 安装路径不同时，将环境变量 `ISAAC_ENUMS` 设为该文件的完整路径。

```powershell
python -m pip install -r test/requirements.txt
python test/play.py
python test/play.py check_decisions '{}'
python test/play.py simulate '{"scenario":"floor","seed":1,"sample_every":30}'
```

[MCP 服务](test/server.py) 通过标准输入输出运行，客户端会自动启动和关闭它。模拟器执行 Mod 的 Lua 回调，模拟受限的房间布局、碰撞、移动和弹道。单个场景获胜只表示完成该场景目标，不能推算实机通关率。
