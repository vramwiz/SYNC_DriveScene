unit DriveScene_Traffic;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// SYNC_CarView の CarView_Scenery にある Vehicle、TrafficSignal、Fixture を
// 道路座標と RGBA ラスターに移植。出現と移動はシードとローカル時刻で求める。

interface

uses DriveScene_Geometry, DriveScene_Settings;

type
  TDriveVehicle = record
    Depth: Double;
    Key: Integer;
  end;

  TDriveTraffic = record
    Items: array[0..7] of TDriveVehicle;
    Count: Integer;
  end;

// 遠い車から順に格納する。CameraDirection は奥への移動で -1。
function CollectTraffic(const View: TDriveView; Amount, CameraDirection: Integer;
  Time: Double): TDriveTraffic;
// 対向車線の中心 LaneX に 1 台を描く。Rear では後面と尾灯を見せる。
procedure DrawVehicle(const View: TDriveView; const Car: TDriveVehicle; LaneX: Double;
  Rear: Boolean);
// 区間とシードから道路設備を選び、信号の表示はローカル時刻に合わせる。
procedure DrawRoadFixture(const View: TDriveView; Preset: TDrivePreset; Index, LaneSide: Integer;
  Z0, Time: Double);

implementation

uses System.Math, AviUtl2FilterTypes, DriveScene_Raster;

const
  TRAFFIC_SPACING = 40.0;
  TRAFFIC_SPEED = 15.0;

function CollectTraffic(const View: TDriveView; Amount, CameraDirection: Integer;
  Time: Double): TDriveTraffic;
var
  First, Last, Key: Integer;
  Origin, Z, Phase: Double;
begin
  Result.Count := 0;
  if Amount = 0 then Exit;
  Origin := WrapPosition(View.Advance + CameraDirection * Time * TRAFFIC_SPEED,
    TRAFFIC_SPACING * DRIVE_REPEAT_CELLS);
  Phase := WrapPosition(Time, 10) * (2 * Pi / 10);
  First := Floor((Origin - 5) / TRAFFIC_SPACING);
  Last := Floor((Origin + View.Distance) / TRAFFIC_SPACING);
  for Key := Last downto First do
  begin
    if SceneNoise(View.Seed, Key, 320) >= Amount * 0.01 then Continue;
    // 位相の違いで車速が変化する。変位を制限し、隣り合う車の順序を保つ。
    Z := Key * TRAFFIC_SPACING - Origin + 8 + 18 * SceneNoise(View.Seed, Key, 321) +
      5 * Sin(Phase + 2 * Pi * SceneNoise(View.Seed, Key, 322));
    if (Z < -4) or (Z >= View.Distance) then Continue;
    Result.Items[Result.Count].Depth := Z;
    Result.Items[Result.Count].Key := Key;
    Inc(Result.Count);
  end;
end;

procedure DrawVehicle(const View: TDriveView; const Car: TDriveVehicle; LaneX: Double;
  Rear: Boolean);
const
  PAINTS: array[0..6] of Cardinal = ($E6DECC, $874E4C, $536E87, $B9BDC3, $3F4855,
    $78866C, $BB874E);
  WIDTHS: array[0..2] of Double = (1.72, 1.86, 1.98);
  HEIGHTS: array[0..2] of Double = (1.43, 1.53, 1.78);
  LENGTHS: array[0..2] of Double = (3.55, 4.25, 4.70);
var
  Z, EndZ, W, H, Side, Roof, Nose: Double;
  Profile, WheelSide: Integer;
  Body, Dark, Glass, Tire, Lamp, ShadeInk: TPIXEL_RGBA;

  function P(X, Y, Depth: Double): TWorldPoint;
  begin
    Result := World(LaneX + W * X, H * Y, Depth);
  end;

begin
  Z := Car.Depth;
  Profile := Trunc(SceneNoise(View.Seed, Car.Key, 323) * Length(WIDTHS));
  W := WIDTHS[Profile];
  H := HEIGHTS[Profile];
  EndZ := Z + LENGTHS[Profile];
  if (EndZ < DRIVE_NEAR) or
    (Abs(View.Lateral(LaneX, Max(Z, DRIVE_NEAR))) > Max(2, EndZ) * View.CenterX / View.Focal + 2.5) then Exit;
  Body := View.DistantInk(Color(PAINTS[Trunc(SceneNoise(View.Seed, Car.Key, 324) * Length(PAINTS))]), Z);
  Dark := Shade(Body, 0.72);
  Glass := View.DistantInk(Color($566C81), Z);
  Tire := View.DistantInk(Color($272B34), Z);
  if Rear then Lamp := View.DistantInk(Color($FF7D74), Z)
  else Lamp := View.DistantInk(Color($FFEAB9), Z);
  ShadeInk := Tire;
  ShadeInk.A := ShadeInk.A div 3;
  View.Ground(LaneX - W * 0.56, LaneX + W * 0.56, Z - 0.12, EndZ + 0.15, ShadeInk);

  Side := -1;
  if View.Lateral(LaneX, Max(Z, DRIVE_NEAR)) < 0 then Side := 1;
  Roof := 0.32 + 0.08 * Ord(Profile = 2);
  Nose := 0.55 - 0.23 * Ord(Rear) - 0.13 * Ord(Profile = 2);
  View.Face([P(-Roof, 1, Z + Nose), P(Roof, 1, Z + Nose), P(Roof, 1, EndZ - 0.52),
    P(-Roof, 1, EndZ - 0.52)], Shade(Body, 1.14));
  View.Face([P(Side * 0.50, 0.19, Z), P(Side * 0.50, 0.19, EndZ - 0.08),
    P(Side * 0.48, 0.58, EndZ - 0.18), P(Side * 0.48, 0.58, Z)], Dark);
  View.Face([P(Side * 0.48, 0.58, Z), P(Side * 0.48, 0.58, EndZ - 0.18),
    P(Side * Roof, 1, EndZ - 0.52), P(Side * Roof, 1, Z + Nose)], Shade(Body, 0.83));
  View.Face([P(Side * 0.47, 0.62, Z + Nose + 0.25), P(Side * 0.47, 0.62, EndZ - 0.46),
    P(Side * (Roof + 0.012), 0.93, EndZ - 0.75),
    P(Side * (Roof + 0.012), 0.93, Z + Nose + 0.26)], Shade(Glass, 0.87));
  View.Side(LaneX + Side * W * 0.47, 0.02, H * 0.23, EndZ - 1.08, EndZ - 0.49, Tire);
  View.Side(LaneX + Side * W * 0.47, 0.02, H * 0.23, Z + 0.35, Z + 0.97, Tire);
  for WheelSide in [-1, 1] do
    View.Front(LaneX + W * (WheelSide * 0.39 - 0.085), LaneX + W * (WheelSide * 0.39 + 0.085),
      0.015, H * 0.30, Z + 0.13, Tire);
  View.Face([P(-0.50, 0.19, Z), P(0.50, 0.19, Z), P(0.49, 0.58, Z),
    P(-0.49, 0.58, Z)], Body);
  View.Face([P(-0.49, 0.58, Z), P(0.49, 0.58, Z), P(Roof, 1, Z + Nose),
    P(-Roof, 1, Z + Nose)], Shade(Body, 1.08));
  View.Face([P(-0.36, 0.60, Z + Nose * 0.07), P(0.36, 0.60, Z + Nose * 0.07),
    P(Roof - 0.042, 0.92, Z + Nose * 0.84), P(-Roof + 0.042, 0.92, Z + Nose * 0.84)], Glass);
  View.Front(LaneX - W * 0.495, LaneX + W * 0.495, H * 0.19, H * 0.28, Z, Dark);
  View.Front(LaneX - W * 0.14, LaneX + W * 0.14, H * 0.34, H * 0.43, Z, Tire);
  for WheelSide in [-1, 1] do
    View.Front(LaneX + W * (WheelSide * 0.36 - 0.09), LaneX + W * (WheelSide * 0.36 + 0.09),
      H * 0.35, H * 0.47, Z, Lamp);
end;

procedure DrawSignal(const View: TDriveView; X, Z: Double; Side, Active: Integer);
const
  OFF_COLORS: array[0..2] of Cardinal = ($904C46, $94763A, $426C5F);
  ON_COLORS: array[0..2] of Cardinal = ($F75D4B, $F5BA56, $56DEAA);
var
  Head, BarEnd, LampX, Angle: Double;
  Metal, Housing, Ink: TPIXEL_RGBA;
  Lamp, I: Integer;
  Ring: array[0..7] of TWorldPoint;
begin
  Metal := View.DistantInk(Color($778085), Z);
  Housing := View.DistantInk(Color($303644), Z);
  Head := X - Side * 2.16;
  BarEnd := Head - Side * 0.72;
  View.Front(X - 0.075, X + 0.075, 0, 5.02, Z, Metal);
  View.Front(Min(X, BarEnd), Max(X, BarEnd), 4.86, 4.99, Z, Metal);
  View.Front(Head - 0.74, Head + 0.74, 4.62, 5.12, Z, Housing);
  for Lamp := 0 to 2 do
  begin
    LampX := Head + (Lamp - 1) * 0.46 * Side;
    if Lamp = Active then Ink := View.DistantInk(Color(ON_COLORS[Lamp]), Z)
    else Ink := View.DistantInk(Color(OFF_COLORS[Lamp]), Z);
    for I := Low(Ring) to High(Ring) do
    begin
      Angle := I * (Pi / 4);
      Ring[I] := World(LampX + 0.16 * Cos(Angle), 4.87 + 0.16 * Sin(Angle), Z);
    end;
    View.Face(Ring, Ink);
  end;
end;

procedure DrawRoadFixture(const View: TDriveView; Preset: TDrivePreset; Index, LaneSide: Integer;
  Z0, Time: Double);
var
  Block, Side, Active: Integer;
  Presence, Choice, Z, X, Arm, Cycle: Double;
  Urban: Boolean;
  Metal: TPIXEL_RGBA;
begin
  if Preset = wpTunnel then Exit;
  Block := Floor(Index / 8);
  if Index - Block * 8 <> Trunc(SceneNoise(View.Seed, Block, 350) * 8) then Exit;
  Presence := SceneNoise(View.Seed, Block, 351);
  if Presence < 0.15 then Exit;
  Choice := SceneNoise(View.Seed, Block, 352);
  Z := Z0 + 2.50;
  if (Z < DRIVE_NEAR) or (Z >= View.Distance) then Exit;
  Urban := Preset in [wpResidential, wpShopping, wpOffice];
  Side := LaneSide;
  if (not Urban) and (Preset <> wpRoad) and (Presence >= 0.60) then Side := -Side;
  X := Side * (View.RoadHalf + 0.38 + View.SidewalkWidth * 0.32);
  Metal := View.DistantInk(Color($778085), Z);
  if (Urban and (Choice < 0.60)) or ((Preset = wpRoad) and (Choice < 0.28)) then
  begin
    Cycle := WrapPosition(Time + Presence * 34, 34);
    if Cycle < 15 then Active := 2
    else if Cycle < 18 then Active := 1
    else Active := 0;
    DrawSignal(View, X, Z, Side, Active);
  end
  else if Urban or (Preset = wpRoad) then
  begin
    Arm := X - Side * 1.20;
    View.Front(X - 0.075, X + 0.075, 0, 5.6, Z, Metal);
    View.Face([World(X, 5.45, Z), World(X, 5.6, Z),
      World(Arm, 5.86, Z), World(Arm, 5.71, Z)], Metal);
    View.Front(Arm - 0.39, Arm + 0.39, 5.58, 5.81, Z,
      View.DistantInk(Color($B9B7A8), Z));
  end
  else
  begin
    View.Front(X - 0.055, X + 0.055, 0, 2.78, Z, Metal);
    View.Front(X - 0.52, X + 0.52, 2.37, 2.96, Z, View.DistantInk(Color($426C86), Z));
    View.Front(X - 0.30, X + 0.30, 2.63, 2.70, Z, View.DistantInk(Color($F4EEE0), Z));
  end;
end;

end.
