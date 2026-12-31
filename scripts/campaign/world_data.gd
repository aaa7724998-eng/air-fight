class_name WorldData
extends RefCounted
## 由 tools/make_world.py 產生，請勿手改。

const SIZE := Vector2i(1120, 720)
## 名稱、原屬國、標籤位置、產值、氣候（0 溫帶 1 沙漠 2 寒帶）、是否首都、地標、相鄰省份
const PROVINCES := [
	{"name": "曙光市", "nation": 0, "pos": Vector2(153, 334), "value": 5, "climate": 0, "capital": true, "landmark": "", "near": [1, 2, 3, 7]},
	{"name": "西風岬", "nation": 0, "pos": Vector2(84, 264), "value": 2, "climate": 0, "capital": false, "landmark": "", "near": [0, 7]},
	{"name": "長穗平原", "nation": 0, "pos": Vector2(144, 419), "value": 3, "climate": 0, "capital": false, "landmark": "", "near": [0, 3, 4, 5]},
	{"name": "鹽湖台地", "nation": 0, "pos": Vector2(265, 336), "value": 2, "climate": 1, "capital": false, "landmark": "", "near": [0, 2, 5, 9]},
	{"name": "南灣", "nation": 0, "pos": Vector2(248, 518), "value": 3, "climate": 0, "capital": false, "landmark": "", "near": [2, 5, 27]},
	{"name": "鐵杉林", "nation": 0, "pos": Vector2(251, 453), "value": 2, "climate": 0, "capital": false, "landmark": "", "near": [2, 3, 4, 29]},
	{"name": "格拉姆堡", "nation": 1, "pos": Vector2(372, 101), "value": 5, "climate": 2, "capital": true, "landmark": "", "near": [7, 8, 9, 11]},
	{"name": "霜冠山", "nation": 1, "pos": Vector2(238, 103), "value": 2, "climate": 2, "capital": false, "landmark": "", "near": [0, 1, 6, 9]},
	{"name": "黑水谷", "nation": 1, "pos": Vector2(458, 179), "value": 3, "climate": 0, "capital": false, "landmark": "", "near": [6, 9, 18]},
	{"name": "灰石要塞", "nation": 1, "pos": Vector2(326, 180), "value": 3, "climate": 0, "capital": false, "landmark": "要塞", "near": [3, 6, 7, 8]},
	{"name": "沃洛格", "nation": 2, "pos": Vector2(933, 192), "value": 6, "climate": 2, "capital": true, "landmark": "", "near": [11, 12, 13, 15, 16]},
	{"name": "永凍灣", "nation": 2, "pos": Vector2(815, 81), "value": 2, "climate": 2, "capital": false, "landmark": "", "near": [6, 10, 12, 15]},
	{"name": "白樺原", "nation": 2, "pos": Vector2(1019, 127), "value": 2, "climate": 2, "capital": false, "landmark": "", "near": [10, 11, 16]},
	{"name": "鋼都", "nation": 2, "pos": Vector2(888, 326), "value": 4, "climate": 0, "capital": false, "landmark": "", "near": [10, 14, 15, 19]},
	{"name": "紅土高原", "nation": 2, "pos": Vector2(1020, 363), "value": 2, "climate": 1, "capital": false, "landmark": "", "near": [13, 16, 22, 24]},
	{"name": "星落湖", "nation": 2, "pos": Vector2(837, 193), "value": 3, "climate": 0, "capital": false, "landmark": "", "near": [10, 11, 13, 17, 18]},
	{"name": "東門港", "nation": 2, "pos": Vector2(1026, 266), "value": 3, "climate": 0, "capital": false, "landmark": "", "near": [10, 12, 14]},
	{"name": "薩維亞城", "nation": 3, "pos": Vector2(682, 333), "value": 4, "climate": 0, "capital": true, "landmark": "", "near": [15, 18, 19, 20, 21]},
	{"name": "內海岸", "nation": 3, "pos": Vector2(587, 263), "value": 2, "climate": 0, "capital": false, "landmark": "", "near": [8, 15, 17]},
	{"name": "葡萄谷", "nation": 3, "pos": Vector2(770, 411), "value": 3, "climate": 0, "capital": false, "landmark": "", "near": [13, 17, 21, 25]},
	{"name": "灰橋", "nation": 3, "pos": Vector2(617, 415), "value": 2, "climate": 0, "capital": false, "landmark": "", "near": [17, 21, 29]},
	{"name": "沙冠", "nation": 3, "pos": Vector2(705, 455), "value": 2, "climate": 1, "capital": false, "landmark": "", "near": [17, 19, 20, 28]},
	{"name": "艾斯塔", "nation": 4, "pos": Vector2(941, 570), "value": 4, "climate": 0, "capital": true, "landmark": "", "near": [14, 23, 24, 25]},
	{"name": "風車島", "nation": 4, "pos": Vector2(801, 617), "value": 2, "climate": 0, "capital": false, "landmark": "", "near": [22, 25, 28]},
	{"name": "珊瑚角", "nation": 4, "pos": Vector2(1028, 632), "value": 2, "climate": 1, "capital": false, "landmark": "", "near": [14, 22]},
	{"name": "霧島", "nation": 4, "pos": Vector2(838, 481), "value": 2, "climate": 0, "capital": false, "landmark": "", "near": [19, 22, 23]},
	{"name": "拉岡港", "nation": 5, "pos": Vector2(474, 556), "value": 3, "climate": 0, "capital": true, "landmark": "", "near": [27, 28, 29]},
	{"name": "三姊妹島", "nation": 5, "pos": Vector2(377, 626), "value": 1, "climate": 0, "capital": false, "landmark": "", "near": [4, 26]},
	{"name": "長矛礁", "nation": 5, "pos": Vector2(562, 630), "value": 2, "climate": 0, "capital": false, "landmark": "砲台", "near": [21, 23, 26]},
	{"name": "北礁", "nation": 5, "pos": Vector2(457, 472), "value": 2, "climate": 0, "capital": false, "landmark": "", "near": [5, 20, 26]},
]
## 隔海相鄰的省份，地圖上畫航線
const SEA_LINKS := [[1, 7], [4, 27], [5, 29], [6, 11], [8, 18], [14, 22], [14, 24], [15, 18], [19, 25], [20, 29], [21, 28], [22, 24], [23, 28], [26, 28], [26, 29]]
