unit DriveScene_Settings;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// 景観と移動の保存値、入力範囲、既定値を定義する。

interface

type
  // セレクター値は保存済みプロジェクトから復元される。景観の追加は末尾に行う。
  TDrivePreset = (wpRoad, wpResidential, wpShopping, wpOffice, wpCountry,
    wpMountain, wpSchool, wpTunnel, wpPedestrianTunnel, wpEmbankment);
  TDriveDirection = (wdNear, wdFar, wdRight, wdLeft);
  TDriveTrafficSide = (tsLeft, tsRight);
  TDriveTrack = (wtSpeed, wtSeed, wtTraffic, wtVibration, wtWidth, wtDensity,
    wtDistance, wtForeground, wtForegroundHeight);

  TDriveTrackSpec = record
    Name: PWideChar;
    DefaultValue, MinValue, MaxValue: Integer;
  end;

  // 描画開始時にホスト項目から取得した、検証済みの 1 フレーム分の設定。
  TDriveSettings = record
    Preset: TDrivePreset;
    Direction: TDriveDirection;
    TrafficSide: TDriveTrafficSide;
    Speed, Seed, Traffic, Vibration, Width, Density, Distance: Integer;
    Foreground, ForegroundHeight: Integer;
    TimeOfDay: Double;
    Background: Boolean;
  end;

const
  DRIVE_MAX_DIMENSION = 8192;
  DRIVE_MAX_PIXELS = 16777216;
  DRIVE_DEFAULT_TIME_OF_DAY = 12;
  DRIVE_HOURS_PER_DAY = 24;

  DRIVE_PRESET_NAMES: array[TDrivePreset] of PWideChar = (
    '一本道', '住宅街', '商店街', 'ビル街', '田舎道', '山道', '学校の廊下',
    'トンネル（車用）', 'トンネル（歩行者用）', '土手');
  DRIVE_DIRECTION_NAMES: array[TDriveDirection] of PWideChar = ('手前', '奥', '右', '左');
  DRIVE_TRAFFIC_NAMES: array[TDriveTrafficSide] of PWideChar = ('左側通行', '右側通行');
  DRIVE_TRACKS: array[TDriveTrack] of TDriveTrackSpec = (
    (Name:'走行速度 (km/h)'; DefaultValue:40; MinValue:0; MaxValue:250),
    (Name:'乱数シード'; DefaultValue:1; MinValue:0; MaxValue:999999),
    (Name:'対向車の出現量'; DefaultValue:55; MinValue:0; MaxValue:100),
    (Name:'振動の強度'; DefaultValue:25; MinValue:0; MaxValue:100),
    (Name:'道幅・通路幅'; DefaultValue:100; MinValue:45; MaxValue:200),
    (Name:'配置密度'; DefaultValue:65; MinValue:0; MaxValue:100),
    (Name:'遠景の描画距離'; DefaultValue:75; MinValue:24; MaxValue:140),
    (Name:'手前の左右位置'; DefaultValue:0; MinValue:-100; MaxValue:100),
    (Name:'手前の高さ'; DefaultValue:0; MinValue:-100; MaxValue:100));

implementation

end.
