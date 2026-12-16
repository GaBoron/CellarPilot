# Cellar Pilot · 地下室托管

面向《以撒的结合：忏悔+》单人局的 Lua Mod。每局默认关闭。托管开启后可以自动战斗、拾取、使用道具和探索房间。

## 使用

1. 将 [cellar_pilot](cellar_pilot) 整个目录放入游戏安装目录的 `mods`，确认入口是 `mods/cellar_pilot/main.lua`。游戏内使用无需 Python。
2. 在 Mods 菜单启用 **Cellar Pilot**，进入单人局后按 **F8** 开启托管，再按一次关闭。
3. **F7** 在 `Auto` 和 `Fight` 之间切换。`Auto` 会拾取物品、使用钥匙、探索房间并尝试下层。`Fight` 清房后交还操作，下次战斗再接管。
4. **F6** 切换道具托管。默认开启。出现 `+Items` 时可使用已支持的主动道具、卡牌、符文和已鉴定胶囊。在 `Auto` 下还可能主动花钱、放炸弹、献血、献祭或交易。关闭后仍会拾取免费被动道具、用钥匙和突围。只想托管移动和射击时，选 `Fight` 并关闭 `+Items`。
5. **F9** 循环切换目标路线，屏幕下方显示当前选择。在贪婪模式中自动按 `Greed` 处理。

显示 `Manual travel` 时可以自己走动。需要手动选道具或走特殊路线时，建议先按 F8 关闭托管。显示 `Off - see log` 时，在游戏的 `log.txt` 中搜索 `[Cellar Pilot]`。

## 突围和道具使用

被围时会比较不同方向的通路和落脚点。优先从缺口离开，利用受伤无敌时间或已生效的护盾穿过敌群。没有安全路线且红心与魂心合计超过一颗时，可能选择承受一次接触伤害。游魂、店主及其堕化形态不主动换血。出现 `Break out` 时正在突围，实际伤害可能超过预估。

[效果表](cellar_pilot/effects.lua)记录单个道具能产生的多种效果。[使用决策](cellar_pilot/supplies.lua)根据局面比较它们，画面和日志会显示请求的物品编号与用途。

- [蜘蛛屁股](https://isaac.huijiwiki.com/wiki/C171)和[死亡卡](https://isaac.huijiwiki.com/wiki/K14)都能造成全房伤害。能清掉同一批敌人时优先用可充能道具。打不死时再考虑减速、剩余血量和当前输出。
- 清房后有能拿到的普通红心时先捡心。持有[回声室](https://isaac.huijiwiki.com/wiki/C700)时不直接使用卡牌、符文和胶囊，仍可用适配的复制道具。
- [六面骰](https://isaac.huijiwiki.com/wiki/D6)只尝试重掷宝箱房或头目房里单个免费、非选项的低价值道具。需要充能时会优先寻找同房电池。任务道具、嗝屁猫套装、致盲诅咒和部分轮换底座会阻止自动重掷。
- 自动模式只在空槽时主动拾取支持的主动道具和口袋物品。未知胶囊、金胶囊、未支持的主动效果和手动切换背包栏位留给玩家。兽线会特意保留愚者卡回程。
- 免费底座、商店和重掷都看[游戏配置的即时收益](https://wofsauge.github.io/IsaacDocs/rep/ItemConfig_Item.html)。例如濒死时补魂心、进支线缺钥匙时给钥匙都会提高评分。复杂效果需要另写规则，尚未覆盖全部道具。

## Boss 路线

[选线逻辑](cellar_pilot/routes.lua)会根据实际出现的门、出口和任务物品做决定。选择目标不会替你解锁入口。屏幕出现 `Check …`、`Timed gate missed` 或 `Need ascent` 时，表示当前找不到下一步。日志会记录路线、楼层、房间编号、血量和停下的原因。

| F9 目标 | 行为与边界 |
| --- | --- |
| Auto | 默认优先全家福和光柱。只持有底片时优先向下。 |
| Chest / Dark | 分别优先全家福或底片，尝试前往宝箱层的 ??? 或暗室的羔羊。 |
| Mega | 优先天使房，留炸弹挑战天使拿钥匙碎片。看见超级撒但门时也会尝试已充能的爸爸的钥匙。 |
| Rush / Hush | 估算剩余时间，赶路时减少绕路。优先进入[头目车轮战](https://isaac.huijiwiki.com/wiki/头目车轮战)或死寂入口。 |
| Void | 优先虚空传送门，也会尝试经死寂前往。普通头目房的宝箱不会被当作精神错乱的通关奖励。 |
| Mother | 留钥匙和炸弹，尝试替代章节、白火、镜子、[铁轨按钮](https://isaac.huijiwiki.com/wiki/按钮)和菜刀碎片。矿车追逐、特殊门与用刀开门仍可能需要接管。 |
| Beast | 尝试炸标记骷髅、留愚者、拿照片后传送、开[奇怪的门](https://isaac.huijiwiki.com/wiki/奇怪的门)、拾取爸爸的便条和回溯。家的床与电视事件仍可能需要接管。 |
| Isaac / Satan | 跳过照片，分别优先光柱或活板门。 |
| Greed | 尝试触发竞技场波次，普通头目波结束后优先离开，不自动捐钱给贪婪机。 |

## 角色差异

[角色判定](cellar_pilot/character.lua)结合当前角色、飞行、血量和已持有的效果。店主优先用硬币回血，伯大尼考虑魂心充能，夏娃有足够魂心时保留低红心状态。莉莉丝在高压战斗中尝试朋友盒。堕化以撒满栏后保守跳过普通底座。雅各和以扫共用控制器时尝试同步移动和射击，花费由主角色发起。暂未完整实现双人分离走位、堕化该隐的配方合成及全部角色的特殊操作。

## 自动模式怎么选

策略见 [strategy.lua](cellar_pilot/strategy.lua)。下表中的优先级是托管策略，链接指向灰机 Wiki 的游戏机制说明。

| 遇到的情况 | 托管选择 |
| --- | --- |
| 红心与魂心合计不超过一颗 | 优先补血。普通红心和[混合心](https://isaac.huijiwiki.com/wiki/实体/5/10)同时可用时，先补红心，给混合心留出转成魂心的机会。 |
| 免费被动道具二选一 | 以[品质](https://isaac.huijiwiki.com/wiki/道具)为基础，考虑低血量、移速上限和已有追踪等效果。价值相同选路径较短的。致盲诅咒下跳过道具底座。 |
| 房间分岔 | 优先可进入的[星象房和宝箱房](https://isaac.huijiwiki.com/wiki/特殊房间)。发现上锁分支且缺钥匙时，血量充足就先探索普通房找钥匙，拿到后折返。低血量时减少绕路。 |
| 上锁的箱子 | 给房门保留最后一把钥匙。[金钥匙](https://isaac.huijiwiki.com/wiki/钥匙圈)或[回形针](https://isaac.huijiwiki.com/wiki/T19)能免费开箱时可直接开。持有[充钱游戏](https://isaac.huijiwiki.com/wiki/C380)时不主动花硬币开锁。 |
| 刺箱子、拟态箱子 | 持有[扁锉](https://isaac.huijiwiki.com/wiki/T151)才主动接触。 |
| [隐藏房](https://isaac.huijiwiki.com/wiki/隐藏房)、超隐、红隐 | 在标准单格房读取楼层相邻房间数据，包括小地图未揭示的信息。有剩余炸弹且能撤离才尝试开墙。到究极隐藏房只隔一个空房时尝试红钥匙或碎裂的钥匙。 |
| [诅咒房](https://isaac.huijiwiki.com/wiki/诅咒房)、[挑战房](https://isaac.huijiwiki.com/wiki/挑战房) | 估算刺门进出总伤害，飞行仍预留离开成本。挑战房要求门已开、血量和伤害足够。 |
| [献祭房](https://isaac.huijiwiki.com/wiki/献祭房) | 确认掉血再退开。普通路线最多主动尝试成功 3 次，Mega 最多 7 次。续局首层或本层曾手动进入献祭房时跳过。 |
| [乞丐与献血机](https://isaac.huijiwiki.com/wiki/可互动实体) | 根据余钱、钥匙、炸弹、红心与受伤增益挑选。每个实体每层最多主动尝试一次，付费后撤开。 |
| 商店、[恶魔房](https://isaac.huijiwiki.com/wiki/恶魔房)、[天使房](https://isaac.huijiwiki.com/wiki/天使房) | 商店优先救命、补钥匙和高价值被动。默认放弃前期首次恶魔房机会争取天使房。Dark 允许在生命有余量时购买高品质红心交易。 |

路径规划会尝试绕开不选的物品，惯性、吸附效果和其他 Mod 仍可能造成误拾。密集弹幕、特殊攻击方式和多阶段首领可能需要手动接管。脚本不负责从菜单开局或死亡后重开。

## 后台模拟

在仓库根目录运行。需要 Python、[测试依赖](test/requirements.txt)和本机游戏的 `resources/scripts/enums.lua`。Steam 安装路径不同时，将环境变量 `ISAAC_ENUMS` 设为该文件的完整路径。

```powershell
python -m pip install -r test/requirements.txt
python test/play.py
python test/play.py check_decisions '{}'
python test/play.py check_supplies '{}'
python test/play.py check_routes '{}'
python test/play.py simulate '{"scenario":"floor","seed":1,"sample_every":30}'
```

[MCP 服务](test/server.py) 通过标准输入输出运行，客户端会自动启动和关闭它。可通过环境变量 `PILOT_MODROOT` 指定已安装的 Mod 目录。模拟器执行 Mod 的 Lua 回调，模拟受限的房间布局、碰撞、移动和弹道。初始角色与路线组合检查只验证初始房间的输入。模拟种子控制测试场景的变化，不能推算实机整局通关率。
