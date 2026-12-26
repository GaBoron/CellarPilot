# Cellar Pilot · 地下室托管

面向《以撒的结合：忏悔+》单人局的 Lua Mod。每局默认关闭。托管开启后可以自动战斗、拾取、使用道具和探索房间。

![忏悔+](docs/badges/repentance-plus.svg) [![使用指南](docs/badges/guide.svg)](#使用) [![Boss 路线](docs/badges/boss-routes.svg)](#boss-路线) [![托管策略](docs/badges/strategy.svg)](#自动模式怎么选) [![后台模拟](docs/badges/testing.svg)](#后台模拟)

## 使用

1. 将 [cellar_pilot](cellar_pilot) 整个目录放入游戏安装目录的 `mods`，确认入口是 `mods/cellar_pilot/main.lua`。游戏内使用无需 Python。
2. 在 Mods 菜单启用 **Cellar Pilot**，进入单人局后按 **F8** 开启托管，再按一次关闭。
3. **F7** 在 `Auto` 和 `Fight` 之间切换。`Auto` 会拾取物品、使用钥匙、探索房间并尝试下层。`Fight` 清房后交还操作，下次战斗再接管。
4. **F6** 切换道具托管。默认开启。出现 `+Items` 时可使用主动道具、卡牌、符文和胶囊。在 `Auto` 下还可能试吃未知胶囊、主动花钱、放炸弹、献血、献祭或交易。关闭后仍会拾取免费被动道具、用钥匙和突围。只想托管移动和射击时，选 `Fight` 并关闭 `+Items`。
5. **F9** 循环切换目标路线，屏幕下方显示当前选择。在贪婪模式中自动按 `Greed` 处理。
6. **F10** 切换普通商店捐款机策略。每局默认 `Save`，持有至少 30 枚硬币时可能捐款。`Spend` 允许在购买高价值道具差少量钱时炸捐款机，会消耗已存款项。`Off` 跳过这两种操作。

`Auto` 下显示 `Replan` 时仍在托管。暂时没有可达目标时，角色会停下并持续检查出口、拾取物和威胁。清房后开箱刷出敌人也会重新战斗。只有 `Fight` 模式会在清房后显示 `Manual travel` 并交还移动。想手动接管时按 F8 关闭托管。若显示 `Off - see log`，请在游戏的 `log.txt` 中搜索 `[Cellar Pilot]`。

## 突围和道具使用

被围时会比较不同方向的通路和落脚点。优先从缺口离开，利用受伤无敌时间或已生效的护盾穿过敌群。没有安全路线且红心与魂心合计超过一颗时，可能选择承受一次接触伤害。游魂、店主及其堕化形态不主动换血。出现 `Break out` 时正在突围，实际伤害可能超过预估。

[效果目录](cellar_pilot/catalog.lua)覆盖 721 件道具、188 件饰品、97 张卡牌及符文和 50 种胶囊效果。[拾取估值](cellar_pilot/valuation.lua)和[使用决策](cellar_pilot/supplies.lua)结合角色、当前装备、房间和资源判断收益。画面和日志会显示使用请求的物品编号与用途。危险效果、持续操纵和条件不明确的主动道具仍可能保留不用。

- [蜘蛛屁股](https://isaac.huijiwiki.com/wiki/C171)和[死亡卡](https://isaac.huijiwiki.com/wiki/K14)都能造成全房伤害。能清掉同一批敌人时优先用可充能道具。打不死时再考虑减速、剩余血量和当前输出。
- 清房后有能拿到的普通红心时先捡心。持有[回声室](https://isaac.huijiwiki.com/wiki/C700)时不直接使用卡牌、符文和胶囊，仍可用适配的复制道具。
- [六面骰](https://isaac.huijiwiki.com/wiki/D6)会一起评估房间里所有底座，包括二选一、恶魔交易和不值得替换骰子的主动道具。整组收益偏低时尝试重掷，商店和恶魔房还要有付得起的选项。优先保留有用的道具、任务物品和未看清的底座。缺充能时优先找同房电池，有两次充能时会先评估第一次的结果。
- 主动道具、饰品和口袋物品会与当前装备比较，明显更有用时可替换。兽线保留愚者卡回程。试吃[未知胶囊](https://isaac.huijiwiki.com/wiki/胶囊)仅限 Auto 路线前四层的普通房，要求角色有血量余量或正面转化效果。不会为试吃而读取未鉴定颜色的效果。
- 对付[寄居骷髅](https://isaac.huijiwiki.com/wiki/实体/27)会等待开盖、间歇停火并尝试预先横移。打蜘蛛巢或凹槽里的敌人时寻找能射进去的站位。蓄力攻击会等对准再松开。爆炸泪弹落点太近时，即使一直移动也可能来不及离开。

## Boss 路线

[选线逻辑](cellar_pilot/routes.lua)会根据实际出现的门、出口和任务物品做决定。选择目标不会替你解锁入口。屏幕出现 `Check …`、`Timed gate missed` 或 `Need ascent` 时，表示当前找不到下一步。日志会记录路线、楼层、房间编号、血量和停下的原因。

| F9 目标 | 行为与边界 |
| --- | --- |
| Auto | 默认优先全家福和光柱。只持有底片时优先向下。进入水二或灰坑二后，开启道具托管会尝试走镜子取刀。 |
| Chest / Dark | 分别优先全家福或底片。到大教堂或阴间后，先核对所在楼层与持有的照片，再进大宝箱转层。 |
| Mega | 优先天使房，留炸弹挑战天使拿钥匙碎片。看见超级撒但门时也会尝试已充能的爸爸的钥匙。 |
| Rush / Hush | 估算剩余时间，赶路时减少绕路。优先进入[头目车轮战](https://isaac.huijiwiki.com/wiki/头目车轮战)或死寂入口。 |
| Void | 优先虚空传送门，也会尝试经死寂前往。普通头目房的宝箱不会被当作精神错乱的通关奖励。 |
| Mother | 留钥匙和炸弹。先找到镜子再回去碰白火，能直接穿镜的角色跳过白火。从[镜像世界](https://isaac.huijiwiki.com/wiki/镜像世界)的宝箱房拿到刀柄后原路返回。矿二尝试[铁轨按钮](https://isaac.huijiwiki.com/wiki/按钮)。在陵墓二对准肉门发射任务刀，等待特殊心脏战完成再下楼。矿车追逐、特殊门和续局仍可能需要接管。 |
| Beast | 尝试炸标记骷髅、留愚者、拿照片后传送、开[奇怪的门](https://isaac.huijiwiki.com/wiki/奇怪的门)、拾取爸爸的便条和回溯。家的床与电视事件仍可能需要接管。 |
| Isaac / Satan | 跳过照片，分别优先光柱或活板门。 |
| Greed | 尝试触发竞技场波次，普通头目波结束后优先离开，不自动捐钱给贪婪机。 |

## 角色差异

[角色判定](cellar_pilot/character.lua)结合当前角色、飞行、血量和已持有的效果。店主优先用硬币回血，伯大尼考虑魂心充能，夏娃有足够魂心时保留低红心状态。莉莉丝在高压战斗中尝试朋友盒。堕化以撒满栏后保守跳过普通底座。雅各和以扫共用控制器时尝试同步移动和射击，花费由主角色发起。暂未完整实现双人分离走位、堕化该隐的配方合成及全部角色的特殊操作。

[堕化遗骸](https://isaac.huijiwiki.com/wiki/堕化遗骸)用灵魂的位置走位，尝试投掷和回收骨架。双实体角色需共用控制器，多人游戏会停用托管。

## 自动模式怎么选

策略见 [strategy.lua](cellar_pilot/strategy.lua)。下表中的优先级是托管策略，链接指向游戏机制说明。

| 遇到的情况 | 托管选择 |
| --- | --- |
| 红心与魂心合计不超过一颗 | 优先补血。普通红心和[混合心](https://isaac.huijiwiki.com/wiki/实体/5/10)同时可用时，先补红心，给混合心留出转成魂心的机会。 |
| 免费被动道具二选一 | 以[品质](https://isaac.huijiwiki.com/wiki/道具)为基础，考虑低血量、移速上限和已有追踪等效果。价值相同选路径较短的。致盲诅咒下跳过道具底座。 |
| 房间分岔 | 优先可进入的[星象房和宝箱房](https://isaac.huijiwiki.com/wiki/特殊房间)。发现上锁分支且缺钥匙时，血量充足就先探索普通房找钥匙，拿到后折返。低血量时减少绕路。 |
| [上锁的箱子和石箱子](https://bindingofisaacrebirth.wiki.gg/wiki/Chests) | 金箱子和旧箱子优先用多余钥匙或免费开锁效果。进过宝箱房或到了后期，可以花最后一把钥匙，仍会为水线留钥匙。石箱子需要有多余炸弹和撤离空间。 |
| 刺箱子、拟态箱子 | 持有[扁锉](https://isaac.huijiwiki.com/wiki/T151)才主动接触。 |
| [隐藏房](https://isaac.huijiwiki.com/wiki/隐藏房)、超隐、红隐 | 在标准单格房读取楼层相邻房间数据，包括小地图未揭示的信息。有剩余炸弹且能撤离才尝试开墙。到究极隐藏房只隔一个空房时尝试红钥匙或碎裂的钥匙。 |
| [诅咒房](https://isaac.huijiwiki.com/wiki/诅咒房)、[挑战房](https://isaac.huijiwiki.com/wiki/挑战房) | 优先利用相邻隐藏房进出，搜完就沿免费通道返回，不把已探索的刺房当作通往别处的捷径。普通挑战房尝试补血，头目挑战房只在有即时回血手段且满足血量和伤害条件时尝试一次半心支付。 |
| 火堆、便便和岩石 | 评估通路与奖励，清障或炸标记石。在有镜子的房间跳过放弹。放弹前先减速并检查退路，放弹后根据炸弹实际位置调整撤离方向。 |
| [献祭房](https://isaac.huijiwiki.com/wiki/献祭房) | 结合当前献祭次数、减伤和可用回血，通常预留两颗心。争取第 6、7 次奖励，需要钥匙碎片时考虑第 9、11 次，需要资源时考虑第 10 次。不会只为第 8 次的炸弹冒险，也不会主动踩第 12 次。 |
| [赌博房](https://bindingofisaacrebirth.wiki.gg/wiki/Arcade) | 有一枚硬币即可考虑开门，进门后单独评估各台机器。赶路时跳过。 |
| [乞丐与献血机](https://isaac.huijiwiki.com/wiki/可互动实体) | 根据余钱、钥匙、炸弹、红心与受伤增益挑选。每个实体每层最多主动尝试一次，付费后撤开。 |
| 商店、[恶魔房](https://isaac.huijiwiki.com/wiki/恶魔房)、[天使房](https://isaac.huijiwiki.com/wiki/天使房) | 商店优先救命、补钥匙和高价值被动。Auto 血量充足就会进恶魔房查看，Dark 和 Satan 优先进去。是否交易还要看售价、道具收益和剩余生命。Mega 缺钥匙碎片时保留天使房机会。 |

路径规划会尝试绕开不选的物品，惯性、吸附效果和其他 Mod 仍可能造成误拾。密集弹幕、特殊攻击方式和多阶段首领可能需要手动接管。脚本不负责从菜单开局或死亡后重开。

## 后台模拟

在仓库根目录运行。需要 Python、[测试依赖](test/requirements.txt)和本机游戏的 `resources/scripts/enums.lua`。Steam 安装路径不同时，将环境变量 `ISAAC_ENUMS` 设为该文件的完整路径。

完整回归和角色矩阵默认读取[固定版本的社区全成就档](https://github.com/Zamiell/isaac-save-installer/blob/3a3f073c443138cca3ae24344176d3d2f0b1b601/saves/Repentance%2B/persistentgamedata.dat)。下载该文件并单独保存为 `~/.cellarpilot/rep-plus-dead-god.dat`，不要放进游戏或 Steam 存档目录。[校验脚本](test/save_fixture.py)检查文件哈希和 641 项解锁。离线测试可用 `PILOT_TEST_SAVE` 指向同名同内容的副本。单独运行 `check_decisions` 等普通场景无需存档。

```powershell
python -m pip install -r test/requirements.txt
python test/play.py
python test/play.py check_decisions '{}'
python test/play.py check_supplies '{}'
python test/play.py check_routes '{}'
python test/play.py inventory_matrix '{}'
python test/play.py switch_matrix '{"seed":166296294,"count":374}'
python test/play.py route_matrix '{"seed":166296294,"count":374}'
python test/play.py simulate '{"scenario":"floor","seed":1,"sample_every":30}'
```

[MCP 服务](test/server.py) 通过标准输入输出运行，客户端会自动启动和关闭它。可通过环境变量 `PILOT_MODROOT` 指定已安装的 Mod 目录。模拟器执行 Mod 的 Lua 回调，模拟受限的房间布局、碰撞、移动和弹道。初始角色与路线组合检查只验证初始房间的输入。模拟种子控制测试场景的变化，不能推算实机整局通关率。

其中 `inventory_matrix` 用统一品质、库存和血量对比 34 个角色的免费拾取、空房和高压战斗决策。`switch_matrix` 检查不同角色和路线在四开关房的移动，炮台保留实体但不模拟发射。

`route_matrix` 在同一局内连续检查多个清房后的岔路。只有实际移动碰到入口、拾取物或发出相应按键才能推进。结果的 `path` 列记录经过的节点，`error` 列记录误触或超时。场景会提供已打开的分支门、任务物品和已清理的房间，跳过中间楼层、战斗和部分开门条件。

`benchmark`、`switch_matrix` 和 `route_matrix` 根据可用逻辑处理器数量并行运行，最多同时使用 24 个独立的 Lua 环境。结果保留原队列顺序。模拟结果不计入实机胜场。

### Windows 引擎测试

[实机驱动](test/windows_lab.py)需要 REPENTOGON、`psutil` 和 `pywin32`，并要求安装目录中的 Lua 文件与源码相同。游戏和启动器须先关闭，期间不要同时开游戏。不可见桌面只隔离窗口和输入，同一 Windows 账户下的实例共用存档、配置和日志，因此驱动一次只运行一个游戏进程。仅在 Steam 已运行时允许开局，期间 Steam 可能显示游戏中。

驱动会拒绝覆盖已有本地存档，并要求取消设置 `PILOT_TEST_SAVE`。它先备份原文件，临时关闭云存档、失焦暂停和声音，再把校验过的全成就档复制到原版游戏的临时本地 1 号槽。由 REPENTOGON 导入当前引擎支持的解锁项。选档确认只发给不可见桌面上本次启动的游戏窗口。Steam 存档仅用于前后比对。结束后恢复原文件并校验。遇到异常中断时，先检查日志旁的 `.rollback.zip` 和配置恢复情况。

```powershell
python test/windows_lab.py --allow-local-copy --seed 166296294 --first 0 --count 1 --updates 72 --seconds 600 --log "$env:TEMP\pilot-run.log"
python test/native.py "$env:TEMP\pilot-run.log" --seed 166296294 --csv "$env:TEMP\pilot-routes.csv"
```

每次运行需指定新的日志文件。队列有 34 个角色和 11 条路线，每组独立种子。前 34 局每个角色各一局。`--first` 从 0 开始，`--updates` 控制每次渲染额外推进的逻辑帧数。驱动要求选中 1 号槽，在开局前后核对 51 项解锁标记。缺少选档或全成就档验证记录的旧日志只能用于诊断。将 `PILOT_ENGINE_LOG` 指向日志可让 MCP 的 `engine_report` 读取进度。

跑完整队列时设置 `--first 0 --count 374`，并给 `--seconds` 留出整批运行时间。加上 `--resume-on-exit` 后，如果游戏进程意外退出，驱动会先完成恢复和存档比对，再从中断的种子重新开局。相同位置连续中断最多重试两次。校验失败、超时或手动结束驱动后不会自动恢复运行。

计胜还需同一房间、楼层和帧的 `final` 记录。驱动检查最终形态死亡或游戏完成事件，头目车轮战检查完成标志。通常要求连续 3 帧清房，超级撒但和祸兽也接受已确认目标后直接进入结局。旧日志缺少终点记录时无法核验胜利。

### 复测实机日志

托管期间，`log.txt` 的 `[PilotTrace]` 记录每帧的托管输入和每 90 帧的位置、生命、房间校验值。请在下一次启动游戏前保留原日志。复测时将 `PILOT_REFERENCE_LOG` 指向原日志，`PILOT_ENGINE_LOG` 指向新的输出路径。两条命令都使用原日志 `RNG Start Seed` 括号内的数字种子。

```powershell
python test/windows_lab.py --allow-local-copy --reference-log "$env:PILOT_REFERENCE_LOG" --seed 3310541045 --first 0 --count 1 --updates 72 --seconds 600 --log "$env:PILOT_ENGINE_LOG"
python test/play.py compare_inputs '{"seed":3310541045}'
```

复测选择该种子的第一段有效托管记录，按原角色、困难或贪婪困难难度和路线开局，在相同逻辑帧启用托管。驱动会核对起始主动道具，随后由当前版本重新决策。反复快速往返两间清空房时，日志会标记 `loop`。复测不计入路线胜场。

比对会报告起点不同、首个输入分歧或轨迹校验值分歧。无法还原开启托管前的手动操作、其他 Mod 的状态或原存档的全部差异。校验相符仅说明已记录的输入和采样状态一致。实机报告分列使用请求和游戏使用回调，未记录回调时无法确认消耗品是否生效。

[目录生成器](test/catalog.py)从本地安装的 [External Item Descriptions](https://steamcommunity.com/sharedfiles/filedetails/?id=836319872) 英文描述提取效果标签。运行 `python test/catalog.py` 核对目录，加 `--write` 重新生成。游玩时无需安装该依赖。
