unit DriveScene_Route;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// シードと道路上の距離から、カメラを原点とする道路の線形を組み立てる。

interface

const
  DRIVE_REPEAT_CELLS = 262144;
  DRIVE_SECTION_LENGTH = 80.0;
  DRIVE_ROUTE_PERIOD = DRIVE_SECTION_LENGTH * DRIVE_REPEAT_CELLS;

type
  TDriveRouteAxis = record
    Origin, Slope, Change: Double;
    function Position(U: Double): Double; inline;
    function Tangent(U: Double): Double; inline;
  end;

  TDriveRouteSection = record
    X, Y: TDriveRouteAxis;
  end;

  TDriveRoute = record
  private
    FSections: array[0..2] of TDriveRouteSection;
    FPhase, FCameraX, FCameraY, FTangentX, FTangentY: Double;
    FEnabled: Boolean;
  public
    // Station は道路上の距離。ShapeScale は景観ごとの曲がりやすさ。
    procedure Initialize(Seed: Integer; Station, ShapeScale: Double);
    // カメラの接線を差し引いた、前方 Z メートルでの横・縦の変位。
    procedure OffsetAt(Z: Double; out X, Y: Double);
    // 視点位置での水平方向の曲率。正の値は画面右へのカーブを表す。
    function Curvature: Double;
    property Enabled: Boolean read FEnabled;
  end;

// シード・区間番号・用途別の番号から、0 以上 1 未満の値を返す。
function RouteNoise(Seed, Row, Channel: Integer): Double; inline;

implementation

uses System.Math;

function RouteNoise(Seed, Row, Channel: Integer): Double;
var
  Bits: Cardinal;
begin
  Bits := Cardinal(Row and (DRIVE_REPEAT_CELLS - 1)) xor
    Cardinal((UInt64(Seed) * $9E3779B9 + UInt64(Channel) * $85EBCA77) and $FFFFFFFF);
  Bits := Cardinal((UInt64(Bits xor (Bits shr 16)) * $7FEB352D) and $FFFFFFFF);
  Bits := Cardinal((UInt64(Bits xor (Bits shr 15)) * $846CA68B) and $FFFFFFFF);
  Result := (Bits xor (Bits shr 16)) * (1.0 / 4294967296.0);
end;

function TDriveRouteAxis.Position(U: Double): Double;
begin
  // Smoothstep で変わる接線を積分する。区間の境界で位置・接線・曲率が連続する。
  Result := Origin + DRIVE_SECTION_LENGTH * U * (Slope + Change * U * U * (1 - 0.5 * U));
end;

function TDriveRouteAxis.Tangent(U: Double): Double;
begin
  Result := Slope + Change * U * U * (3 - 2 * U);
end;

function NodeSlope(Seed, Section, Channel: Integer; DeadZone, Limit: Double): Double;
var
  Value: Double;
begin
  Value := RouteNoise(Seed, Section, Channel) * 2 - 1;
  Result := Sign(Value) * Max(0.0, Abs(Value) - DeadZone) * (Limit / (1 - DeadZone));
end;

procedure TDriveRoute.Initialize(Seed: Integer; Station, ShapeScale: Double);
var
  Section, I: Integer;
  X, Y, SlopeX, SlopeY, NextX, NextY: Double;
begin
  Section := Floor(Station / DRIVE_SECTION_LENGTH);
  FPhase := Station / DRIVE_SECTION_LENGTH - Section;
  X := 0;
  Y := 0;
  SlopeX := NodeSlope(Seed, Section, 301, 0.32, 0.34) * ShapeScale;
  SlopeY := NodeSlope(Seed, Section, 309, 0.42, 0.105) * ShapeScale;
  for I := Low(FSections) to High(FSections) do
  begin
    NextX := NodeSlope(Seed, Section + I + 1, 301, 0.32, 0.34) * ShapeScale;
    NextY := NodeSlope(Seed, Section + I + 1, 309, 0.42, 0.105) * ShapeScale;
    FSections[I].X.Origin := X;
    FSections[I].Y.Origin := Y;
    FSections[I].X.Slope := SlopeX;
    FSections[I].Y.Slope := SlopeY;
    FSections[I].X.Change := NextX - SlopeX;
    FSections[I].Y.Change := NextY - SlopeY;
    X := FSections[I].X.Position(1);
    Y := FSections[I].Y.Position(1);
    SlopeX := NextX;
    SlopeY := NextY;
  end;
  FCameraX := FSections[0].X.Position(FPhase);
  FCameraY := FSections[0].Y.Position(FPhase);
  FTangentX := FSections[0].X.Tangent(FPhase);
  FTangentY := FSections[0].Y.Tangent(FPhase);
  FEnabled := True;
end;

procedure TDriveRoute.OffsetAt(Z: Double; out X, Y: Double);
var
  U: Double;
  I: Integer;
begin
  X := 0;
  Y := 0;
  if not FEnabled then Exit;
  U := FPhase + Z / DRIVE_SECTION_LENGTH;
  I := EnsureRange(Trunc(U), Low(FSections), High(FSections));
  U := U - I;
  X := FSections[I].X.Position(U) - FCameraX - FTangentX * Z;
  Y := FSections[I].Y.Position(U) - FCameraY - FTangentY * Z;
end;

function TDriveRoute.Curvature: Double;
begin
  Result := FSections[0].X.Change * (6 / DRIVE_SECTION_LENGTH) * FPhase * (1 - FPhase);
end;

end.
