# Localization glossary

The game ships in English, Japanese and Traditional Chinese. Every PR that
adds or changes player-facing text adds its Japanese and Traditional Chinese
in the same PR (`app_en.arb`, `app_ja.arb`, `app_zh.arb`); the parity test in
`test/widget/l10n_test.dart` fails the build when a key is missing, empty,
uses different placeholders, or leaves stray Latin letters in a translation.
Add any new term to the matching table below so the three languages keep
using one word for one thing.

Stays English everywhere: the LAST HEARTH wordmark and app name (they are not
in the ARB files), rank letters S-E, "LV" / "Lv" and "HP". The parity test
allows no other run of two or more Latin letters in a translation.
Numbers keep today's grouping (1,953). Short names in docks are the given
name. Japanese character bios use the plain form; every other Japanese
description uses です・ます.

Each table lists the English source, the Japanese and the Traditional Chinese
exactly as shipped in the ARB files; where a game concept has two lengths
(a name and a map label) both are shown with " / ".

## Terms

Chinese medal names already end in 章 (銀章), so "{medal} medal" is just "{medal}" there; Japanese spells out メダル. The Japanese Codex shows gold as `{amount}G`.

| English | 日本語 | 繁體中文 |
| --- | --- | --- |
| Camp Orion | オリオン野営地 | 獵戶營地 |
| The Hearth | 炉の火 | 爐火 |
| Orion Hearth (not used yet) | オリオン炉心 | 獵戶爐心 |
| The Frostbitten | 霜憑き | 霜噬者 |
| The Watch | 見張り隊 | 守望隊 |
| Scrip | スクリップ | 營券 |
| Signal Flare | 信号弾 | 信號彈 |
| Guaranteed (new recruit) | 確定 | 保證 |
| Gold (in battle) | ゴールド | 金幣 |
| Squad | 編成 | 小隊 |
| Member (a deployed or squad character) | 仲間 | 成員 |
| Deploy (a member) | 配置 | 部署 |
| Deploy (the stage button) | 出撃 | 出擊 |
| Upgrade (in battle) | 強化 | 強化 |
| Level up (permanent, costs Scrip) | レベルアップ | 升級 |
| Recall | 撤収 | 召回 |
| Rank (S-E) | ランク | 評級 |
| Tier | ティア | 階（第 N 階） |
| Level | レベル / Lv | 等級 / Lv |
| Routes | ルート | 路線 |
| Patrol Map | 巡回マップ | 巡邏地圖 |
| Fit (board camera, resets the zoomed board to fit) | 全体表示 | 顯示全部 |
| Mission | 任務 | 任務 |
| Stage | ステージ | 關卡 |
| Main (stage) | メイン | 主線 |
| Optional / Side (stage) | サブ | 支線 |
| Wave | ウェーブ | 波次 |
| Build (phase) | 準備 | 整備 |
| Scanner (next-wave preview) | スキャナー | 掃描器 |
| Boss | ボス | 首領 |
| Hostiles | 敵 | 敵人 |
| Endless | エンドレス | 無盡模式 |
| Camp | キャンプ | 營地 |
| Codex | 図鑑 | 圖鑑 |
| Field Manual (Codex kicker) | 野外手引き | 戰地手冊 |
| Medal | メダル | 獎章 |
| Blueprint | 設計図 | 藍圖 |
| Module / Field Module | モジュール / フィールドモジュール | 模組 / 戰地模組 |
| Signature skill | 固有スキル | 專屬技能 |
| Challenge Badge | チャレンジバッジ | 挑戰徽章 |
| Hearth health | 炉の火のHP | 爐火生命 |
| No leaks | 侵入ゼロ | 零漏網 |
| Replay | リプレイ / 再挑戦 | 重玩 |
| Replay (animation preview) | リプレイ | 重播 |
| Salvage (briefing reward row) | 戦利品 | 戰利品 |
| Wave clear bonus | クリアボーナス | 清場獎勵 |

## Characters

Short names (docks, toasts) are the given name: Hikari 光, Jin 迅, Akane 茜, Ren 蓮, Elena エレナ / 艾蓮娜, Shiori 栞, Rin 凛 / 凜, Kaito 海斗, Sayo 紗夜, Tetsuo 鉄雄 / 鐵雄, Haruto 陽翔, Mio 澪.

| English | 日本語 | 繁體中文 |
| --- | --- | --- |
| Hikari Amatsu, Dawnbringer | 天都 光「暁の担い手」 | 天都光「破曉者」 |
| Jin Kamishiro, the Thawed One | 神代 迅「融けし者」 | 神代迅「解凍者」 |
| Akane Hinomori | 火ノ森 茜 | 火之森茜 |
| Ren Kurosawa | 黒沢 蓮 | 黑澤蓮 |
| Elena Volkova | エレナ・ヴォルコワ | 艾蓮娜·沃爾科娃 |
| Dr. Shiori Kusanagi | 草薙 栞 博士 | 草薙栞博士 |
| Rin Fuyutsuki | 冬月 凛 | 冬月凜 |
| Kaito Narumi | 鳴海 海斗 | 鳴海海斗 |
| Sayo Kitami | 北見 紗夜 | 北見紗夜 |
| Tetsuo Kanda | 神田 鉄雄 | 神田鐵雄 |
| Haruto Sakaki | 榊 陽翔 | 榊陽翔 |
| Mio Tachibana | 橘 澪 | 橘澪 |

## Character roles

| English | 日本語 | 繁體中文 |
| --- | --- | --- |
| Prism laser vanguard | プリズムレーザーの前衛 | 稜鏡雷射先鋒 |
| Deep-freeze controller | 深凍の制圧役 | 深凍控場手 |
| Siege rocket bombardier | 攻城ロケットの砲手 | 攻城火箭轟炸手 |
| Gravity field anchor | 重力場の要 | 重力場核心 |
| Anti-armor railgunner | 対装甲レールガン手 | 反裝甲軌道砲手 |
| Nanite corrosion specialist | ナノ腐食の専門家 | 奈米腐蝕專家 |
| Frostbite skirmisher | 凍傷の遊撃手 | 凍傷游擊手 |
| Storm chain gunner | 雷嵐の連鎖砲手 | 風暴連鎖砲手 |
| Piercing railgunner | 貫通レールガン手 | 穿透軌道砲手 |
| Drone bay handler | ドローンベイの管理者 | 無人機庫操作員 |
| Pulse laser gunner | パルスレーザー砲手 | 脈衝雷射槍手 |
| Cluster rocket rocketeer | クラスターロケット砲手 | 集束火箭炮手 |

## Signature skills

| English | 日本語 | 繁體中文 |
| --- | --- | --- |
| Dawnbreak | 暁光 | 破曉 |
| Absolute Zero | 絶対零度 | 絕對零度 |
| Hearthfire | 炉火 | 爐焰 |
| Crushing Field | 圧潰の場 | 碾壓力場 |
| Heat Sight | 熱源照準 | 熱感瞄準 |
| Dissolving Serum | 溶解血清 | 溶解血清 |
| Frostbite | 凍傷 | 凍傷 |
| Live Wire | 活線 | 高壓線 |
| Through Shot | 貫通一射 | 貫穿一擊 |
| Scrap Swarm | 廃材の群れ | 廢鐵蜂群 |
| Steady Volley | 安定連射 | 穩定齊射 |
| Kitchen Fire | 厨房の火 | 廚房大火 |

## Combat styles

| English | 日本語 | 繁體中文 |
| --- | --- | --- |
| Direct Fire | 直射 | 直射 |
| Fire Blast | 爆炎 | 火焰爆破 |
| Frost | 氷結 | 冰霜 |
| Piercing Shot | 貫通弾 | 穿透射擊 |
| Chain Lightning | 連鎖雷 | 連鎖閃電 |
| Corrosion | 腐食 | 腐蝕 |
| Gravity Field | 重力場 | 重力場 |
| Scrap Drones | 廃材ドローン | 廢鐵無人機 |

## Specializations

| English | 日本語 | 繁體中文 |
| --- | --- | --- |
| Pulse Laser | パルスレーザー | 脈衝雷射 |
| Prism Laser | プリズムレーザー | 稜鏡雷射 |
| Siege Rocket | 攻城ロケット | 攻城火箭 |
| Cluster Rocket | クラスターロケット | 集束火箭 |
| Deep Freeze | 深凍 | 深度冰凍 |
| Frostbite | 凍傷 | 凍傷 |
| Lance Railgun | ランスレールガン | 長槍軌道砲 |
| Magnetic Railgun | 磁力レールガン | 磁力軌道砲 |
| Storm Relay | ストームリレー | 風暴中繼 |
| Overload Relay | 過負荷リレー | 過載中繼 |
| Dissolver Nanites | 溶解ナノマシン | 溶解奈米機 |
| Replicator Nanites | 複製ナノマシン | 複製奈米機 |
| Singularity Well | 特異点井戸 | 奇點重力井 |
| Crush Well | 圧潰井戸 | 碾壓重力井 |
| Interceptor Bay | 迎撃ベイ | 攔截機庫 |
| Hunter Bay | 狩猟ベイ | 獵殺機庫 |

## Enemies, traits and bosses

The Frostbitten label (霜憑き / 霜噬者) is the fallback name for any enemy without its own.

| English | 日本語 | 繁體中文 |
| --- | --- | --- |
| Scrap-plated | 廃材装甲 | 廢鐵裝甲 |
| Ice-shelled | 氷殻 | 冰殼 |
| Crawlers (trait) | クローラー | 爬行者 |
| Regrowing | 再生 | 再生 |
| Brute | ブルート | 巨屍 |
| Walkers | ウォーカー | 行屍 |
| Elite Walkers | 精鋭ウォーカー | 精英行屍 |
| Scrap-plated Walkers | 廃材装甲ウォーカー | 廢鐵裝甲行屍 |
| Ice-shelled Walkers | 氷殻ウォーカー | 冰殼行屍 |
| Crawlers | クローラー | 爬行者 |
| Regrowing Walkers | 再生ウォーカー | 再生行屍 |
| Brutes | ブルート | 巨屍 |
| Scrap-plated Brutes | 廃材装甲ブルート | 廢鐵裝甲巨屍 |
| Regrowing Brutes | 再生ブルート | 再生巨屍 |
| Frostbitten | 霜憑き | 霜噬者 |
| Gatebreaker | 門砕き | 破門者 |
| Rime Matriarch | 霧氷の女王 | 霧凇女王 |
| Brood Mother | 群れの母 | 孵育之母 |
| Scrap Colossus | 廃材の巨像 | 廢鐵巨像 |
| Thawless Warden | 融けぬ番人 | 永凍看守者 |
| Corpse Hauler | 屍運び | 運屍者 |
| The Frost Heart | 霜の心臓 | 霜之心 |

## Targeting modes

Japanese shows 高HP / 低HP on the compact picker; Chinese says 最強 / 最弱.

| English | 日本語 | 繁體中文 |
| --- | --- | --- |
| First | 先頭 | 最前 |
| Strongest | 高HP | 最強 |
| Weakest | 低HP | 最弱 |
| Closest | 最寄り | 最近 |

## Stages (name / map label)

| English | 日本語 | 繁體中文 |
| --- | --- | --- |
| Ember Road / Ember | 残り火の道 / 残り火 | 餘燼之路 / 餘燼 |
| Frozen Rail Yard / Rail Yard | 凍てつく操車場 / 操車場 | 冰封調車場 / 調車場 |
| Sunken Depot / Depot | 沈んだ補給所 / 補給所 | 沉陷補給站 / 補給站 |
| Dead Foundry / Foundry | 死せる鋳造所 / 鋳造所 | 死寂鑄造廠 / 鑄造廠 |
| Aurora Gate / Gate | オーロラの門 / 門 | 極光之門 / 極光門 |
| White Bastion / Bastion | 白き堡塁 / 堡塁 | 白色堡壘 / 堡壘 |
| The Cold Heart / Cold Heart | 冷たき心臓 / 心臓 | 冰冷之心 / 冷心 |

## Stage modifiers

| English | 日本語 | 繁體中文 |
| --- | --- | --- |
| Standard Conditions | 通常の条件 | 標準環境 |
| Refreezing Shells | 再凍結する殻 | 再凍冰殼 |
| Crawler Bounty | クローラー報奨 | 爬行者懸賞 |
| Reinforced Plating | 強化装甲 | 強化裝甲 |
| Regrowing Hordes | 再生する大群 | 再生屍潮 |
| Fading Hearth | 衰える炉の火 | 衰弱爐火 |
| Supply Cache | 補給物資 | 補給儲藏 |
| Blizzard Rush | 吹雪の急襲 | 暴雪疾襲 |
| Gravity Surge | 重力の高まり | 重力激增 |

## Field Modules

| English | 日本語 | 繁體中文 |
| --- | --- | --- |
| Heavy Caliber | 大口径 | 重型口徑 |
| Quickened Hands | 早業 | 疾手 |
| Long Sight | 遠見 | 遠視 |
| Emergency Supplies | 緊急物資 | 緊急補給 |
| Deep Rime | 深き霧氷 | 深霜 |
| Wide Flame | 広がる炎 | 廣焰 |
| Watch Training | 見張り訓練 | 守望訓練 |
| Forked Lightning | 分岐雷 | 分岔閃電 |
| Scrap Workshop | 廃材工房 | 廢鐵工坊 |
| Corrosive Serum | 腐食血清 | 腐蝕血清 |
| Steady Aim | 安定照準 | 穩定瞄準 |
| Piercing Rounds | 徹甲弾 | 穿透彈 |
| Gravity Echo | 重力の残響 | 重力迴響 |
| Field Module {number} of {total} | フィールドモジュール {number}/{total} | 戰地模組 {number}/{total} |

## Medals and Codex stat terms

| English | 日本語 | 繁體中文 |
| --- | --- | --- |
| Clear (medal) | クリア | 通關章 |
| Silver (medal) | 銀 | 銀章 |
| Gold (medal) | 金 | 金章 |
| Slow | 減速 | 減速 |
| Armor Shred | 装甲削り | 碎甲 |
| Shield Damage | 対シールド | 護盾傷害 |
| Pierce | 貫通 | 穿透 |
| Splash | 爆風 | 濺射 |
| Fire interval, Fire rate (the Codex stat bar; seconds between shots, lower is faster) | 発射間隔 | 射擊間隔 |
| Drone fire interval | ドローン攻撃間隔 | 無人機攻擊間隔 |
| Field pulse interval | 脈動間隔 | 力場脈衝間隔 |
