# 著作権と共通基盤の由来

走行演出（SYNC_DriveScene）  
Copyright (c) 2026 VRAMの魔術師

## 走行演出と同梱ファイル

プラグイン本体、ソースコード、付属の自作 Delphi 用 SDK、項目登録処理、配布用スクリプト、説明文と描画見本は GNU General Public License v3.0（GPL-3.0-only）で提供します。見本画像は走行演出の描画を組み合わせたものです。 [ライセンス全文](LICENSE)

配布物に対応するソースコードは、GitHub リリースの同じバージョンのタグから取得できます。 [走行演出のリリース](https://github.com/vramwiz/SYNC_DriveScene/releases)

## 継承元

- SYNC_WalkScene の描画、景観プリセット、配色、Delphi プロジェクト設定と共通ユニットを継承しました。
- SYNC_WalkScene の共通基盤は SYNC_WeatherFX 由来です。Delphi プロジェクトとビルド設定の継承元には SYNC_AquaFX、SYNC_ParticleFX、SYNC_Mine、SYNC_Nicomea、SYNC_PhotoShot が含まれます。項目登録処理の由来は Syncroh2 / SYNC_Lyrics です。
- SYNC_CarView の車両、信号機、道路設備の形状と配色を、走行演出の道路座標と RGBA ラスターに移植しました。 [CarView_Scenery.pas](https://github.com/vramwiz/SYNC_CarView/blob/02206ce04281616f6373315cb0e479331f8b0027/Source/Common/CarView_Scenery.pas)

## 使用ツール

プラグイン本体は Delphi RTL を使用します。配布スクリプトはカタログのハッシュ計算に別途用意した xxHash の `xxhsum.exe` を使います。 [xxHash](https://github.com/Cyan4973/xxHash)
