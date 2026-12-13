unit DriveScene_Parameters;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// AviUtl2 の標準項目を登録し、各描画呼び出しの設定を値型へ写す。

interface

uses DriveScene_Settings;

// 登録項目は DLL が所有し、現在値はホストが更新する。
procedure RegisterDriveSceneParameters;
// ホストの現在値を検証して返す。保存値と UI は変更しない。
function ReadDriveSceneSettings: TDriveSettings;

implementation

uses System.Math, AviUtl2FilterTypes, PluginFilterTable;

var
  PresetItem, DirectionItem, TrafficSideItem: TFILTER_ITEM_SELECT;
  PresetOptions: array[0..Ord(High(TDrivePreset)) + 1] of TFILTER_ITEM_SELECT_ITEM;
  DirectionOptions: array[0..Ord(High(TDriveDirection)) + 1] of TFILTER_ITEM_SELECT_ITEM;
  TrafficOptions: array[0..Ord(High(TDriveTrafficSide)) + 1] of TFILTER_ITEM_SELECT_ITEM;
  Tracks: array[TDriveTrack] of TFILTER_ITEM_TRACK;
  BackgroundItem: TFILTER_ITEM_CHECK;
  TimeOfDayItem: TFILTER_ITEM_TRACK;

procedure RegisterDriveSceneParameters;
var
  Preset: TDrivePreset;
  Direction: TDriveDirection;
  TrafficSide: TDriveTrafficSide;
  Track: TDriveTrack;
begin
  for Preset := Low(TDrivePreset) to High(TDrivePreset) do
  begin
    PresetOptions[Ord(Preset)].Name := DRIVE_PRESET_NAMES[Preset];
    PresetOptions[Ord(Preset)].Value := Ord(Preset);
  end;
  for Direction := Low(TDriveDirection) to High(TDriveDirection) do
  begin
    DirectionOptions[Ord(Direction)].Name := DRIVE_DIRECTION_NAMES[Direction];
    DirectionOptions[Ord(Direction)].Value := Ord(Direction);
  end;
  for TrafficSide := Low(TDriveTrafficSide) to High(TDriveTrafficSide) do
  begin
    TrafficOptions[Ord(TrafficSide)].Name := DRIVE_TRAFFIC_NAMES[TrafficSide];
    TrafficOptions[Ord(TrafficSide)].Value := Ord(TrafficSide);
  end;
  AddSelect(PresetItem, '景観プリセット', Ord(wpRoad), @PresetOptions[0]);
  AddSelect(DirectionItem, '移動方向', Ord(wdNear), @DirectionOptions[0]);
  AddSelect(TrafficSideItem, '通行区分', Ord(tsLeft), @TrafficOptions[0]);
  for Track := Low(TDriveTrack) to High(TDriveTrack) do
    AddTrack(Tracks[Track], DRIVE_TRACKS[Track].Name, DRIVE_TRACKS[Track].DefaultValue,
      DRIVE_TRACKS[Track].MinValue, DRIVE_TRACKS[Track].MaxValue, 1);
  AddCheck(BackgroundItem, '背景あり', 1);
  AddTrack(TimeOfDayItem, '時間帯', DRIVE_DEFAULT_TIME_OF_DAY, 0, DRIVE_HOURS_PER_DAY, 0.1);
end;

function ReadTrackValue(const Item: TFILTER_ITEM_TRACK; DefaultValue: Double): Double;
begin
  if IsNan(Item.Value) or IsInfinite(Item.Value) then Exit(DefaultValue);
  Result := EnsureRange(Item.Value, Item.S, Item.E);
end;

function TrackValue(Track: TDriveTrack): Integer;
begin
  Result := Round(ReadTrackValue(Tracks[Track], DRIVE_TRACKS[Track].DefaultValue));
end;

function ReadDriveSceneSettings: TDriveSettings;
begin
  Result.Preset := TDrivePreset(EnsureRange(PresetItem.Value, 0, Ord(High(TDrivePreset))));
  Result.Direction := TDriveDirection(EnsureRange(DirectionItem.Value, 0, Ord(High(TDriveDirection))));
  Result.TrafficSide := TDriveTrafficSide(EnsureRange(TrafficSideItem.Value, 0,
    Ord(High(TDriveTrafficSide))));
  Result.Speed := TrackValue(wtSpeed);
  Result.Traffic := TrackValue(wtTraffic);
  Result.Vibration := TrackValue(wtVibration);
  Result.Width := TrackValue(wtWidth);
  Result.Foreground := TrackValue(wtForeground);
  Result.ForegroundHeight := TrackValue(wtForegroundHeight);
  Result.Density := TrackValue(wtDensity);
  Result.Seed := TrackValue(wtSeed);
  Result.Distance := TrackValue(wtDistance);
  Result.Background := BackgroundItem.Value <> 0;
  Result.TimeOfDay := ReadTrackValue(TimeOfDayItem, DRIVE_DEFAULT_TIME_OF_DAY);
end;

end.
