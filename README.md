# 空戰指揮官（air-fight）

4 對 4 自動空戰原型。飛行員由 AI 操作，你是「高塔」，用三個指令影響戰局。
自用專案，目標機型 POCO X8 Pro Max（Android、arm64），使用 Godot 4.7.2。

- **集火**：全隊優先攻擊一架敵機 15 秒
- **掩護**：最近的兩人去救一位隊友 15 秒
- **脫離**：讓一位隊友活著離開戰場

點指令會展開戰術地圖並放慢時間，再點地圖或編隊列選目標。
沒選指令時：點隊友鎖定鏡頭、拖曳畫面轉視角、點雷達展開地圖。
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
