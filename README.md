# 空戰指揮官（air-fight）

你是「高塔」：在架空世界裡選一個國家，看敵情決定打哪裡、派哪一隊做什麼。
每個省份要攻破好幾個階段才拿得下來，其他國家也會互相攻伐、來搶你的地。飛行和戰鬥都由小隊自己處理。
自用專案，目標機型 POCO X8 Pro Max（Android、arm64），使用 Godot 4.7.2。

一回合是一週：進攻一個相鄰的敵國省份，或整備一次多拿收入；之後各國行動。控制 28 個省份就稱霸。
普通省份 3 階段、首都 6 階段，每階段換戰場；六週沒進攻，守方會收復一階段。攻下首都，接壤的省份各讓出一個階段。被打下來的飛機要花錢補，缺額的小隊不能出擊。自動存檔。

開局只有「ACE 隊」的燕子一架飛機（沉默寡言，隊友問話才答「是」或「不是」）：不會被擊落，動作和一般戰機一樣先滾再拉，但轉得更緊、不掉速，飛彈邊打邊補。燕子的座機是世界唯一的空優機「夜燕」，速度、載彈、鎖定都是第一。
四人開局就到齊，可以花錢招募其他小隊；他們會被擊落，能力也不如 ACE 隊。防衛戰有「防線」：沒被纏住的敵機會一直打它，歸零就失守，
所以 ACE 隊雖然不死，還是可能輸。你的領土越多，各國越常反攻。

玩家是專門指揮精英空軍的特任指揮官，戰場上另有不歸你直接指揮的正規軍（`Fighter.npc`，不算進勝負）。
大地圖點我方省份可以部署：預備隊增援陸海空軍、每週調動 3 次、讓精英小隊移防（每隊一週一次）。
精英只能在航程內出擊（一般 2 個省份、ACE 3 個），被攻擊時趕不到就只能靠守軍。
陸軍：防線更堅固、推進時戰車更多；海軍：先砲擊沿海目標、擋掉登陸艇；空軍：派出正規戰機助戰。

戰鬥中右下角可以呼叫空中支援：轟炸（三架轟炸機從戰場外飛來，會被防空和敵機攔截，要先清防空或護送）或飛彈齊射（5 秒後打敵機）。每場 1 次，預警機每級多 1 次。
ACE 隊到齊後可以招募預警機「天眼」（三級）：提升全隊技術、閃避和飛彈射程，並在無線電報告誰被咬住。

敵軍有指揮官，每隔幾秒重新分派各隊：攔截攻擊隊、圍攻最弱的小隊、守備基地、打轟炸機與空中戰艦、殘隊後撤重整。右側編隊列會顯示他們的意圖。
進攻分階段：摧毀目標後，機場、港口、軌道砲和飛彈基地還要掩護空降部隊進佔；地面推進有三道防線。畫面上方有進度條。
簡報可能寫錯（可信度 62%，預警機每級 +12%），戰鬥中也可能出現伏兵、隱藏防空、敵方空中戰艦、友軍來援、通訊干擾。
擊落與摧毀都有獎金，敵國會累積耗損，補充變慢、飛行員變嫩。暫停選單可以調戰場規模與開關音樂。

格拉姆是空軍強國，王牌部隊 SHADOW 四個連號一隊（22~25、34~37、101~104……），編號越小越強。實力排名是 ACE1 燕子第一、
SHADOW 22 第二、其他 ACE 隊員在後。22 能把 ACE 逼退（暫時轉不動、開不了火），但打得下來。整隊被打光就從戰役除名。自己選格拉姆時，SHADOW 會叛逃到伏洛斯。

- **牽制敵機**：帶滿空對空飛彈去纏住敵機，被纏住的敵機沒空攔截攻擊隊
- **攻擊機場**：帶對地飛彈，摧毀跑道、機庫、塔台、油庫就算成功；跑道一毀敵方增援就上不來
- **護航**：守在攻擊隊旁邊，優先趕走盯上他們的敵機
- **留守 / 撤退**：不出擊，或中途整隊離開（要按兩次）

出擊前的預估成功率和損失，是用大量模擬擬合出來的（`mission.gd` 的 FIT / LOSS）。
戰鬥中可以隨時改派：點左上的小隊，再點右下的任務。掛載在出擊前就決定了。
點選中小隊的隊員會鎖定鏡頭，拖曳畫面轉視角，點雷達展開地圖。
右上角切換視角：導播（自動換鏡位）、追尾、座艙（飛行員的頭會轉向目標、六點鐘或飛彈）。

飛行有能量概念：急轉掉速，爬升換高度，俯衝換速度，轉彎率在 330 m/s 左右最好。

飛機先滾轉再拉桿，會做急轉、剪刀、桶滾、減速翻滾、破 S、英麥曼。飛彈追直飛的目標幾乎必中，
靠近後來不及修正，所以抓準時機急轉就甩得掉；技術差的飛行員容易閃太晚。每架有 3 組熱焰彈，自動施放。
座艙視角有抬頭顯示器（`pilot_hud.gd`）。

機砲是真的彈道：子彈射出後方向固定，射手靠預判抓提前量，目標變向就會落空。

## 戰場

每個省份有固定的地形和戰鬥類型，寫在 `theater.gd` 的 PLACES，單位配置在同檔的 `layout`。
地形：群島、外海、海灣、平原、山地、谷地、台地、火山口湖。
進攻：攻擊機場、襲擊港口、艦隊決戰、地面推進、攔截車隊、軌道砲陣地、洲際飛彈基地。
防守：空襲、反登陸、阻擋裝甲部隊、無人機蜂群（前四週只有空襲）。
單位的血量、武器、速度在 `ground.gd` 的 TYPES，模型在 `unit_mesh.gd`。

## 結構

| 路徑 | 內容 |
|---|---|
| `scripts/sim/` | 空戰模擬與 AI，不依賴畫面；平衡與飛行數值都在 `battle_sim.gd` 開頭 |
| `scripts/campaign/campaign.gd` | 戰役規則：國家、收入、各國行動、存檔；難度數值在開頭 |
| `scripts/campaign/theater.gd` | 各省戰場：地形、戰鬥類型、單位配置 |
| `scripts/campaign/map_screen.gd` | 世界地圖畫面 |
| `tools/make_world.py` | 產生地圖圖檔與 `world_data.gd`（省份、鄰接）；改地圖後重跑 |
| `scripts/radio/radio_lines.gd` | 無線電台詞庫，檔頭有條件語法說明 |
| `scripts/radio/ace_lines.gd` | ACE 隊的專屬台詞，以及隊友問燕子的話 |
| `scripts/radio/war_lines.gd` | 戰局台詞：敵軍指揮官、地面、艦隊、友軍、突發狀況 |
| `tools/make_music.py` | 合成背景音樂（原創），輸出到 `assets/music/` |
| `scripts/radio/enemy_lines.gd` | 敵方公頻喊話：一般敵機、SHADOW、SHADOW 22 三種聲音 |
| `scripts/radio/radio_director.gd` | 台詞的挑選、優先順序與冷卻 |
| `scripts/view/camera_rig.gd` | 導播鏡位與座艙視角 |
| `scripts/view/` | 3D 畫面、介面、雷達、合成音效 |

## 測試

```sh
godot --headless --import                      # 第一次或新增檔案後
tests/run_campaign.sh 45                       # 180 場隨機任務，比較預估與實際，並重新擬合係數
tests/run_campaign.sh 6 1,1,2                  # 固定分配（1 牽制 2 打機場 3 護航 0 留守）
DEFEND=1 tests/run_campaign.sh 25                # 防衛戰的擬合
godot --headless -s tests/world_test.gd -- 16  # 戰役規則與難度（機器人玩家）
godot --headless -s tests/ace_test.gd          # ACE 隊的能力、歸隊與招募
godot --headless -s tests/scale_test.gd        # 大規模戰鬥的運算量
godot --headless -s tests/flight_test.gd       # 燕子飛起來像不像飛機
godot --headless -s tests/ground_test.gd -- 0 3  # 每個省份的戰場（分 3 份，跑第 0 份）
godot -s tests/place_shot.gd -- <輸出資料夾> 16,18,20  # 各省戰場截圖
godot --headless -s tests/gun_test.gd          # 彈道、閃避與實戰命中率
godot --headless -s tests/radio_test.gd        # 台詞缺字、條件拼字，並印出一場紀錄
godot -s tests/capture.gd -- <輸出資料夾> 7 world    # orders、cams、crowd、full 也可以； 模擬觸控並截圖
```

## 一對一測試場

`duel.tscn` 是獨立的測試 App（匯出設定 `Duel`，可與正式版並存），用來檢查飛行動作與鏡頭。
慣性版（`Fighter.inert`）把機頭和航跡分開：有攻角、過失速機動（眼鏡蛇、庫爾比特、J 轉彎），
能量也有限，會越打越低。編號相同就會重現同一場；`BattleSim.new_chase` 開啟新版追擊、機頭攻角與過肩鏡位。

```sh
godot res://duel.tscn
godot -s tests/duel_capture.gd -- <輸出資料夾> 3
godot --headless --export-debug Duel build/air-fight-duel.apk
```

## 跑分

`bench.tscn` 是獨立的 App（匯出設定 `Bench`，可與正式版並存）。自動跑四個固定戰場，再停在同一畫面逐項關閉效果，
看時間花在哪裡；另有五分鐘耐久測試看發熱降速。1000 分 = 每個畫面剛好在 1/60 秒內算完。
改版後把 `bench.gd` 的 `GAME` 一起改，分數才好對照。

```sh
godot -s tests/bench_test.gd -- <輸出資料夾>                     # 縮短版自動檢查
godot --headless --export-debug Bench build/air-fight-bench.apk
```

## 匯出 APK

在 Godot 編輯器設定 Android SDK、Java 與 debug keystore 後：

```sh
godot --headless --export-debug Android build/air-fight.apk
```

字型為 Noto Sans TC 子集（SIL OFL 1.1，授權見 `assets/fonts/OFL.txt`）。
