# Cellar Pilot · 地下室托管

面向《以撒的结合：忏悔+》普通单人局的 Lua Mod。每局默认关闭。托管开启后可以自动战斗、拾取、使用道具和探索房间。

## 使用

1. 将 [cellar_pilot](cellar_pilot) 整个目录放入游戏安装目录的 `mods`，确认入口是 `mods/cellar_pilot/main.lua`。游戏内使用无需 Python。
2. 在 Mods 菜单启用 **Cellar Pilot**，进入单人局后按 **F8** 开启托管，再按一次关闭。
3. **F7** 在 `Auto` 和 `Fight` 之间切换。`Auto` 会拾取物品、使用钥匙、探索房间并尝试下层。`Fight` 清房后交还操作，下次战斗再接管。
4. **F6** 独立切换道具托管。出现 `+Items` 时可自动使用已支持的主动道具、卡牌、符文和已鉴定胶囊。初始开启，两个模式都生效。只想托管移动和射击时，选 `Fight` 并关闭 `+Items`。

显示 `Manual travel` 时可以自己走动。需要手动选道具或走特殊路线时，建议先按 F8 关闭托管。显示 `Off - see log` 时，在游戏的 `log.txt` 中搜索 `[Cellar Pilot]`。

## 突围和道具使用

被围时会比较不同方向的通路和落脚点。优先从缺口离开，利用受伤无敌时间或已生效的护盾穿过敌群。没有安全路线且红心与魂心合计超过一颗时，可能选择承受一次接触伤害。游魂、店主及其堕化形态不主动换血。出现 `Break out` 时正在突围，实际伤害可能超过预估。

[效果表](cellar_pilot/effects.lua)记录单个道具能产生的多种效果。[使用决策](cellar_pilot/supplies.lua)根据局面比较它们，画面和日志会显示请求的物品编号与用途。

- [蜘蛛屁股](https://isaac.huijiwiki.com/wiki/C171)和[死亡卡](https://isaac.huijiwiki.com/wiki/K14)都能造成全房伤害。能清掉同一批敌人时优先用可充能道具。打不死时再考虑减速、剩余血量和当前输出。
- 清房后有能拿到的普通红心时先捡心。持有[回声室](https://isaac.huijiwiki.com/wiki/C700)时不直接使用卡牌、符文和胶囊，仍可用适配的复制道具。
- [六面骰](https://isaac.huijiwiki.com/wiki/D6)只尝试重掷宝箱房或头目房里单个免费、非选项的低价值道具。需要充能时会优先寻找同房电池。任务道具、嗝屁猫套装、致盲诅咒和部分轮换底座会阻止自动重掷。
- 自动模式只在空槽时主动拾取支持的主动道具和口袋物品。未识别的效果、未知胶囊、金胶囊、自伤和传送物品留给玩家。不会自动切换背包栏位或按放炸弹键。

## 自动模式怎么选

策略见 [strategy.lua](cellar_pilot/strategy.lua)。下表中的优先级是托管策略，链接指向灰机 Wiki 的游戏机制说明。

| 遇到的情况 | 托管选择 |
| --- | --- |
| 红心与魂心合计不超过一颗 | 优先补血。普通红心和[混合心](https://isaac.huijiwiki.com/wiki/实体/5/10)同时可用时，先补红心，给混合心留出转成魂心的机会。 |
| 免费被动道具二选一 | 以[品质](https://isaac.huijiwiki.com/wiki/道具)为基础，考虑低血量、移速上限和已有追踪等效果。价值相同选路径较短的。致盲诅咒下跳过道具底座。 |
| 房间分岔 | 优先可进入的[星象房和宝箱房](https://isaac.huijiwiki.com/wiki/特殊房间)。发现上锁分支且缺钥匙时，血量充足就先探索普通房找钥匙，拿到后折返。低血量时减少绕路。 |
| 上锁的箱子 | 给房门保留最后一把钥匙。[金钥匙](https://isaac.huijiwiki.com/wiki/钥匙圈)或[回形针](https://isaac.huijiwiki.com/wiki/T19)能免费开箱时可直接开。持有[充钱游戏](https://isaac.huijiwiki.com/wiki/C380)时不主动花硬币开锁。 |
| 刺箱子、拟态箱子 | 持有[扁锉](https://isaac.huijiwiki.com/wiki/T151)才主动接触。 |
| 商店、恶魔交易 | 留给玩家处理。 |

路径规划会尝试绕开不选的物品，惯性、吸附效果和其他 Mod 仍可能造成误拾。密集弹幕、特殊攻击方式和多阶段首领可能需要手动接管。脚本不负责从菜单开局或死亡后重开。

## 后台模拟

在仓库根目录运行。需要 Python、[测试依赖](test/requirements.txt)和本机游戏的 `resources/scripts/enums.lua`。Steam 安装路径不同时，将环境变量 `ISAAC_ENUMS` 设为该文件的完整路径。

```powershell
python -m pip install -r test/requirements.txt
python test/play.py
python test/play.py check_decisions '{}'
python test/play.py check_supplies '{}'
python test/play.py simulate '{"scenario":"floor","seed":1,"sample_every":30}'
```

[MCP 服务](test/server.py) 通过标准输入输出运行，客户端会自动启动和关闭它。模拟器执行 Mod 的 Lua 回调，模拟受限的房间布局、碰撞、移动和弹道。单个场景获胜只表示完成该场景目标，不能推算实机通关率。
