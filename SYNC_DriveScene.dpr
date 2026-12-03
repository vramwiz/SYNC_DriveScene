library SYNC_DriveScene;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only

// 走行演出の AviUtl2 DLL 境界。登録と終了の入口を公開する。
// Delphi 例外は C コールバックの外へ漏らさない。

{$ALIGN 8}

uses
  AviUtl2FilterTypes in 'Source\Lib\AviUtl2FilterTypes.pas',
  PluginFilterTable in 'Source\Lib\FilterTable\PluginFilterTable.pas',
  DriveScene_Settings in 'Source\Common\DriveScene_Settings.pas',
  DriveScene_Raster in 'Source\Common\DriveScene_Raster.pas',
  DriveScene_Route in 'Source\Common\DriveScene_Route.pas',
  DriveScene_Geometry in 'Source\Common\DriveScene_Geometry.pas',
  DriveScene_Landscape in 'Source\Common\DriveScene_Landscape.pas',
  DriveScene_SideView in 'Source\Common\DriveScene_SideView.pas',
  DriveScene_PedestrianTunnel in 'Source\Common\DriveScene_PedestrianTunnel.pas',
  DriveScene_Mountain in 'Source\Common\DriveScene_Mountain.pas',
  DriveScene_Embankment in 'Source\Common\DriveScene_Embankment.pas',
  DriveScene_Road in 'Source\Common\DriveScene_Road.pas',
  DriveScene_Traffic in 'Source\Common\DriveScene_Traffic.pas',
  DriveScene_Renderer in 'Source\Common\DriveScene_Renderer.pas',
  DriveScene_Parameters in 'Source\Plugin\Filter\DriveScene_Parameters.pas',
  SYNC_DriveScene_FilterPlugin in 'Source\Plugin\Filter\SYNC_DriveScene_FilterPlugin.pas';

{$R *.res}

// ホストのバージョンを確認し、DLL 所有の登録テーブルを初期化する。
// 非対応バージョンと初期化失敗は 0 を返す。
function InitializePlugin(Version: Cardinal): Byte; cdecl;
begin
  Result := 0;
  try
    if Version < DRIVESCENE_REQUIRED_VERSION then Exit;
    GetDriveSceneFilterTable;
    Result := 1;
  except
    // 初期化失敗は戻り値でホストへ伝える。
  end;
end;

// 描画資源はホストのfunc_destroyでエフェクトごとに解放する。
procedure UninitializePlugin; cdecl;
begin
end;

// 公式 SDK 形式の最低対応バージョン番号を返す。
function RequiredVersion: Cardinal; cdecl;
begin
  Result := DRIVESCENE_REQUIRED_VERSION;
end;

// DLL 所有の登録テーブルを返す。取得失敗時は nil を返す。
function GetFilterPluginTable: PFILTER_PLUGIN_TABLE; cdecl;
begin
  Result := nil;
  try
    Result := GetDriveSceneFilterTable;
  except
    // 登録失敗時はテーブルを返さずホスト側へ判断を委ねる。
  end;
end;

exports
  RequiredVersion name 'RequiredVersion',
  InitializePlugin name 'InitializePlugin',
  UninitializePlugin name 'UninitializePlugin',
  GetFilterPluginTable name 'GetFilterPluginTable';

begin
end.
