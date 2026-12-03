unit SYNC_DriveScene_FilterPlugin;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// 背景メディアの登録と、インスタンスごとの描画資源の管理。

interface

uses AviUtl2FilterTypes;

const
  DRIVESCENE_REQUIRED_VERSION = 2011600;

// DLL 所有の登録テーブルを返す。ホスト側で解放しない。
function GetDriveSceneFilterTable: PFILTER_PLUGIN_TABLE;

implementation

uses
  System.SysUtils, System.SyncObjs, Winapi.Windows, PluginFilterTable,
  DriveScene_Settings, DriveScene_Parameters, DriveScene_Renderer;

type
  TDriveSession = class
  private
    FLock: TCriticalSection;
    FRenderer: TDriveRenderer;
  public
    constructor Create;
    destructor Destroy; override;
    // SDK ポインターは呼び出し中に借用し、シーン寸法の RGBA をホストへ渡す。
    function Draw(Video: PFILTER_PROC_VIDEO; Width, Height: Integer): Byte;
  end;

var
  TableRegistered: Boolean;

constructor TDriveSession.Create;
begin
  inherited;
  FLock := TCriticalSection.Create;
  FRenderer := TDriveRenderer.Create;
end;

destructor TDriveSession.Destroy;
begin
  FRenderer.Free;
  FLock.Free;
  inherited;
end;

function TDriveSession.Draw(Video: PFILTER_PROC_VIDEO; Width, Height: Integer): Byte;
var
  Settings: TDriveSettings;
begin
  FLock.Acquire;
  try
    Settings := ReadDriveSceneSettings;
    Video^.SetImageData(FRenderer.Render(Width, Height, Video^.Object_^.Time, Settings),
      Width, Height);
    Result := 1;
  finally
    FLock.Release;
  end;
end;

function DriveCreate(EffectID: Int64): Pointer; cdecl;
begin
  Result := nil;
  try
    Result := TDriveSession.Create;
  except
    // インスタンス生成の失敗をホストへ伝える。
  end;
end;

procedure DriveDestroy(EffectID: Int64; UserData: Pointer); cdecl;
begin
  try
    TDriveSession(UserData).Free;
  except
    // Delphi 例外を DLL 境界の外へ送出しない。
  end;
end;

function DriveProcVideo(Video: PFILTER_PROC_VIDEO): Byte; cdecl;
var
  Width, Height: Integer;
begin
  Result := 0;
  if (Video = nil) or (Video^.Object_ = nil) or (Video^.UserData = nil) or
    not Assigned(Video^.SetImageData) then Exit;
  if Video^.Scene <> nil then
  begin
    Width := Video^.Scene^.Width;
    Height := Video^.Scene^.Height;
  end
  else
  begin
    Width := Video^.Object_^.Width;
    Height := Video^.Object_^.Height;
  end;
  if (Width <= 0) or (Height <= 0) or (Width > DRIVE_MAX_DIMENSION) or
    (Height > DRIVE_MAX_DIMENSION) or (Int64(Width) * Height > DRIVE_MAX_PIXELS) then Exit;
  try
    Result := TDriveSession(Video^.UserData).Draw(Video, Width, Height);
  except
    on E: Exception do OutputDebugString(PWideChar('SYNC_DriveScene render: ' + E.Message));
  end;
end;

function GetDriveSceneFilterTable: PFILTER_PLUGIN_TABLE;
begin
  if not TableRegistered then
  begin
    SetupPluginTable(FILTER_FLAG_VIDEO or FILTER_FLAG_INPUT or FILTER_FLAG_USERDATA,
      '走行演出', 'SYNC', '走行演出 / SYNC_DriveScene v1.0.0', DriveProcVideo, nil);
    RegisterDriveSceneParameters;
    GetPluginTable^.Func_Create := DriveCreate;
    GetPluginTable^.Func_Destroy := DriveDestroy;
    TableRegistered := True;
  end;
  Result := GetPluginTable;
end;

end.
