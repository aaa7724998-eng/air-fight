# 空戰指揮官（air-fight）

小隊對小隊的自動空戰原型（目前 8 對 8）。你是「高塔」，只對小隊下令；
隊長負責分配目標、派人救援、叫傷員回家，隊長被擊落由下一位接手。
自用專案，目標機型 POCO X8 Pro Max（Android、arm64），使用 Godot 4.7.2。

- **攻擊**：小隊優先打一個敵方小隊
- **支援**：小隊去救另一個友方小隊
- **脫離**：整隊離開戰場（要按兩次）

點左上的小隊列選命令對象，再按指令、選目標，期間時間會變慢。
命令持續到完成或改令，剛下令的 20 秒有協同加成。
點選中小隊的隊員會鎖定鏡頭，拖曳畫面轉視角，點雷達展開地圖。
右上角切換視角：導播（自動換鏡位）、追尾、座艙（飛行員的頭會轉向目標、六點鐘或飛彈）。

飛行有能量概念：急轉掉速，爬升換高度，俯衝換速度，轉彎率在 330 m/s 左右最好。

機砲是真的彈道：子彈射出後方向固定，射手靠預判抓提前量，目標變向就會落空。

## 結構

| 路徑 | 內容 |
|---|---|
| `scripts/sim/` | 空戰模擬與 AI，不依賴畫面；平衡與飛行數值都在 `battle_sim.gd` 開頭 |
| `scripts/radio/radio_lines.gd` | 無線電台詞庫，檔頭有條件語法說明 |
| `scripts/radio/radio_director.gd` | 台詞的挑選、優先順序與冷卻 |
| `scripts/view/camera_rig.gd` | 導播鏡位與座艙視角 |
| `scripts/view/` | 3D 畫面、介面、雷達、合成音效 |

## 測試

```sh
godot --headless --import                      # 第一次或新增檔案後
tests/run_balance.sh 40                        # 160 場批次對戰，比較有無下令的勝率
godot --headless -s tests/gun_test.gd          # 彈道、閃避與實戰命中率
godot --headless -s tests/radio_test.gd        # 台詞缺字、條件拼字，並印出一場紀錄
godot -s tests/capture.gd -- <輸出資料夾> 7 orders   # 模擬觸控並截圖
```

## 匯出 APK

在 Godot 編輯器設定 Android SDK、Java 與 debug keystore 後：

```sh
godot --headless --export-debug Android build/air-fight.apk
```

字型為 Noto Sans TC 子集（SIL OFL 1.1，授權見 `assets/fonts/OFL.txt`）。
