# SYNC_DriveScene 作業ノート

## プロジェクト

- 作業フォルダーは `D:\DelphiProg\MyApp\SYNC_DriveScene`。Delphi プロジェクト名は `SYNC_DriveScene`、プラグインの登録名は「走行演出」、グループは「SYNC」。
- SYNC_WalkScene の `note.md` から、ビルド、単体の DLL 登録、コメント・文字コード、本番 AUF2 の検査方針を引き継いだ。本番は `SYNC_DriveScene.dproj` / `SYNC_DriveScene.auf2` の 1 つ。
- 初期配置は「一本道」「手前」「左側通行」「走行速度 40 km/h」「背景あり」。走行速度の範囲は 0～250 km/h。初期視点は自車線の中央、高さ 1.55 m。
- `setup` に SYNC_DriveScene の配布 ZIP 作成バッチとカタログを置く。使い方は `setup/README.md` を参照。

## ビルド

- Delphi 37.0 / Win64。IDE では `SYNC_DriveScene.dproj` を直接開く。
- プロジェクトルートで `rsvars.bat` を呼び、Debug と Release を順にビルドする。本番 AUF2 の更新と警告・エラー件数を確認する。
- 出力先は両構成共通で `C:\ProgramData\aviutl2\Plugin\SYNC_DriveScene\`。コピー元のビルドイベントが DLL から AUF2 を作成し、元の DLL を削除する。Release は RSM も削除する。DCU とデバッガーホストはコピー元と同じ。
- ユニット追加時は `.dpr` の `in` と `.dproj` の `DCCReference` を更新し、必要なフォルダーを検索パスへ登録する。

```powershell
New-Item -ItemType Directory -Path 'C:\ProgramData\aviutl2\Plugin\SYNC_DriveScene' -Force | Out-Null
cmd /c 'call "C:\Program Files (x86)\Embarcadero\Studio\37.0\bin\rsvars.bat" && msbuild SYNC_DriveScene.dproj /t:Rebuild /p:Config=Debug /p:Platform=Win64'
cmd /c 'call "C:\Program Files (x86)\Embarcadero\Studio\37.0\bin\rsvars.bat" && msbuild SYNC_DriveScene.dproj /t:Rebuild /p:Config=Release /p:Platform=Win64'
```

## ソース配置と保守

- `SYNC_DriveScene.dpr` は DLL のエクスポートと最低対応バージョンを担当する。
- `Source/Lib` の Delphi 用 SDK とテーブル登録ユニットは歩行演出から継承した。
- `Source/Plugin/Filter` はメディアオブジェクト登録、ホストへの RGBA 出力、項目の値取得を扱う。
- `Source/Common` は設定、投影、景観、CPU ラスター、露光合成を扱う。シードから決まる道路の線形はカメラが走行する速度から独立し、対向車の移動はローカル時刻から直接求める。信号機は青信号（緑点灯）で描く。速度トラックを補間する場合の視点距離は、現在フレームの速度とローカル時刻から求める。
- ホスト所有ポインターの有効範囲はコールバック中。画素バッファはエフェクトのインスタンスが保持する。DLL 境界で Delphi 例外を捕捉する。
- ユニット先頭に責務、公開処理には入出力や重要な副作用を書く。日本語を含む `.pas` / `.dpr` / `.ps1` は UTF-8 BOM 付き、CRLF にする。ユニットは約 1,500 行を目安に責務で分割する。

## 検査

```powershell
.\Tests\run_tests.ps1 -ImageDirectory .\Win64\Verification\Release\Images
```

検査 EXE は本番 AUF2 をロードし、公開関数、標準項目、10 景観と四方向、透過、停止、速度、対向車と信号、傾きと振動、シード再現性と時刻シークを検査する。`-PluginPath` で Debug の本番 AUF2 を指定できる。Debug と Release は出力先を共有するため、比較するときは Release のビルド前に Debug の AUF2 を検査用フォルダーへコピーする。

通常の検査はコマンドラインで行う。IDE と AviUtl2 の画面操作はユーザーから明示依頼があるときに行い、コマンドラインの結果と区別して記録する。

### 初版の検査結果（2026-12-03）

- Win64 Debug / Release とも MSBuild で Rebuild し、警告 0、エラー 0。両構成で本番 AUF2 の描画検査を通過し、38 枚の検査画像が SHA-256 で一致した。
- Release の「一本道」を 1080p で 30 フレーム描画した参考値は、40 km/h で平均 13.32 ms、200 km/h で平均 29.43 ms。検査 EXE への RGBA コピーを含む。AviUtl2 の画面での再生速度は未測定。
- `setup` の 5 ファイルと `Source/Lib` の 2 ファイルを、歩行演出側のコピー元と SHA-256 で照合した。
- 検査した Release の AUF2 は標準出力先に配置した。検査画像は `Win64/Verification/Release/Images`、ログは `Win64/BuildLogs` にある。

### カーブ内側への傾き（2026-12-03）

- 横加速度に応じて視点が内側へ倒れたように景色を回転させる。背景は右カーブで右側、左カーブで左側が上がる。低速では傾きを抑え、高速では最大8°へ滑らかに近づける。
- Win64 Debug / Release とも警告・エラー 0。左右のカーブで 20 km/h は水平、90 km/h は内側が上がることを AUF2 の描画で確認した。両構成の 40 枚が SHA-256 で一致した。比較画像は `Win64/Verification/CurveBank/Release/Images` にある。

### 一本道・住宅街・商店街の配色（2026-12-03）

- 歩行演出と配色をそろえた。「一本道」は青空、グレーのアスファルト、明るいコンクリートと、日向・日陰で色が異なる葉。「住宅街」は白や生成りの外壁、紺や茶の屋根、青みのある日陰。「商店街」は白灰色・赤茶の外壁、赤や深緑のひさし、石色の歩道。
- Debug / Release とも警告・エラー 0。40 枚の検査画像が両構成で一致した。住宅街と商店街を更新する前後では、その 2 景観に該当する 6 枚に差が出た。
- 一本道の比較画像は `Win64/Verification/RoadPalette`、住宅街と商店街の検査画像は `Win64/Verification/NeighborhoodPalettes/Release/Images` にある。

### トンネル（車用）の配色と照明（2026-12-03）

- 天井を暗くし、青みのあるグレーの路面と淡いコンクリートの腰壁を組み合わせた。前後移動では天井の両側に青白い灯具と暖色の灯具を配置し、天井面に淡い光を描く。横移動にも同じ壁材と灯色を使用する。
- Debug / Release とも警告・エラー 0。40 枚の検査画像が両構成で一致した。前版との差分は車用トンネルを使う 9 枚。検査済みの Release を標準出力先に配置した。検査画像は `Win64/Verification/VehicleTunnel/Release/Images` にある。

### 車用トンネルの壁面パネル（2026-12-03）

- パネルを腰壁より上に置き、枠、蓋、表示灯を壁と同じ面に描く。枠と蓋は壁色に近い明度にした。
- Debug / Release の描画検査を通過し、40 枚が一致した。検査済みの Release を標準出力先に配置した。検査画像は `Win64/Verification/InsetTunnelPanel/Release/Images` にある。

### v1.0.0（2026-12-03）

- `setup/make_release_zip.bat` で走行演出の ZIP とカタログを作る。配布 ZIP には AUF2、README、描画見本、ライセンス全文、著作権と共通基盤の由来を同梱する。
- README の描画見本は一本道、住宅街、商店街、車用トンネルの 4 景観を使用する。

### v1.0.1（2026-12-13）

- 「時間帯」を追加した。範囲は 0～24 時、初期値は 12 時。18～23 時は住宅、商店、ビルに明かりがともる。道路の信号機は常時青信号（緑点灯）で描く。
- Win64 Debug / Release とも警告・エラー 0。両構成で描画検査を通過し、47 枚の検査画像が一致した。
